import 'dart:async';
import 'dart:math' as math;

import 'package:aveditor/l10n/app_localizations.dart';
import 'package:aveditor/l10n/l10n_extensions.dart';
import 'package:aveditor/models/text_overlay.dart';
import 'package:aveditor/models/canvas_ratio.dart';
import 'package:aveditor/models/auto_cut_theme.dart';
import 'package:aveditor/models/video_project.dart';
import 'package:aveditor/services/ai_retry_pass.dart';
import 'package:aveditor/services/ai_run_payment.dart';
import 'package:aveditor/services/all_in_one/all_in_one_footage.dart';
import 'package:aveditor/services/all_in_one/all_in_one_options.dart';
import 'package:aveditor/services/all_in_one/all_in_one_service.dart';
import 'package:aveditor/services/all_in_one/all_in_one_stills.dart';
import 'package:aveditor/services/analytics_service.dart';
import 'package:aveditor/services/auto_caption_ad.dart';
import 'package:aveditor/services/auto_caption_service.dart';
import 'package:aveditor/services/auto_cut/ai_cut_service.dart'
    show AiTextPlace;
import 'package:aveditor/services/auto_cut/auto_cut_theme_service.dart';
import 'package:aveditor/services/credit_service.dart';
import 'package:aveditor/services/first_free_run.dart';
import 'package:aveditor/services/narration_service.dart';
import 'package:aveditor/services/scene_clip_service.dart';
import 'package:aveditor/theme/app_theme.dart';
import 'package:aveditor/utils/error_props.dart';
import 'package:aveditor/utils/logged_snackbar.dart';
import 'package:aveditor/utils/platform_helper.dart';
import 'package:aveditor/widgets/ai_request_field.dart';
import 'package:aveditor/widgets/all_in_one_making.dart';
import 'package:aveditor/widgets/all_in_one_pictures.dart';
import 'package:aveditor/widgets/app_ui.dart';
import 'package:aveditor/widgets/auto_captions_sheet.dart';
import 'package:aveditor/widgets/glow_backdrop.dart';
import 'package:aveditor/widgets/home_banner.dart';
import 'package:aveditor/widgets/premium_export_sheet.dart' show AdUnlockResult;
import 'package:flutter/material.dart';

/// Tests: stands in for the ad.
@visibleForTesting
AiRunAd Function()? debugAllInOneAd;

/// What the AI all-in-one should put in, then its progress. Pops with the
/// [AllInOneEdit] once it is made, or with nothing when left before.
class AllInOneScreen extends StatefulWidget {
  const AllInOneScreen({
    super.key,
    required this.project,
    required this.frameHeight,
    required this.edited,
    this.service,
  });

  /// Only read.
  final VideoProject project;

  /// Of the video, in overlay units.
  final double frameHeight;

  /// The user has a timeline of their own already, which it takes over.
  final bool edited;

  /// Tests pass their own.
  @visibleForTesting
  final AllInOneService? service;

  @override
  State<AllInOneScreen> createState() => _AllInOneScreenState();
}

class _AllInOneScreenState extends State<AllInOneScreen> with AnalyticsScreen {
  @override
  String get analyticsScreen => 'all_in_one';

  late final _service = widget.service ?? AllInOneService();

  /// Null until the last choices are read.
  AllInOneOptions? _options;
  FreeAiRun? _freeRun;
  (AllInOnePhase, double?)? _progress;
  var _stopping = false;

  /// Completes when the running one is stopped, also while it waits for the ad.
  Completer<void>? _stopped;
  var _detailsOpen = false;

  /// Pictures out of the user's clips, as they are read.
  List<AllInOneStill> _stills = const [];
  static const _stillCount = 6;

  final _scroll = ScrollController();

  /// Clips of the user's, all together.
  late final Duration _source = _footage.fold(
    Duration.zero,
    (sum, footage) => sum + footage.end,
  );
  late final _footage = allInOneFootage(widget.project);

  /// The user gave the project a frame of its own.
  bool get _ownRatio => widget.project.canvas != CanvasRatio.original;

  bool get _tooLong => _source > allInOneMaxSource;

  @override
  void initState() {
    super.initState();
    unawaited(_load());
    unawaited(
      loadAllInOneStills(
        widget.project,
        count: _stillCount,
        onStills: (stills) => setState(() => _stills = stills),
        cancelled: () => !mounted,
      ),
    );
    unawaited(_prepareAd());
  }

  @override
  void dispose() {
    if (_progress != null) _stop();
    _scroll.dispose();
    super.dispose();
  }

  Future<void> _load() async {
    final options = await AllInOneOptions.load();
    await _readFreeRun();
    if (!mounted) return;
    _change(_ownRatio ? options.copyWith(vertical: false) : options);
  }

  /// The balance and today's ad runs; the ad itself is loaded ahead of the tap.
  Future<void> _prepareAd() async {
    await CreditService.instance.refresh();
    await _readFreeRun();
    if (mounted && _freeRun == null && _adAllowed) preloadAutoCaptionAd();
  }

  AdRuns? get _adRuns => CreditService.instance.adRuns(allInOneFeatureId);

  bool get _adAllowed => PlatformHelper.supportsAds && (_adRuns?.left ?? 0) > 0;

  Future<void> _readFreeRun() async {
    final run = await FreeAiRun.next(
      FirstFreeRun.allInOne,
      AiRetryPass.allInOne,
    );
    if (mounted) setState(() => _freeRun = run);
  }

  void _change(AllInOneOptions options) => setState(() => _options = options);

  void _cancel() {
    setState(() => _stopping = true);
    _stop();
  }

  void _stop() {
    _service.cancel();
    if (_stopped case final stopped? when !stopped.isCompleted) {
      stopped.complete();
    }
  }

  /// The themes music and transitions come from, fetched now if they are not
  /// here yet. Empty when that fails, which is told, or the user stopped it.
  Future<List<AutoCutTheme>> _readThemes() async {
    final service = AutoCutThemeService.shared;
    await service.ensureLoaded();
    if (!mounted || _stopping) return const [];
    if (service.themes.isEmpty) {
      showLoggedSnackBar(context, context.l10n.allInOneOffline);
    }
    return service.themes;
  }

  Future<void> _start(AutoCaptionPayment payment) async {
    final options = _options;
    if (options == null || _progress != null || _tooLong) return;
    final l10n = context.l10n;
    final navigator = Navigator.of(context);
    final locale = Localizations.localeOf(context);
    final analytics = AnalyticsService.instance;
    final props = {'pay': payment.name, 'edited': widget.edited};
    final started = DateTime.now();
    setState(() {
      _progress = (AllInOnePhase.looking, 0);
      _stopping = false;
    });
    final themes = await _readThemes();
    if (themes.isEmpty) {
      if (mounted) setState(() => _progress = null);
      return;
    }
    final stopped = _stopped = Completer<void>();
    // It plays while the video is looked at.
    final ad = payment == AutoCaptionPayment.ad
        ? debugAllInOneAd?.call() ?? AiRunAd.watch(action: allInOneFeatureId)
        : AiRunAd.none();
    AdUnlockResult? unpaid;
    unawaited(
      ad.unlocked.then((result) {
        if (result == AdUnlockResult.unlocked || stopped.isCompleted) return;
        unpaid = result;
        _stop();
      }),
    );
    analytics.log('all_in_one_start', {
      ...props,
      'source_s': _source.inSeconds,
      'clips': widget.project.segments.length,
      'vertical': options.vertical,
      'title_stays': options.titleStays,
      'captions_at': options.captionsAt.name,
      'captions': options.captions,
      'narration': options.speaks,
      'sound_words': options.soundWords,
      'speech': options.speech,
      'music': options.music,
      'closing': options.closing,
      'wish': options.wish.isNotEmpty,
    });
    unawaited(options.save(withRatio: !_ownRatio));
    try {
      final edit = await _service.make(
        widget.project,
        options: options,
        themes: themes,
        locale: locale,
        paidWith: payment.name,
        paid: Future.any([ad.unlocked, stopped.future]),
        frameHeight: options.vertical
            ? kOverlayFrameWidth / CanvasRatio.vertical.frameAspect(0)
            : widget.frameHeight,
        onProgress: _show,
      );
      if (payment == AutoCaptionPayment.pass) {
        await AiRetryPass.allInOne.use();
      }
      await FirstFreeRun.allInOne.use();
      analytics.log('all_in_one_made', {
        ...props,
        'theme': edit.themeId,
        'clips': edit.segments.length,
        'captions': edit.captionCount,
        'music': !edit.missesMusic,
        'closing': edit.assets.isNotEmpty,
        'voice': !edit.missesVoice,
        'heard': !edit.missesSpeech,
        'make_ms': DateTime.now().difference(started).inMilliseconds,
      });
      // Not behind the ad's end card.
      await ad.closed;
      if (mounted) navigator.pop(edit);
    } on AutoCaptionCancelled {
      if (unpaid case final result?) {
        final offline = result == AdUnlockResult.offline;
        analytics.log('all_in_one_failed', {
          ...props,
          'reason': offline ? 'offline' : 'ad_skipped',
        });
        if (!mounted) return;
        showLoggedSnackBar(
          context,
          offline ? l10n.allInOneOffline : l10n.allInOneAdNotFinished,
        );
        return;
      }
      analytics.log('all_in_one_cancelled', {
        ...props,
        'phase': _progress?.$1.name,
      });
      await _keepRun(payment, ad, failed: false);
    } catch (error, stack) {
      final code = error is AutoCaptionException ? error.code : null;
      analytics.log('all_in_one_failed', {
        ...props,
        'reason': code ?? 'exception',
        'phase': _progress?.$1.name,
        if (code == null) ...errorProps(error),
      });
      if (code == 'free_used') await FirstFreeRun.allInOne.use();
      // So that the message is seen, and the ad counts as watched.
      await ad.closed;
      final saved = await _keepRun(payment, ad, failed: code != 'free_used');
      if (!mounted) return;
      showLoggedSnackBar(
        context,
        _failure(l10n, code, saved: saved),
        error: code == null ? error : null,
        stackTrace: code == null ? stack : null,
      );
    } finally {
      await _readFreeRun();
      if (mounted) setState(() => _progress = null);
    }
  }

  void _show(AllInOnePhase phase, double? progress) {
    if (mounted) setState(() => _progress = (phase, progress));
  }

  /// Nothing came of a run, by itself or ([failed] false) because the user
  /// stopped it. Whether the next one is free because this one was paid for.
  Future<bool> _keepRun(
    AutoCaptionPayment payment,
    AiRunAd ad, {
    required bool failed,
  }) async {
    // The server gives back what it was paid only when it fails itself.
    final spent = _service.planned || (!failed && _service.asked);
    if (!spent) {
      // An ad that was watched is paid, whoever stopped it.
      if (!failed && payment != AutoCaptionPayment.ad) return false;
      return keepAiRun(
        payment: payment,
        ad: ad,
        firstRun: FirstFreeRun.allInOne,
        pass: AiRetryPass.allInOne,
      );
    }
    // A saved run that keeps giving nothing is not saved for ever.
    if (payment == AutoCaptionPayment.pass) {
      return AiRetryPass.allInOne.failed();
    }
    await FirstFreeRun.allInOne.use();
    await AiRetryPass.allInOne.grant();
    return true;
  }

  String _failure(AppLocalizations l10n, String? code, {required bool saved}) =>
      switch (code) {
        'insufficient_credits' ||
        'needs_credits' => l10n.autoCaptionsCreditsShort,
        'free_used' => l10n.allInOneFreeUsed,
        _ when saved => l10n.allInOneFailedSaved,
        'network' => l10n.allInOneOffline,
        _ => l10n.allInOneFailed,
      };

  Widget _choice<T>(
    String key,
    List<T> values, {
    required T selected,
    required String Function(T value) label,
    required void Function(T value) onPick,
  }) => Wrap(
    spacing: AppSpace.s,
    runSpacing: AppSpace.s,
    children: [
      for (final (i, value) in values.indexed)
        AppPill(
          key: Key('all-in-one-$key-$i'),
          label: label(value),
          selected: value == selected,
          onTap: () => onPick(value),
        ),
    ],
  );

  Widget _toggle(
    String key, {
    required IconData icon,
    required String title,
    String? body,
    required bool value,
    required ValueChanged<bool>? onChanged,
  }) => AppRow(
    icon: icon,
    title: title,
    subtitle: body == null ? null : Text(body),
    enabled: onChanged != null,
    onTap: onChanged == null ? null : () => onChanged(!value),
    trailing: Switch.adaptive(
      key: Key('all-in-one-$key'),
      value: value,
      onChanged: onChanged,
    ),
  );

  /// Height of the colours behind the page, below the status bar.
  static const _glow = 290.0;
  static const _glowMaking = 470.0;

  /// Width / height the project has now.
  double get _aspect => kOverlayFrameWidth / widget.frameHeight;

  /// Of what is folded away.
  String _whatIsOn(AppLocalizations l10n, AllInOneOptions options) => [
    if (options.captions || options.speech) l10n.allInOneOnCaptions,
    if (options.music) l10n.allInOneOnMusic,
    if (options.closing) l10n.allInOneOnClosing,
  ].join(' · ');

  Widget _buildOptions(AppLocalizations l10n, AllInOneOptions options) {
    const gap = SizedBox(height: AppSpace.xl);
    const labelGap = SizedBox(height: AppSpace.s);
    return ListView(
      controller: _scroll,
      padding: const EdgeInsets.fromLTRB(
        AppSpace.page,
        AppSpace.s,
        AppSpace.page,
        AppSpace.xl,
      ),
      keyboardDismissBehavior: ScrollViewKeyboardDismissBehavior.onDrag,
      children: [
        AppPageWidth(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              AllInOneHero(
                stills: _stills,
                clips: _footage.length,
                aspect: options.vertical
                    ? CanvasRatio.vertical.frameAspect(0)
                    : _aspect,
                ratioLabel:
                    (options.vertical
                            ? CanvasRatio.vertical
                            : widget.project.canvas)
                        .ratioLabel,
              ),
              const SizedBox(height: AppSpace.l),
              OneLineText(
                l10n.allInOneHeadline,
                style: AppType.title.copyWith(
                  fontSize: 18,
                  color: Colors.white,
                ),
              ),
              const SizedBox(height: AppSpace.xs),
              Text(
                widget.edited ? l10n.allInOneEditorIntro : l10n.allInOneIntro,
                textAlign: TextAlign.center,
                style: AppType.caption.copyWith(color: Colors.white70),
              ),
              if (_source > SceneClipService.maxDuration && !_tooLong) ...[
                labelGap,
                Text(
                  l10n.allInOneLongNote(
                    aiLengthLabel(l10n, SceneClipService.maxDuration),
                  ),
                  key: const Key('all-in-one-long-note'),
                  textAlign: TextAlign.center,
                  style: AppType.caption.copyWith(color: Colors.white70),
                ),
              ],
              // Nothing to choose when it is upright already.
              if (widget.project.canvas != CanvasRatio.vertical) ...[
                const SizedBox(height: AppSpace.page),
                Row(
                  children: [
                    Expanded(
                      child: FrameChoice(
                        key: const Key('all-in-one-ratio-0'),
                        aspect: CanvasRatio.vertical.frameAspect(0),
                        title: l10n.allInOneRatioVertical,
                        note: l10n.allInOneRatioVerticalNote,
                        selected: options.vertical,
                        onTap: () =>
                            _change(_options!.copyWith(vertical: true)),
                      ),
                    ),
                    const SizedBox(width: 10),
                    Expanded(
                      child: FrameChoice(
                        key: const Key('all-in-one-ratio-1'),
                        aspect: _aspect,
                        title: _ownRatio
                            ? widget.project.canvas.ratioLabel
                            : l10n.allInOneRatioOriginal,
                        note: _ownRatio
                            ? l10n.allInOneRatioProjectNote
                            : l10n.allInOneRatioOriginalNote,
                        selected: !options.vertical,
                        onTap: () =>
                            _change(_options!.copyWith(vertical: false)),
                      ),
                    ),
                  ],
                ),
              ],
              const SizedBox(height: AppSpace.m),
              AppGroup(
                dividerIndent: AppSpace.l,
                children: [
                  _toggle(
                    'narration',
                    icon: Icons.record_voice_over_outlined,
                    title: l10n.allInOneNarration,
                    body: l10n.allInOneNarrationBody,
                    value: options.speaks,
                    // It reads the captions the AI writes.
                    onChanged: (v) => _change(
                      _options!.copyWith(narration: v, captions: v ? v : null),
                    ),
                  ),
                  if (options.speaks)
                    Padding(
                      padding: const EdgeInsets.all(AppSpace.m),
                      child: AppSegments(
                        keyOf: (i) => Key('all-in-one-voice-$i'),
                        labels: [
                          for (final gender in NarrationGender.values)
                            switch (gender) {
                              NarrationGender.female =>
                                l10n.allInOneVoiceFemale,
                              NarrationGender.male => l10n.allInOneVoiceMale,
                            },
                        ],
                        selected: options.voice.gender.index,
                        onPick: (i) => _change(
                          _options!.copyWith(
                            voice: NarrationVoice(
                              NarrationGender.values[i],
                              options.voice.tone,
                            ),
                          ),
                        ),
                      ),
                    ),
                ],
              ),
              const SizedBox(height: AppSpace.m),
              AiRequestField(
                key: const Key('all-in-one-wish'),
                initial: options.wish,
                title: l10n.sceneCaptionsFocus,
                hint: l10n.allInOneWishHint,
                note: l10n.allInOneLengthNote,
                onChanged: (v) => _options = _options?.copyWith(wish: v.trim()),
              ),
              const SizedBox(height: AppSpace.m),
              AppGroup(
                children: [
                  AppRow(
                    key: const Key('all-in-one-details'),
                    icon: Icons.tune_rounded,
                    title: l10n.allInOneDetails,
                    trailing: Row(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        if (!_detailsOpen)
                          ConstrainedBox(
                            constraints: const BoxConstraints(maxWidth: 125),
                            child: OneLineText(
                              _whatIsOn(l10n, options),
                              style: AppType.caption,
                            ),
                          ),
                        const SizedBox(width: AppSpace.xs),
                        Icon(
                          _detailsOpen
                              ? Icons.expand_less_rounded
                              : Icons.expand_more_rounded,
                          size: 22,
                          color: AppTheme.muted,
                        ),
                      ],
                    ),
                    onTap: () => setState(() => _detailsOpen = !_detailsOpen),
                  ),
                  if (_detailsOpen) ...[
                    _toggle(
                      'captions',
                      icon: Icons.auto_awesome_rounded,
                      title: l10n.captionKindScene,
                      body: l10n.captionKindSceneBody,
                      value: options.captions,
                      onChanged: (v) =>
                          _change(_options!.copyWith(captions: v)),
                    ),
                    _toggle(
                      'speech',
                      icon: Icons.mic_none_rounded,
                      title: l10n.captionKindSpeech,
                      body: l10n.allInOneSpeechBody,
                      value: options.speech,
                      onChanged: (v) => _change(_options!.copyWith(speech: v)),
                    ),
                    _toggle(
                      'sound-words',
                      icon: Icons.bolt_rounded,
                      title: l10n.allInOneSoundWords,
                      body: l10n.allInOneSoundWordsBody,
                      value: options.soundWords,
                      onChanged: (v) =>
                          _change(_options!.copyWith(soundWords: v)),
                    ),
                    _toggle(
                      'music',
                      icon: Icons.music_note_rounded,
                      title: l10n.allInOneMusic,
                      value: options.music,
                      onChanged: (v) => _change(_options!.copyWith(music: v)),
                    ),
                    _toggle(
                      'closing',
                      icon: Icons.movie_filter_outlined,
                      title: l10n.allInOneClosing,
                      body: l10n.allInOneClosingBody,
                      value: options.closing,
                      onChanged: (v) => _change(_options!.copyWith(closing: v)),
                    ),
                  ],
                ],
              ),
              if (_detailsOpen) ...[
                gap,
                AppSectionLabel(l10n.allInOneTitleSection),
                labelGap,
                _choice(
                  'title',
                  const [true, false],
                  selected: options.titleStays,
                  label: (stays) =>
                      stays ? l10n.allInOneTitleStays : l10n.allInOneTitleStart,
                  onPick: (v) => _change(_options!.copyWith(titleStays: v)),
                ),
                if (options.captions || options.speech) ...[
                  gap,
                  AppSectionLabel(l10n.allInOneCaptionPlace),
                  labelGap,
                  _choice(
                    'captions-at',
                    AiTextPlace.values,
                    selected: options.captionsAt,
                    label: (place) => switch (place) {
                      AiTextPlace.top => l10n.allInOnePlaceTop,
                      AiTextPlace.center => l10n.allInOnePlaceCenter,
                      AiTextPlace.bottom => l10n.allInOnePlaceBottom,
                    },
                    onPick: (v) => _change(_options!.copyWith(captionsAt: v)),
                  ),
                ],
              ],
            ],
          ),
        ),
      ],
    );
  }

  /// No price to start with, and it is not being fetched: offline.
  bool get _missesPrice =>
      _freeRun == null &&
      !CreditService.instance.isRefreshing &&
      CreditService.instance.featureCost(allInOneFeatureId) == 0;

  List<Widget> _buildRetry(AppLocalizations l10n) => [
    Text(l10n.allInOneOffline, style: AppType.body),
    const SizedBox(height: AppSpace.m),
    FilledButton(
      key: const Key('all-in-one-retry'),
      onPressed: () => unawaited(CreditService.instance.refresh()),
      child: Text(l10n.retry),
    ),
  ];

  Widget _buildPay(AppLocalizations l10n) => DecoratedBox(
    decoration: const BoxDecoration(
      color: AppTheme.surface,
      border: Border(top: BorderSide(color: AppTheme.hairline)),
    ),
    child: SafeArea(
      top: false,
      minimum: const EdgeInsets.only(bottom: AppSpace.m),
      child: AppPageWidth(
        child: Padding(
          padding: const EdgeInsets.fromLTRB(
            AppSpace.page,
            AppSpace.m,
            AppSpace.page,
            0,
          ),
          child: _tooLong
              ? Text(
                  l10n.allInOneTooLong(aiLengthLabel(l10n, allInOneMaxSource)),
                  key: const Key('all-in-one-too-long'),
                  style: AppType.body.copyWith(color: AppTheme.danger),
                )
              : ListenableBuilder(
                  listenable: CreditService.instance,
                  builder: (_, _) => Column(
                    mainAxisSize: MainAxisSize.min,
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      ...(_missesPrice
                          ? _buildRetry(l10n)
                          : aiPayButtons(
                              context,
                              context,
                              keyPrefix: 'all-in-one',
                              labels: AiPayLabels(
                                watchAd: l10n.allInOneWatchAd,
                                subscribeToUse: l10n.allInOneSubscribeToUse,
                                subscribersOnly: l10n.allInOneSubscribersOnly,
                                free: (
                                  first: l10n.allInOneFirstFree,
                                  firstNote: l10n.allInOneFirstFreeNote,
                                  retry: l10n.allInOneRetryFree,
                                  retryNote: l10n.allInOneRetryFreeNote,
                                ),
                                pair: (
                                  credits: l10n.allInOneUseCredits,
                                  left: l10n.allInOneCreditsLeft,
                                  ad: l10n.allInOneWithAd,
                                  adLimit: switch (_adRuns?.perDay) {
                                    final count? when count > 0 =>
                                      l10n.allInOneAdPerDay(count),
                                    _ => null,
                                  },
                                ),
                              ),
                              featureId: allInOneFeatureId,
                              units: 1,
                              adAllowed: _adAllowed,
                              plansLead: true,
                              adNote: switch (_adRuns) {
                                final runs? when runs.perDay > 0 =>
                                  runs.left > 0
                                      ? l10n.allInOneAdNote(runs.perDay)
                                      : l10n.allInOneAdUsed,
                                _ => null,
                              },
                              onStart: (payment) => unawaited(_start(payment)),
                              freeRun: _freeRun,
                              onCreditsChanged: () => setState(() {}),
                            )),
                      const SizedBox(height: AppSpace.s),
                      // What is sent, before anything is.
                      Text(
                        l10n.sceneCaptionsPrivacy,
                        textAlign: TextAlign.center,
                        style: AppType.micro,
                      ),
                    ],
                  ),
                ),
        ),
      ),
    ),
  );

  Widget _buildMaking(
    AppLocalizations l10n,
    AllInOnePhase phase,
    double? progress,
  ) => SafeArea(
    top: false,
    child: Column(
      children: [
        Expanded(
          child: AllInOneMaking(
            key: const Key('all-in-one-progress'),
            stills: _stills,
            phase: phase,
            progress: progress,
            speaks: _options?.speaks ?? false,
          ),
        ),
        const SizedBox(height: AppSpace.s),
        Text(l10n.autoCaptionsKeepOpen, style: AppType.caption),
        TextButton(
          key: const Key('all-in-one-cancel'),
          onPressed: _stopping ? null : _cancel,
          child: Text(MaterialLocalizations.of(context).cancelButtonLabel),
        ),
        const SizedBox(height: AppSpace.s),
      ],
    ),
  );

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    final progress = _progress;
    final options = _options;
    return PopScope(
      canPop: progress == null,
      child: Stack(
        children: [
          const Positioned.fill(child: ColoredBox(color: AppTheme.background)),
          // Goes up with the page, so that nothing is cut off on it.
          ListenableBuilder(
            listenable: _scroll,
            builder: (context, glow) => Positioned(
              left: 0,
              right: 0,
              top: progress == null && _scroll.hasClients
                  ? math.min(0, -_scroll.offset)
                  : 0,
              height:
                  MediaQuery.paddingOf(context).top +
                  (progress == null ? _glow : _glowMaking),
              child: glow!,
            ),
            child: GlowBackdrop(
              colors: HomeBannerPage.allInOne.colors,
              fadeFrom: 0.45,
            ),
          ),
          Scaffold(
            key: const Key('all-in-one'),
            backgroundColor: Colors.transparent,
            appBar: AppBar(
              backgroundColor: Colors.transparent,
              automaticallyImplyLeading: progress == null,
              title: Text(l10n.allInOne),
            ),
            // Hidden while typing so it doesn't ride up on the keyboard.
            bottomNavigationBar:
                progress != null ||
                    options == null ||
                    MediaQuery.viewInsetsOf(context).bottom > 0
                ? null
                : _buildPay(l10n),
            body: progress != null
                ? _buildMaking(l10n, progress.$1, progress.$2)
                : options == null
                ? const SizedBox.shrink()
                : _buildOptions(l10n, options),
          ),
        ],
      ),
    );
  }
}

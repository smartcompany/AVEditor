import 'dart:async';

import 'package:aveditor/l10n/app_localizations.dart';
import 'package:aveditor/l10n/l10n_extensions.dart';
import 'package:aveditor/models/video_project.dart';
import 'package:aveditor/services/ai_retry_pass.dart';
import 'package:aveditor/services/ai_run_payment.dart';
import 'package:aveditor/services/all_in_one/all_in_one_footage.dart';
import 'package:aveditor/services/all_in_one/all_in_one_options.dart';
import 'package:aveditor/services/all_in_one/all_in_one_service.dart';
import 'package:aveditor/services/analytics_service.dart';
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
import 'package:aveditor/widgets/ai_request_field.dart';
import 'package:aveditor/widgets/app_ui.dart';
import 'package:aveditor/widgets/auto_captions_sheet.dart';
import 'package:aveditor/widgets/convert_progress_view.dart';
import 'package:flutter/material.dart';

/// Whether the AI all-in-one can be had: the server prices it, and there are
/// themes to take music and transitions from.
bool get allInOneAvailable =>
    AutoCutThemeService.shared.themes.isNotEmpty &&
    CreditService.instance.featureCost(allInOneFeatureId) > 0;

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

  /// Clips of the user's, all together.
  late final Duration _source = allInOneFootage(
    widget.project,
  ).fold(Duration.zero, (sum, footage) => sum + footage.end);

  bool get _tooLong => _source > allInOneMaxSource;

  @override
  void initState() {
    super.initState();
    unawaited(CreditService.instance.refresh());
    unawaited(_load());
  }

  @override
  void dispose() {
    if (_progress != null) _service.cancel();
    super.dispose();
  }

  Future<void> _load() async {
    final options = await AllInOneOptions.load();
    await _readFreeRun();
    if (mounted) setState(() => _options = options);
  }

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
    _service.cancel();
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
    analytics.log('all_in_one_start', {
      ...props,
      'source_s': _source.inSeconds,
      'clips': widget.project.segments.length,
      'length': options.length.seconds,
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
    unawaited(options.save());
    try {
      final edit = await _service.make(
        widget.project,
        options: options,
        themes: AutoCutThemeService.shared.themes,
        locale: locale,
        paidWith: payment.name,
        frameHeight: widget.frameHeight,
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
      if (mounted) navigator.pop(edit);
    } on AutoCaptionCancelled {
      analytics.log('all_in_one_cancelled', {
        ...props,
        'phase': _progress?.$1.name,
      });
      await _keepRun(payment, failed: false);
    } catch (error, stack) {
      final code = error is AutoCaptionException ? error.code : null;
      analytics.log('all_in_one_failed', {
        ...props,
        'reason': code ?? 'exception',
        'phase': _progress?.$1.name,
        if (code == null) ...errorProps(error),
      });
      if (code == 'free_used') await FirstFreeRun.allInOne.use();
      final saved = await _keepRun(payment, failed: code != 'free_used');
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
    AutoCaptionPayment payment, {
    required bool failed,
  }) async {
    // The server gives back what it was paid only when it fails itself.
    final spent = _service.planned || (!failed && _service.asked);
    if (!spent) {
      if (!failed) return false;
      return keepAiRun(
        payment: payment,
        ad: AiRunAd.none(),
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

  Widget _buildOptions(AppLocalizations l10n, AllInOneOptions options) {
    const gap = SizedBox(height: AppSpace.xl);
    const labelGap = SizedBox(height: AppSpace.s);
    return ListView(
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
              Text(
                widget.edited ? l10n.allInOneEditorIntro : l10n.allInOneIntro,
                style: AppType.body.copyWith(color: AppTheme.muted),
              ),
              gap,
              AppSectionLabel(l10n.allInOneLength),
              labelGap,
              _choice(
                'length',
                AllInOneLength.values,
                selected: options.length,
                label: (v) => aiLengthLabel(l10n, Duration(seconds: v.seconds)),
                onPick: (v) => _change(_options!.copyWith(length: v)),
              ),
              if (_source.inSeconds < options.length.seconds) ...[
                labelGap,
                Text(
                  l10n.allInOneShortNote(aiLengthLabel(l10n, _source)),
                  key: const Key('all-in-one-short-note'),
                  style: AppType.caption,
                ),
              ],
              if (_source > SceneClipService.maxDuration && !_tooLong) ...[
                labelGap,
                Text(
                  l10n.allInOneLongNote(
                    aiLengthLabel(l10n, SceneClipService.maxDuration),
                  ),
                  key: const Key('all-in-one-long-note'),
                  style: AppType.caption,
                ),
              ],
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
              gap,
              AppSectionLabel(l10n.allInOneAdd),
              labelGap,
              AppGroup(
                children: [
                  _toggle(
                    'captions',
                    icon: Icons.auto_awesome_rounded,
                    title: l10n.captionKindScene,
                    body: l10n.captionKindSceneBody,
                    value: options.captions,
                    onChanged: (v) => _change(_options!.copyWith(captions: v)),
                  ),
                  // It reads those captions.
                  if (options.captions)
                    _toggle(
                      'narration',
                      icon: Icons.record_voice_over_outlined,
                      title: l10n.allInOneNarration,
                      body: l10n.allInOneNarrationBody,
                      value: options.narration,
                      onChanged: (v) =>
                          _change(_options!.copyWith(narration: v)),
                    ),
                  if (options.speaks)
                    AppRow(
                      icon: Icons.person_outline_rounded,
                      title: l10n.narrationGender,
                      trailing: _choice(
                        'voice',
                        NarrationGender.values,
                        selected: options.voice.gender,
                        label: (gender) => switch (gender) {
                          NarrationGender.female => l10n.narrationGenderFemale,
                          NarrationGender.male => l10n.narrationGenderMale,
                        },
                        onPick: (gender) => _change(
                          _options!.copyWith(
                            voice: NarrationVoice(gender, options.voice.tone),
                          ),
                        ),
                      ),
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
              gap,
              AppSectionLabel(l10n.sceneCaptionsFocus),
              labelGap,
              AiRequestField(
                key: const Key('all-in-one-wish'),
                initial: options.wish,
                onChanged: (v) => _options = _options?.copyWith(wish: v.trim()),
              ),
              gap,
              // What is sent, before anything is.
              Text(l10n.sceneCaptionsPrivacy, style: AppType.caption),
            ],
          ),
        ),
      ],
    );
  }

  Widget _buildPay(AppLocalizations l10n) => SafeArea(
    minimum: const EdgeInsets.only(bottom: AppSpace.l),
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
                  children: aiPayButtons(
                    context,
                    context,
                    keyPrefix: 'all-in-one',
                    labels: AiPayLabels(
                      watchAd: '',
                      subscribeToUse: l10n.allInOneSubscribeToUse,
                      subscribersOnly: l10n.allInOneSubscribersOnly,
                      free: (
                        first: l10n.allInOneFirstFree,
                        firstNote: l10n.allInOneFirstFreeNote,
                        retry: l10n.allInOneRetryFree,
                        retryNote: l10n.allInOneRetryFreeNote,
                      ),
                    ),
                    featureId: allInOneFeatureId,
                    units: 1,
                    adAllowed: false,
                    onStart: (payment) => unawaited(_start(payment)),
                    freeRun: _freeRun,
                    onCreditsChanged: () => setState(() {}),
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
  ) => Center(
    child: SingleChildScrollView(
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          ConvertProgressView(
            key: const Key('all-in-one-progress'),
            label: switch (phase) {
              AllInOnePhase.looking => l10n.allInOneLooking,
              AllInOnePhase.listening => l10n.allInOneListening,
              AllInOnePhase.planning => l10n.allInOnePlanning,
              AllInOnePhase.speaking => l10n.allInOneSpeaking,
              AllInOnePhase.finishing => l10n.allInOneFinishing,
            },
            progress: progress,
          ),
          const SizedBox(height: AppSpace.xl),
          Text(l10n.autoCaptionsKeepOpen, style: AppType.caption),
          const SizedBox(height: AppSpace.m),
          TextButton(
            key: const Key('all-in-one-cancel'),
            onPressed: _stopping ? null : _cancel,
            child: Text(MaterialLocalizations.of(context).cancelButtonLabel),
          ),
        ],
      ),
    ),
  );

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    final progress = _progress;
    final options = _options;
    return PopScope(
      canPop: progress == null,
      child: Scaffold(
        key: const Key('all-in-one'),
        appBar: AppBar(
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
    );
  }
}

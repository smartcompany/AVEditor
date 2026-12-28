import 'dart:async';
import 'dart:io';

import 'package:audioplayers/audioplayers.dart';
import 'package:aveditor/l10n/app_localizations.dart';
import 'package:aveditor/l10n/l10n_extensions.dart';
import 'package:aveditor/models/text_overlay.dart';
import 'package:aveditor/services/analytics_service.dart';
import 'package:aveditor/services/ai_run_payment.dart';
import 'package:aveditor/services/auto_caption_ad.dart';
import 'package:aveditor/services/credit_service.dart';
import 'package:aveditor/services/narration_service.dart';
import 'package:aveditor/theme/app_theme.dart';
import 'package:aveditor/widgets/sheet_body.dart';
import 'package:aveditor/utils/logged_snackbar.dart';
import 'package:aveditor/utils/platform_helper.dart';
import 'package:aveditor/widgets/app_ui.dart';
import 'package:aveditor/widgets/auto_captions_sheet.dart';
import 'package:aveditor/widgets/premium_export_sheet.dart' show AdUnlockResult;
import 'package:flutter/material.dart';
import 'package:path/path.dart' as p;
import 'package:path_provider/path_provider.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:uuid/uuid.dart';

/// Credit id of AI narration (the dashboard "크레딧 · AI" tab sets its cost).
const aiNarrationFeatureId = 'ai_narration';

const _prefEngine = 'narration_engine';
const _prefGender = 'narration_gender';
const _prefTone = 'narration_tone';

/// Languages the AI voice samples exist in (`server/public/narration`).
const _sampleLanguages = {'ko', 'en', 'ja', 'zh'};

/// [d] as a short spoken length ("1분 10초"), to the nearest 5 s (≥ 5 s).
String narrationLengthLabel(AppLocalizations l10n, Duration d) => aiLengthLabel(
  l10n,
  Duration(seconds: ((d.inMilliseconds / 5000).round() * 5).clamp(5, 1 << 30)),
);

/// What the user picked on the narration sheet.
class NarrationRequest {
  const NarrationRequest({
    required this.engine,
    required this.voice,
    required this.payment,
  });

  final NarrationEngine engine;
  final NarrationVoice voice;

  /// How the AI voice is paid; null for the device voice (free).
  final AutoCaptionPayment? payment;
}

/// AI captions are in ([doneText] says how many): tells where to move them and
/// asks whether a voice should read them too. Closing the dialog is a no.
Future<bool> askForNarration(BuildContext context, String doneText) async {
  final yes = await showDialog<bool>(
    context: context,
    builder: (dialogContext) {
      final l10n = dialogContext.l10n;
      return AlertDialog(
        key: const Key('narration-offer'),
        title: Text(l10n.narrationOfferTitle),
        content: SingleChildScrollView(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(doneText),
              const SizedBox(height: AppSpace.m),
              Text(l10n.captionPlaceHint),
            ],
          ),
        ),
        actions: [
          TextButton(
            key: const Key('narration-offer-no'),
            onPressed: () => Navigator.of(dialogContext).pop(false),
            child: Text(l10n.narrationOfferNo),
          ),
          FilledButton(
            key: const Key('narration-offer-yes'),
            onPressed: () => Navigator.of(dialogContext).pop(true),
            child: Text(l10n.narrationOfferYes),
          ),
        ],
      );
    },
  );
  return yes ?? false;
}

/// Makes a narration of the texts in [overlays] (stickers and empty texts are
/// skipped), hands it to [place] and says how many were placed.
Future<void> narrateOverlays(
  BuildContext context,
  Iterable<TextOverlay> overlays, {
  required Future<int> Function(List<NarrationAudio> audios) place,
}) async {
  final audios = await makeNarration(context, [
    for (final o in overlays)
      if (!o.isSticker && o.text.trim().isNotEmpty)
        NarrationLine(overlayId: o.id, text: o.text.trim(), start: o.start),
  ]);
  if (audios == null || audios.isEmpty || !context.mounted) return;
  final placed = await place(audios);
  if (!context.mounted || placed == 0) return;
  showLoggedSnackBar(context, context.l10n.narrationDone(placed));
}

/// Tests put their own ad here.
@visibleForTesting
AiRunAd Function()? debugNarrationAd;

/// Picks a voice, pays for the AI voice (ad or credits) and speaks [lines]
/// with a progress dialog. An ad plays while the voice is being made. Returns the spoken files (in a temp folder), or
/// null when dismissed, cancelled or failed (failures are shown).
Future<List<NarrationAudio>?> makeNarration(
  BuildContext context,
  List<NarrationLine> lines,
) async {
  final l10n = context.l10n;
  if (lines.isEmpty) {
    showLoggedSnackBar(context, l10n.narrationNoTexts);
    return null;
  }
  final request = await showNarrationSheet(context, lines: lines);
  if (request == null || !context.mounted) return null;
  final cloud = request.engine == NarrationEngine.cloud;
  final analytics = AnalyticsService.instance;
  final props = {
    'engine': request.engine.name,
    'voice': request.voice.cloudId,
    'count': lines.length,
    if (cloud) 'pay': request.payment?.name,
  };
  analytics.log('narration_start', props);

  final withAd = cloud && request.payment == AutoCaptionPayment.ad;
  final ad = withAd
      ? debugNarrationAd?.call() ?? AiRunAd.watch(action: aiNarrationFeatureId)
      : AiRunAd.none();

  final service = NarrationService.instance;
  final progress = ValueNotifier<NarrationProgress>((
    done: 0,
    total: lines.length,
    waiting: false,
  ));
  // It may open late (behind the ad), and never once it is no longer wanted.
  var dialogOpen = false;
  var dialogWanted = true;
  final cancelSignal = Completer<void>();
  void cancel() {
    service.cancel();
    if (!cancelSignal.isCompleted) cancelSignal.complete();
  }

  final nav = Navigator.of(context, rootNavigator: true);
  void openDialog() {
    if (!dialogWanted || dialogOpen || !context.mounted) return;
    dialogOpen = true;
    unawaited(
      showDialog<void>(
        context: context,
        barrierDismissible: false,
        builder: (dialogContext) => PopScope(
          canPop: false,
          child: AlertDialog(
            key: const Key('narration-progress'),
            title: Text(l10n.narrationProgressTitle),
            content: ValueListenableBuilder<NarrationProgress>(
              valueListenable: progress,
              builder: (context, value, _) => Column(
                mainAxisSize: MainAxisSize.min,
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(l10n.narrationProgress(value.done, value.total)),
                  const SizedBox(height: 12),
                  LinearProgressIndicator(
                    value: value.total == 0 ? null : value.done / value.total,
                  ),
                  if (value.waiting) ...[
                    const SizedBox(height: 12),
                    Text(
                      l10n.narrationWaiting,
                      style: Theme.of(
                        context,
                      ).textTheme.bodySmall?.copyWith(color: AppTheme.muted),
                    ),
                  ],
                ],
              ),
            ),
            actions: [
              TextButton(
                key: const Key('narration-cancel'),
                onPressed: cancel,
                child: Text(
                  MaterialLocalizations.of(dialogContext).cancelButtonLabel,
                ),
              ),
            ],
          ),
        ),
      ).whenComplete(() => dialogOpen = false),
    );
  }

  void closeDialog() {
    dialogWanted = false;
    if (dialogOpen && nav.canPop()) nav.pop();
    dialogOpen = false;
  }

  if (withAd) {
    // The ad comes up first; the dialog opens behind it, or after a moment
    // when the ad is slow, so the tap isn't left without an answer.
    unawaited(
      Future.any<void>([
        ad.shown,
        ad.closed,
        Future<void>.delayed(const Duration(milliseconds: 1500)),
      ]).then((_) => openDialog()),
    );
  } else {
    openDialog();
  }

  // An ad that wasn't watched pays for nothing: stop the work.
  var working = true;
  AdUnlockResult? unpaid;
  unawaited(
    ad.unlocked.then((result) {
      if (result == AdUnlockResult.unlocked) return;
      unpaid = result;
      if (working) service.cancel();
    }),
  );
  void showUnpaid(AdUnlockResult result) {
    final offline = result == AdUnlockResult.offline;
    analytics.log('narration_failed', {
      ...props,
      'reason': offline ? 'offline' : 'ad_skipped',
    });
    if (!context.mounted) return;
    showLoggedSnackBar(
      context,
      offline ? l10n.narrationOffline : l10n.narrationAdNotFinished,
    );
  }

  final started = DateTime.now();
  try {
    final tmp = await getTemporaryDirectory();
    final audios = await service.generate(
      engine: request.engine,
      voice: request.voice,
      lines: lines,
      payment: request.payment?.name ?? 'free',
      outDir: Directory(p.join(tmp.path, 'narration_${const Uuid().v4()}')),
      onProgress: (v) => progress.value = v,
    );
    final ms = DateTime.now().difference(started).inMilliseconds;
    // Made before the ad ended: hand it over once the editor is in view.
    await Future.any([ad.closed, cancelSignal.future]);
    if (cancelSignal.isCompleted) throw const NarrationCancelled();
    closeDialog();
    if (unpaid case final result?) {
      showUnpaid(result);
      return null;
    }
    analytics.log('narration_done', {...props, 'ms': ms});
    return audios;
  } on NarrationCancelled {
    closeDialog();
    if (unpaid case final result? when !cancelSignal.isCompleted) {
      await ad.closed;
      showUnpaid(result);
      return null;
    }
    analytics.log('narration_cancelled', props);
    return null;
  } on NarrationException catch (e, st) {
    // Let the ad finish so the message is seen.
    await Future.any([ad.closed, cancelSignal.future]);
    closeDialog();
    analytics.log('narration_failed', {...props, 'reason': e.code});
    if (!context.mounted) return null;
    showLoggedSnackBar(
      context,
      switch (e.code) {
        'network' => l10n.narrationNetwork,
        'no_voice' => l10n.narrationNoVoice,
        'insufficient_credits' ||
        'needs_credits' => l10n.autoCaptionsCreditsShort,
        'text_too_long' || 'too_many' => l10n.narrationCloudLimit(
          NarrationService.maxLines,
          NarrationService.maxTextChars,
          NarrationService.maxTotalChars,
        ),
        _ => l10n.narrationFailed,
      },
      error: e,
      stackTrace: st,
    );
    return null;
  } finally {
    working = false;
    closeDialog();
    progress.dispose();
  }
}

/// Engine (device · free / AI voice), gender and tone, a preview, and the
/// start buttons (free, or ad / credits for the AI voice). The last choice
/// is remembered. Null when dismissed.
Future<NarrationRequest?> showNarrationSheet(
  BuildContext context, {
  required List<NarrationLine> lines,
}) async {
  final credits = CreditService.instance;
  unawaited(credits.refresh());
  final prefs = await SharedPreferences.getInstance();
  if (PlatformHelper.supportsAds) preloadAutoCaptionAd();
  if (!context.mounted) return null;
  final result = await showModalBottomSheet<NarrationRequest>(
    context: context,
    showDragHandle: true,
    isScrollControlled: true,
    useSafeArea: true,
    builder: (_) => _NarrationSheet(
      lines: lines,
      engine:
          NarrationEngine.values.asNameMap()[prefs.getString(_prefEngine)] ??
          NarrationEngine.device,
      gender:
          NarrationGender.values.asNameMap()[prefs.getString(_prefGender)] ??
          NarrationGender.female,
      tone:
          NarrationTone.values.asNameMap()[prefs.getString(_prefTone)] ??
          NarrationTone.calm,
    ),
  );
  if (result != null) {
    await prefs.setString(_prefEngine, result.engine.name);
    await prefs.setString(_prefGender, result.voice.gender.name);
    await prefs.setString(_prefTone, result.voice.tone.name);
  }
  return result;
}

class _NarrationSheet extends StatefulWidget {
  const _NarrationSheet({
    required this.lines,
    required this.engine,
    required this.gender,
    required this.tone,
  });

  final List<NarrationLine> lines;
  final NarrationEngine engine;
  final NarrationGender gender;
  final NarrationTone tone;

  @override
  State<_NarrationSheet> createState() => _NarrationSheetState();
}

class _NarrationSheetState extends State<_NarrationSheet> {
  late NarrationEngine _engine = widget.engine;
  late NarrationGender _gender = widget.gender;
  late NarrationTone _tone = widget.tone;

  /// Made on the first preview.
  AudioPlayer? _player;
  StreamSubscription<void>? _playerDone;
  bool _previewing = false;
  bool _previewLoading = false;

  NarrationVoice get _voice => NarrationVoice(_gender, _tone);

  AudioPlayer get _previewPlayer {
    final existing = _player;
    if (existing != null) return existing;
    final player = AudioPlayer();
    _playerDone = player.onPlayerComplete.listen((_) {
      if (mounted) setState(() => _previewing = false);
    });
    return _player = player;
  }

  @override
  void dispose() {
    unawaited(_playerDone?.cancel());
    unawaited(_player?.dispose());
    super.dispose();
  }

  Future<void> _stopPreview() async {
    await _player?.stop();
    if (mounted) setState(() => _previewing = false);
  }

  /// Device: the first text in the picked voice (free). AI voice: a short
  /// sample of the voice from our server (no charge).
  Future<void> _preview() async {
    if (_previewing) return _stopPreview();
    setState(() => _previewLoading = true);
    try {
      if (_engine == NarrationEngine.device) {
        final tmp = await getTemporaryDirectory();
        final path = await NarrationService.instance.previewOnDevice(
          voice: _voice,
          text: widget.lines.first.text,
          outDir: Directory(p.join(tmp.path, 'narration_preview')),
        );
        await _previewPlayer.play(DeviceFileSource(path));
      } else {
        final lang = NarrationService.guessLanguage(
          widget.lines.map((l) => l.text),
        );
        final sample = _sampleLanguages.contains(lang) ? lang : 'en';
        await _previewPlayer.play(
          UrlSource(
            '${CreditService.baseUrl}/narration/samples/'
            '${_voice.cloudId}_$sample.m4a',
          ),
        );
      }
      if (mounted) setState(() => _previewing = true);
    } catch (e, st) {
      if (mounted) {
        showLoggedSnackBar(
          context,
          e is NarrationException && e.code == 'no_voice'
              ? context.l10n.narrationNoVoice
              : context.l10n.narrationPreviewFailed,
          error: e,
          stackTrace: st,
        );
      }
    } finally {
      if (mounted) setState(() => _previewLoading = false);
    }
  }

  void _pick(VoidCallback change) {
    unawaited(_stopPreview());
    setState(change);
  }

  void _start(AutoCaptionPayment? payment) {
    unawaited(_player?.stop());
    Navigator.of(
      context,
    ).pop(NarrationRequest(engine: _engine, voice: _voice, payment: payment));
  }

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    final muted = Theme.of(
      context,
    ).textTheme.bodySmall?.copyWith(color: AppTheme.muted);
    final cloud = _engine == NarrationEngine.cloud;
    final cloudLimit = NarrationService.cloudLimitError(widget.lines);
    final speech = NarrationService.estimateSpeech(widget.lines);
    return SheetBody(
      title: l10n.narrationSheetTitle,
      child: Column(
        key: const Key('narration-sheet'),
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(l10n.narrationSheetIntro(widget.lines.length)),
          const SizedBox(height: 4),
          Text(
            l10n.narrationEstimate(narrationLengthLabel(l10n, speech)),
            key: const Key('narration-estimate'),
            style: muted,
          ),
          const SizedBox(height: 16),
          SizedBox(
            width: double.infinity,
            child: SegmentedButton<NarrationEngine>(
              key: const Key('narration-engine'),
              showSelectedIcon: false,
              segments: [
                ButtonSegment(
                  value: NarrationEngine.device,
                  icon: const Icon(Icons.phone_iphone, size: 18),
                  label: Text(l10n.narrationEngineDevice),
                ),
                ButtonSegment(
                  value: NarrationEngine.cloud,
                  icon: const Icon(Icons.auto_awesome, size: 18),
                  label: Text(l10n.narrationEngineCloud),
                ),
              ],
              selected: {_engine},
              onSelectionChanged: (v) => _pick(() => _engine = v.first),
            ),
          ),
          const SizedBox(height: 6),
          Text(
            cloud
                ? l10n.narrationEngineCloudNote
                : l10n.narrationEngineDeviceNote,
            style: muted,
          ),
          const SizedBox(height: 16),
          Text(l10n.narrationGender, style: AppType.headline),
          const SizedBox(height: 6),
          Wrap(
            spacing: 8,
            runSpacing: 8,
            children: [
              for (final g in NarrationGender.values)
                AppPill(
                  key: Key('narration-gender-${g.name}'),
                  label: switch (g) {
                    NarrationGender.female => l10n.narrationGenderFemale,
                    NarrationGender.male => l10n.narrationGenderMale,
                  },
                  selected: _gender == g,
                  onTap: () => _pick(() => _gender = g),
                ),
            ],
          ),
          const SizedBox(height: 16),
          Text(l10n.narrationTone, style: AppType.headline),
          const SizedBox(height: 6),
          Wrap(
            spacing: 8,
            runSpacing: 8,
            children: [
              for (final t in NarrationTone.values)
                AppPill(
                  key: Key('narration-tone-${t.name}'),
                  label: switch (t) {
                    NarrationTone.calm => l10n.narrationToneCalm,
                    NarrationTone.bright => l10n.narrationToneBright,
                    NarrationTone.warm => l10n.narrationToneWarm,
                    NarrationTone.firm => l10n.narrationToneFirm,
                  },
                  selected: _tone == t,
                  onTap: () => _pick(() => _tone = t),
                ),
            ],
          ),
          const SizedBox(height: 12),
          Align(
            alignment: Alignment.centerLeft,
            child: TextButton.icon(
              key: const Key('narration-preview'),
              onPressed: _previewLoading ? null : _preview,
              icon: _previewLoading
                  ? const SizedBox.square(
                      dimension: 16,
                      child: CircularProgressIndicator(strokeWidth: 2),
                    )
                  : Icon(
                      _previewing
                          ? Icons.stop_circle_outlined
                          : Icons.play_circle_outline,
                    ),
              label: Text(
                _previewing ? l10n.narrationPreviewStop : l10n.narrationPreview,
              ),
            ),
          ),
          const SizedBox(height: 12),
          if (!cloud)
            SizedBox(
              width: double.infinity,
              child: FilledButton.icon(
                key: const Key('narration-start-device'),
                icon: const Icon(Icons.record_voice_over_outlined),
                onPressed: () => _start(null),
                label: Text(l10n.narrationMake),
              ),
            )
          else if (cloudLimit != null)
            Text(
              l10n.narrationCloudLimit(
                NarrationService.maxLines,
                NarrationService.maxTextChars,
                NarrationService.maxTotalChars,
              ),
              key: const Key('narration-cloud-limit'),
              style: muted,
            )
          else
            ListenableBuilder(
              listenable: CreditService.instance,
              builder: (sheetContext, _) {
                final credits = CreditService.instance;
                final cost = credits.featureCost(aiNarrationFeatureId);
                final adLength = credits.adLength(aiNarrationFeatureId);
                final units = credits.unitsFor(aiNarrationFeatureId, speech);
                return Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    if (cost > 0 && adLength != null) ...[
                      Text(
                        PlatformHelper.supportsAds && units > 1
                            ? l10n.narrationAdLimit(
                                aiLengthLabel(l10n, adLength),
                              )
                            : l10n.narrationCreditsPerBlock(
                                aiLengthLabel(l10n, adLength),
                                cost,
                              ),
                        key: const Key('narration-cost-note'),
                        style: muted,
                      ),
                      const SizedBox(height: 8),
                    ],
                    ...aiPayButtons(
                      context,
                      sheetContext,
                      keyPrefix: 'narration',
                      labels: AiPayLabels(
                        watchAd: l10n.narrationWatchAd,
                        subscribeToUse: l10n.narrationSubscribeToUse,
                        subscribersOnly: l10n.narrationSubscribersOnly,
                      ),
                      featureId: aiNarrationFeatureId,
                      units: units,
                      adAllowed: units <= 1,
                      onStart: _start,
                      freeRun: null,
                      onCreditsChanged: () => setState(() {}),
                    ),
                  ],
                );
              },
            ),
        ],
      ),
    );
  }
}

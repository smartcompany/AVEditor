import 'dart:async';

import 'package:aveditor/l10n/app_localizations.dart';
import 'package:aveditor/l10n/l10n_extensions.dart';
import 'package:aveditor/models/text_overlay.dart';
import 'package:aveditor/models/text_template_pack.dart';
import 'package:aveditor/screens/paywall_screen.dart';
import 'package:aveditor/services/ai_run_payment.dart';
import 'package:aveditor/services/ai_retry_pass.dart';
import 'package:aveditor/services/analytics_service.dart';
import 'package:aveditor/services/auto_caption_ad.dart';
import 'package:aveditor/services/auto_caption_service.dart';
import 'package:aveditor/services/credit_service.dart';
import 'package:aveditor/services/first_free_run.dart';
import 'package:aveditor/utils/platform_helper.dart';
import 'package:aveditor/services/pro_service.dart';
import 'package:aveditor/services/text_template_pack_service.dart';
import 'package:aveditor/theme/app_theme.dart';
import 'package:aveditor/widgets/caption_kind_dialog.dart';
import 'package:aveditor/utils/caption_range.dart';
import 'package:aveditor/utils/duration_format.dart';
import 'package:aveditor/widgets/ai_request_field.dart';
import 'package:aveditor/widgets/app_ui.dart';
import 'package:aveditor/widgets/caption_setup_screen.dart';
import 'package:aveditor/widgets/loading_bar.dart';
import 'package:flutter/material.dart';
import 'package:shared_preferences/shared_preferences.dart';

export 'package:aveditor/services/ai_run_payment.dart' show AutoCaptionPayment;

/// What the user picked for auto captions.
class AutoCaptionOptions {
  const AutoCaptionOptions({
    required this.range,
    required this.language,
    required this.payLength,
    this.mode = CaptionMode.speech,
    this.tone = SceneTone.info,
    this.focus,
    this.pack,
    this.sample,
    this.payment = AutoCaptionPayment.ad,
  });

  /// Part of the timeline to caption.
  final CaptionRange range;

  final CaptionMode mode;

  /// Scene captions: voice.
  final SceneTone tone;

  /// Scene captions: what the creator asked the AI to focus on; null when
  /// left empty.
  final String? focus;

  /// What the run was priced by; the server charges by the same.
  final Duration payLength;

  /// Watch an ad while captions are made, or spend credits instead.
  final AutoCaptionPayment payment;

  /// Speech: the spoken language (ISO 639-1) or `auto`. Scene captions: the
  /// language to write in.
  final String language;

  /// Text template applied to every caption; null = basic white text.
  final TextTemplatePackItem? pack;

  /// The sample caption as the user placed it on the video; null when they
  /// left the default place and size.
  final TextOverlay? sample;
}

/// Spoken languages offered (ISO 639-1), shown in their own names.
const autoCaptionLanguages = <(String, String)>[
  ('ko', '한국어'),
  ('en', 'English'),
  ('ja', '日本語'),
  ('zh', '中文'),
  ('es', 'Español'),
  ('fr', 'Français'),
  ('de', 'Deutsch'),
  ('pt', 'Português'),
  ('it', 'Italiano'),
  ('ru', 'Русский'),
  ('id', 'Bahasa Indonesia'),
  ('vi', 'Tiếng Việt'),
  ('th', 'ไทย'),
  ('hi', 'हिन्दी'),
  ('ar', 'العربية'),
  ('tr', 'Türkçe'),
];

const _prefLegacyLanguage = 'auto_captions_language';
const _prefPack = 'auto_captions_pack';
const _prefTone = 'scene_captions_tone';

/// Scene captions on the sheet (video clips only, not voice recordings).
class SceneCaptionChoice {
  const SceneCaptionChoice({required this.canUseSpeech});

  /// False when the video has no sound: scene captions are then fixed.
  final bool canUseSpeech;
}

/// The timeline the caption range is picked from.
class CaptionRangeChoice {
  const CaptionRangeChoice({
    required this.total,
    required this.here,
    required this.maxMinutes,
    required this.payLength,
    required this.fits,
    required this.pick,
  });

  final Duration total;

  /// Where the editor stands.
  final Duration Function() here;

  /// Longest range of each kind.
  final int Function(CaptionMode mode) maxMinutes;

  /// What a run over a range is priced by.
  final Duration Function(CaptionMode mode, CaptionRange range) payLength;
  final bool Function(CaptionMode mode, CaptionRange range) fits;

  /// Lets the user change the range and the caption's look and place over the
  /// video; null when dismissed.
  final Future<CaptionSetup?> Function(
    CaptionMode mode,
    CaptionRange current,
    TextOverlay? sample,
    TextTemplatePackItem? pack,
  )
  pick;

  /// [picked], or what is offered before anything is; never longer than one
  /// run of [mode] covers.
  CaptionRange forMode(CaptionMode mode, CaptionRange? picked) {
    bool fitsMode(CaptionRange range) => fits(mode, range);
    return picked == null
        ? defaultCaptionRange(total: total, here: here(), fits: fitsMode)
        : fitCaptionRange(picked, fitsMode);
  }
}

/// Closes the page to set up range and look; it opens again with the rest
/// kept.
const _setUp = Object();

/// Options page: spoken language (auto by default) or tone, and caption style.
/// Paying: credits when the balance covers [creditCost] (any plan; credits
/// also come from events), else an ad. Short on credits, a free user is
/// offered a plan (monthly credits) and a subscriber sees when credits
/// refill. Language always
/// starts at auto-detect (each video differs); the style is remembered.
/// With [scene] a dialog first asks for captions the AI writes or captions of
/// what is said, unless [startMode] says it (a tap that already chose) or the
/// video has no sound. Back on the page leads to that dialog if it was asked.
/// [sample] is the caption as placed earlier in this editor, if it was.
/// [range] is all of the timeline unless one run can't cover it.
/// Returns null when dismissed.
Future<AutoCaptionOptions?> showAutoCaptionOptions(
  BuildContext context, {
  required CaptionRangeChoice range,
  SceneCaptionChoice? scene,
  CaptionMode? startMode,
  TextOverlay? sample,
}) async {
  final credits = CreditService.instance;
  // Fresh balance (cost may have changed on the dashboard too), fetched
  // while the page is already up; the pay buttons appear when it lands.
  // Waiting for it first held the page back by a network round trip.
  unawaited(credits.refresh());
  final prefs = await SharedPreferences.getInstance();
  final packs = TextTemplatePackService.instance;
  var language = 'auto';
  // Earlier builds remembered the language; drop that so auto is the start.
  await prefs.remove(_prefLegacyLanguage);
  if (!context.mounted) return null;
  final freeRun = await whileLoading(
    context,
    packs.ensureInitialized().then(
      (_) => FreeAiRun.next(FirstFreeRun.captions, AiRetryPass.captions),
    ),
  );
  // Load the ad now so "광고 시청" shows it the moment it is tapped.
  if (freeRun == null && PlatformHelper.supportsAds) preloadAutoCaptionAd();
  var pack = packs.itemById(
    sample == null ? prefs.getString(_prefPack) : sample.packItemId,
  );
  if (pack != null && !packs.isInstalled(pack)) pack = null;
  var placed = sample;
  final canChoose = scene != null && scene.canUseSpeech;
  // Null until the user picked one.
  var picked = canChoose
      ? startMode
      : scene != null
      ? CaptionMode.scene
      : CaptionMode.speech;
  var tone =
      SceneTone.values.asNameMap()[prefs.getString(_prefTone)] ??
      SceneTone.info;
  if (!context.mounted) return null;
  // Each video wants its own request, so it always starts empty.
  var focus = '';
  CaptionRange? pickedRange;

  Future<Object?> open(CaptionMode mode) => Navigator.of(context).push<Object>(
    MaterialPageRoute(
      builder: (pageContext) {
        final l10n = pageContext.l10n;
        const muted = AppType.caption;
        const gap = SizedBox(height: AppSpace.xl);
        const labelGap = SizedBox(height: AppSpace.s);
        final sceneMode = mode == CaptionMode.scene;
        return StatefulBuilder(
          builder: (context, setPageState) {
            final part = range.forMode(mode, pickedRange);
            final whole = CaptionRange(Duration.zero, range.total);
            final span =
                '${formatDuration(part.start)} – ${formatDuration(part.end)}';
            final sceneLanguage = Localizations.localeOf(context).languageCode;
            return Scaffold(
              key: const Key('auto-captions-sheet'),
              appBar: AppBar(
                title: Text(
                  scene == null
                      ? l10n.autoCaptionsTitle
                      : sceneMode
                      ? l10n.captionKindScene
                      : l10n.captionKindSpeech,
                ),
              ),
              // Hidden while typing so it doesn't ride up on the keyboard.
              bottomNavigationBar: MediaQuery.viewInsetsOf(context).bottom > 0
                  ? null
                  : SafeArea(
                      minimum: const EdgeInsets.only(bottom: AppSpace.l),
                      child: AppPageWidth(
                        child: Padding(
                          padding: const EdgeInsets.fromLTRB(
                            AppSpace.page,
                            AppSpace.m,
                            AppSpace.page,
                            0,
                          ),
                          child: ListenableBuilder(
                            listenable: credits,
                            builder: (context, _) {
                              final featureId = sceneMode
                                  ? sceneCaptionsFeatureId
                                  : autoCaptionsFeatureId;
                              final payLength = range.payLength(mode, part);
                              final units = credits.unitsFor(
                                featureId,
                                payLength,
                              );
                              final adLength = credits.adLength(featureId);
                              return Column(
                                mainAxisSize: MainAxisSize.min,
                                crossAxisAlignment: CrossAxisAlignment.stretch,
                                children: [
                                  if (freeRun == null &&
                                      PlatformHelper.supportsAds &&
                                      credits.featureCost(featureId) > 0 &&
                                      adLength != null &&
                                      units > 1) ...[
                                    Text(
                                      l10n.captionsAdLimit(
                                        aiLengthLabel(l10n, adLength),
                                      ),
                                      key: const Key('auto-captions-ad-limit'),
                                      style: muted,
                                    ),
                                    const SizedBox(height: 8),
                                  ],
                                  ...aiPayButtons(
                                    context,
                                    pageContext,
                                    keyPrefix: 'auto-captions',
                                    labels: AiPayLabels(
                                      watchAd: l10n.autoCaptionsWatchAd,
                                      subscribeToUse:
                                          l10n.autoCaptionsSubscribeToUse,
                                      subscribersOnly:
                                          l10n.autoCaptionsSubscribersOnly,
                                      affordable: (
                                        credits: (cost) =>
                                            l10n.autoCaptionsCreateWithCredits(
                                              cost,
                                              _numberEnding(cost),
                                            ),
                                        ad: l10n.autoCaptionsCreateWithAd,
                                      ),
                                    ),
                                    featureId: featureId,
                                    units: units,
                                    adAllowed: units <= 1,
                                    onStart: (payment) =>
                                        Navigator.of(pageContext).pop(
                                          AutoCaptionOptions(
                                            range: part,
                                            mode: mode,
                                            language: sceneMode
                                                ? sceneLanguage
                                                : language,
                                            tone: tone,
                                            focus:
                                                sceneMode &&
                                                    focus.trim().isNotEmpty
                                                ? focus.trim()
                                                : null,
                                            pack: pack,
                                            sample: placed,
                                            payment: payment,
                                            payLength: payLength,
                                          ),
                                        ),
                                    freeRun: freeRun,
                                    onCreditsChanged: () => setPageState(() {}),
                                  ),
                                ],
                              );
                            },
                          ),
                        ),
                      ),
                    ),
              body: ListView(
                padding: const EdgeInsets.fromLTRB(
                  AppSpace.page,
                  AppSpace.s,
                  AppSpace.page,
                  AppSpace.xl,
                ),
                keyboardDismissBehavior:
                    ScrollViewKeyboardDismissBehavior.onDrag,
                children: [
                  AppPageWidth(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.stretch,
                      children: [
                        if (scene != null && !canChoose) ...[
                          Text(l10n.sceneCaptionsNoAudio, style: muted),
                          gap,
                        ],
                        if (sceneMode) ...[
                          AppSectionLabel(l10n.sceneCaptionsTone),
                          labelGap,
                          Wrap(
                            spacing: 8,
                            runSpacing: 8,
                            children: [
                              for (final t in SceneTone.values)
                                AppPill(
                                  key: Key('scene-tone-${t.name}'),
                                  label: switch (t) {
                                    SceneTone.info =>
                                      l10n.sceneCaptionsToneInfo,
                                    SceneTone.mood =>
                                      l10n.sceneCaptionsToneMood,
                                    SceneTone.fun => l10n.sceneCaptionsToneFun,
                                  },
                                  selected: tone == t,
                                  onTap: () => setPageState(() => tone = t),
                                ),
                            ],
                          ),
                          gap,
                          AppSectionLabel(l10n.sceneCaptionsFocus),
                          labelGap,
                          AiRequestField(
                            key: const Key('scene-focus'),
                            initial: focus,
                            onChanged: (v) => focus = v,
                          ),
                          labelGap,
                        ] else ...[
                          AppSectionLabel(l10n.autoCaptionsLanguage),
                          labelGap,
                          DropdownButtonFormField<String>(
                            key: const Key('auto-captions-language'),
                            initialValue: language,
                            isExpanded: true,
                            dropdownColor: AppTheme.surfaceElevated,
                            borderRadius: BorderRadius.circular(AppRadius.m),
                            decoration: InputDecoration(
                              isDense: true,
                              filled: true,
                              fillColor: AppTheme.surface,
                              border: OutlineInputBorder(
                                borderRadius: BorderRadius.circular(
                                  AppRadius.m,
                                ),
                                borderSide: BorderSide.none,
                              ),
                            ),
                            items: [
                              DropdownMenuItem(
                                value: 'auto',
                                child: Text(l10n.autoCaptionsLanguageAuto),
                              ),
                              for (final (code, name) in autoCaptionLanguages)
                                DropdownMenuItem(
                                  value: code,
                                  child: Text(name),
                                ),
                            ],
                            onChanged: (v) =>
                                setPageState(() => language = v ?? 'auto'),
                          ),
                          labelGap,
                          Text(l10n.autoCaptionsLanguageHint, style: muted),
                          gap,
                        ],
                        AppSectionLabel(l10n.captionSetupTitle),
                        labelGap,
                        Material(
                          color: AppTheme.surface,
                          borderRadius: BorderRadius.circular(AppRadius.l),
                          clipBehavior: Clip.antiAlias,
                          child: InkWell(
                            key: const Key('auto-captions-setup'),
                            onTap: () => Navigator.of(pageContext).pop(_setUp),
                            child: Padding(
                              padding: const EdgeInsets.all(AppSpace.l),
                              child: Row(
                                children: [
                                  Expanded(
                                    child: Column(
                                      children: [
                                        _SetupLine(
                                          icon: Icons.content_cut_rounded,
                                          text: part == whole
                                              ? '${l10n.captionRangeAll} ($span)'
                                              : span,
                                        ),
                                        const SizedBox(height: AppSpace.m),
                                        _SetupLine(
                                          icon: Icons.text_fields_rounded,
                                          text:
                                              pack?.title ??
                                              l10n.autoCaptionsStyleDefault,
                                        ),
                                      ],
                                    ),
                                  ),
                                  AppRow.chevron,
                                ],
                              ),
                            ),
                          ),
                        ),
                        if (!range.fits(mode, whole)) ...[
                          labelGap,
                          Text(
                            l10n.captionRangeMaxNote(range.maxMinutes(mode)),
                            key: const Key('auto-captions-range-max'),
                            style: muted,
                          ),
                        ],
                        gap,
                        // What is sent, before anything is.
                        Text(
                          sceneMode
                              ? l10n.sceneCaptionsPrivacy
                              : l10n.autoCaptionsIntro,
                          style: muted,
                        ),
                      ],
                    ),
                  ),
                ],
              ),
            );
          },
        );
      },
    ),
  );
  Object? closed;
  while (closed is! AutoCaptionOptions) {
    final mode = picked ?? await showCaptionKindDialog(context);
    if (mode == null || !context.mounted) return null;
    if (picked == null) {
      picked = mode;
      AnalyticsService.instance.log('caption_kind_picked', {'mode': mode.name});
    }
    closed = await open(mode);
    if (!context.mounted) return null;
    if (identical(closed, _setUp)) {
      final shown = range.forMode(mode, pickedRange);
      final setup = await range.pick(mode, shown, placed, pack);
      if (setup != null) {
        pickedRange = setup.range;
        placed = setup.sample;
        pack = packs.itemById(setup.sample.packItemId);
      }
      if (!context.mounted) return null;
    } else if (closed == null) {
      // Back: to the choice, or out when it wasn't asked.
      if (!canChoose || startMode != null) return null;
      picked = null;
    }
  }
  final result = closed;
  if (result.mode == CaptionMode.scene) {
    await prefs.setString(_prefTone, result.tone.name);
  }
  final style = result.pack;
  if (style == null) {
    await prefs.remove(_prefPack);
  } else {
    await prefs.setString(_prefPack, style.id);
  }
  return result;
}

/// [d] as a short length ("1분 30초"), rounded up to whole seconds.
String aiLengthLabel(AppLocalizations l10n, Duration d) {
  final total = (d.inMilliseconds / 1000).ceil();
  final minutes = total ~/ 60;
  final seconds = total % 60;
  if (minutes == 0) return l10n.narrationLengthSec(seconds);
  if (seconds == 0) return l10n.narrationLengthMin(minutes);
  return l10n.narrationLengthMinSec(minutes, seconds);
}

/// Credit ids (the dashboard "크레딧 · AI" tab sets their costs).
const autoCaptionsFeatureId = 'auto_captions';
const sceneCaptionsFeatureId = 'scene_captions';
const autoCutAiFeatureId = 'auto_cut_ai';

/// How [number] ends when read in Korean, for the particle after it:
/// "closed" takes 으로 (3, 6, 10), "open" takes 로 (2, 4, 5).
String _numberEnding(int number) =>
    const {0, 3, 6}.contains(number % 10) ? 'closed' : 'open';

/// What [aiPayButtons] say for one AI feature.
class AiPayLabels {
  const AiPayLabels({
    required this.watchAd,
    required this.subscribeToUse,
    required this.subscribersOnly,
    this.free,
    this.affordable,
    this.pair,
  });

  /// The credits and ad buttons when the credits are enough; null = the same
  /// words as when they are short.
  final ({String Function(int cost) credits, String ad})? affordable;

  /// When credits and an ad can both pay: the two side by side, each with a
  /// second line instead of a note below; null = one above the other.
  final ({
    String Function(int cost) credits,
    String Function(int balance) left,
    String ad,
    String? adLimit,
  })?
  pair;

  /// The free run's buttons and the notes under them, for a feature without
  /// ads; null = those that speak of no ad.
  final ({String first, String firstNote, String retry, String retryNote})?
  free;

  /// The ad button.
  final String watchAd;

  /// Mac, not subscribed: the button that opens the plans.
  final String subscribeToUse;

  /// Mac, not subscribed: the note under it.
  final String subscribersOnly;
}

/// Start buttons of a paid AI feature (auto captions, AI narration): a
/// [freeRun] alone when there is one. Otherwise the ad and "크레딧 N으로
/// 시작" (whenever the server prices the feature): credits on top when
/// affordable, the ad on top when short. Tapped while short, the credits
/// button explains (plan offer / refill date). Button keys start with
/// [keyPrefix]. [units] times the feature's cost is charged (AI narration:
/// per length an ad covers); without [adAllowed] only credits can pay.
/// [plansLead]: who has no plan and too few credits is offered the plans on
/// top, the ad below. [adNote] is about the ad, under the buttons.
List<Widget> aiPayButtons(
  BuildContext context,
  BuildContext sheetContext, {
  required String keyPrefix,
  required AiPayLabels labels,
  required String featureId,
  required int units,
  required bool adAllowed,
  required void Function(AutoCaptionPayment payment) onStart,
  required FreeAiRun? freeRun,
  required VoidCallback onCreditsChanged,
  bool plansLead = false,
  String? adNote,
}) {
  final l10n = context.l10n;
  final credits = CreditService.instance;
  final cost = credits.featureCost(featureId) * units;
  final balance = credits.balance;
  final sellsForCredits = cost > 0;
  final canPay = sellsForCredits && balance >= cost;
  final subscribed = ProService.instance.isPro;
  final muted = Theme.of(
    context,
  ).textTheme.bodySmall?.copyWith(color: AppTheme.muted);

  if (freeRun != null) {
    final (key, icon, payment, label, note) = switch (freeRun) {
      FreeAiRun.retry => (
        '$keyPrefix-start-pass',
        Icons.replay,
        AutoCaptionPayment.pass,
        labels.free?.retry ?? l10n.autoCaptionsRetryFree,
        labels.free?.retryNote ?? l10n.autoCaptionsRetryFreeNote,
      ),
      FreeAiRun.first => (
        '$keyPrefix-start-free',
        Icons.auto_awesome_rounded,
        AutoCaptionPayment.free,
        labels.free?.first ?? l10n.autoCaptionsFirstFree,
        labels.free?.firstNote ?? l10n.autoCaptionsFirstFreeNote,
      ),
    };
    return [
      SizedBox(
        width: double.infinity,
        child: FilledButton.icon(
          key: Key(key),
          icon: Icon(icon),
          onPressed: () => onStart(payment),
          label: Text(label),
        ),
      ),
      const SizedBox(height: 8),
      Text(note, style: muted),
    ];
  }

  // Which button leads depends on the balance: shown before it is known they
  // would trade places under the finger. Takes the room of two buttons.
  if (credits.isRefreshing) {
    return [
      SizedBox(
        key: Key('$keyPrefix-pay-loading'),
        height: 104,
        child: const Center(
          child: SizedBox.square(
            dimension: 24,
            child: CircularProgressIndicator(strokeWidth: 2),
          ),
        ),
      ),
    ];
  }

  // Short on credits: say why only after "크레딧 N개로 만들기" is tapped.
  // A free user is offered a plan (monthly credits), a subscriber is told
  // when credits refill. The ad button stays on the sheet behind it.
  Future<void> explainShort() async {
    final choice = await showDialog<String>(
      context: sheetContext,
      builder: (dialogContext) => AlertDialog(
        key: Key('$keyPrefix-credits-short'),
        title: Text(l10n.autoCaptionsCreditsShortTitle),
        content: Text(
          subscribed
              ? l10n.autoCaptionsCreditsShortSubscribed(cost, balance)
              : l10n.autoCaptionsCreditsShortFree(cost, balance),
        ),
        actions: [
          TextButton(
            key: Key('$keyPrefix-short-close'),
            onPressed: () => Navigator.of(dialogContext).pop(),
            child: Text(
              subscribed
                  ? MaterialLocalizations.of(dialogContext).okButtonLabel
                  : MaterialLocalizations.of(dialogContext).closeButtonLabel,
            ),
          ),
          if (!subscribed)
            FilledButton(
              key: Key('$keyPrefix-get-credits'),
              onPressed: () => Navigator.of(dialogContext).pop('plan'),
              child: Text(
                l10n.autoCaptionsSubscribeForCredits(
                  credits.plusMonthlyCredits,
                ),
              ),
            ),
        ],
      ),
    );
    if (!sheetContext.mounted) return;
    if (choice == 'plan') {
      await PaywallScreen.open(context, source: featureId);
      await credits.refresh();
      onCreditsChanged();
    }
  }

  void payWithCredits() {
    credits.onPaying(cost);
    onStart(AutoCaptionPayment.credits);
  }

  final offersPlans = plansLead && !subscribed && !canPay;

  final affordable = canPay ? labels.affordable : null;
  final creditsLabel =
      affordable?.credits(cost) ?? l10n.autoCaptionsUseCredits(cost, balance);

  // Affordable: credits lead (most will use them), the ad stays below as
  // faint text for those saving credits. Otherwise the ad leads and the credits button
  // explains how to get some.
  final adButton = SizedBox(
    width: double.infinity,
    child: canPay
        ? TextButton.icon(
            key: Key('$keyPrefix-start'),
            style: TextButton.styleFrom(foregroundColor: AppTheme.muted),
            icon: const Icon(Icons.play_circle_outline),
            onPressed: () => onStart(AutoCaptionPayment.ad),
            label: Text(affordable?.ad ?? labels.watchAd),
          )
        : (offersPlans ? OutlinedButton.icon : FilledButton.icon)(
            key: Key('$keyPrefix-start'),
            icon: const Icon(Icons.play_circle_outline),
            onPressed: () => onStart(AutoCaptionPayment.ad),
            label: Text(labels.watchAd),
          ),
  );
  final creditsButton = SizedBox(
    width: double.infinity,
    child: (canPay ? FilledButton.icon : OutlinedButton.icon)(
      key: Key('$keyPrefix-start-credits'),
      icon: const Icon(Icons.toll_outlined),
      onPressed: canPay ? payWithCredits : explainShort,
      label: Text(creditsLabel),
    ),
  );
  final plansButton = SizedBox(
    width: double.infinity,
    child: FilledButton.icon(
      key: Key('$keyPrefix-subscribe'),
      icon: const Icon(Icons.workspace_premium_outlined),
      onPressed: () async {
        await PaywallScreen.open(context, source: featureId);
        await credits.refresh();
        onCreditsChanged();
      },
      label: Text(labels.subscribeToUse),
    ),
  );
  // Mac has no ads: AI is for subscribers, who start with their monthly
  // credits (short → refill date).
  if (!PlatformHelper.supportsAds) {
    if (!subscribed) {
      return [
        plansButton,
        const SizedBox(height: 8),
        Text(labels.subscribersOnly, style: muted),
      ];
    }
    return [
      SizedBox(
        width: double.infinity,
        child: FilledButton.icon(
          key: Key('$keyPrefix-start-credits'),
          icon: const Icon(Icons.toll_outlined),
          onPressed: canPay ? payWithCredits : explainShort,
          label: Text(creditsLabel),
        ),
      ),
    ];
  }
  if (!sellsForCredits) return [adButton];
  if (labels.pair case final pair? when canPay && adAllowed) {
    return [
      IntrinsicHeight(
        child: Row(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Expanded(
              flex: 2,
              child: FilledButton(
                key: Key('$keyPrefix-start'),
                style: FilledButton.styleFrom(
                  backgroundColor: AppTheme.surfaceElevated,
                  foregroundColor: AppTheme.ink,
                  padding: _PairLabel.padding,
                ),
                onPressed: () => onStart(AutoCaptionPayment.ad),
                child: _PairLabel(pair.ad, pair.adLimit, size: 14),
              ),
            ),
            const SizedBox(width: 10),
            Expanded(
              flex: 3,
              child: FilledButton(
                key: Key('$keyPrefix-start-credits'),
                style: FilledButton.styleFrom(padding: _PairLabel.padding),
                onPressed: payWithCredits,
                child: _PairLabel(
                  pair.credits(cost),
                  pair.left(balance),
                  size: 16,
                ),
              ),
            ),
          ],
        ),
      ),
    ];
  }
  final buttons = [
    if (offersPlans) plansButton else if (canPay || !adAllowed) creditsButton,
    if (adAllowed) adButton,
    if (adAllowed && !canPay && !offersPlans) creditsButton,
  ];
  return [
    for (final (i, button) in buttons.indexed) ...[
      if (i > 0) const SizedBox(height: 8),
      button,
    ],
    if (adNote != null) ...[
      const SizedBox(height: 8),
      Text(adNote, key: Key('$keyPrefix-ad-note'), style: muted),
    ],
  ];
}

/// What a button does, and a smaller line about it.
class _PairLabel extends StatelessWidget {
  const _PairLabel(this.text, this.note, {required this.size});

  static const padding = EdgeInsets.symmetric(horizontal: 10, vertical: 9);

  final String text;
  final String? note;
  final double size;

  @override
  Widget build(BuildContext context) => Column(
    mainAxisAlignment: MainAxisAlignment.center,
    mainAxisSize: MainAxisSize.min,
    children: [
      OneLineText(
        text,
        style: TextStyle(fontSize: size, fontWeight: FontWeight.w600),
      ),
      if (note case final note?)
        OneLineText(
          note,
          style: const TextStyle(fontSize: 12, fontWeight: FontWeight.w400),
        ),
    ],
  );
}

class _SetupLine extends StatelessWidget {
  const _SetupLine({required this.icon, required this.text});

  final IconData icon;
  final String text;

  @override
  Widget build(BuildContext context) => Row(
    children: [
      Icon(icon, size: 18, color: AppTheme.muted),
      const SizedBox(width: AppSpace.m),
      Expanded(child: Text(text, overflow: TextOverflow.ellipsis)),
    ],
  );
}

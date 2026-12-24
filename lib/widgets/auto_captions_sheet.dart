import 'dart:async';

import 'package:aveditor/l10n/l10n_extensions.dart';
import 'package:aveditor/models/text_template_pack.dart';
import 'package:aveditor/screens/paywall_screen.dart';
import 'package:aveditor/services/auto_caption_ad.dart';
import 'package:aveditor/services/auto_caption_pass.dart';
import 'package:aveditor/services/auto_caption_service.dart';
import 'package:aveditor/services/credit_service.dart';
import 'package:aveditor/utils/platform_helper.dart';
import 'package:aveditor/services/pro_service.dart';
import 'package:aveditor/services/text_template_pack_service.dart';
import 'package:aveditor/theme/app_theme.dart';
import 'package:aveditor/widgets/app_ui.dart';
import 'package:aveditor/widgets/caption_style_picker.dart';
import 'package:flutter/material.dart';
import 'package:shared_preferences/shared_preferences.dart';

/// How a run is paid for.
enum AutoCaptionPayment {
  ad,
  credits,

  /// Free retry after an ad run that produced no captions.
  pass,
}

/// What the user picked on the auto captions sheet.
class AutoCaptionOptions {
  const AutoCaptionOptions({
    required this.language,
    this.mode = CaptionMode.speech,
    this.tone = SceneTone.info,
    this.focus,
    this.pack,
    this.payment = AutoCaptionPayment.ad,
  });

  final CaptionMode mode;

  /// Scene captions: voice.
  final SceneTone tone;

  /// Scene captions: what the creator asked the AI to focus on; null when
  /// left empty.
  final String? focus;

  /// Watch an ad while captions are made, or spend credits instead.
  final AutoCaptionPayment payment;

  /// Speech: the spoken language (ISO 639-1) or `auto`. Scene captions: the
  /// language to write in.
  final String language;

  /// Text template applied to every caption; null = basic white text.
  final TextTemplatePackItem? pack;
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

/// Longest request typed for scene captions (the server keeps as much).
const sceneFocusMaxChars = 100;

/// Scene captions on the sheet (video clips only, not voice recordings).
class SceneCaptionChoice {
  const SceneCaptionChoice({
    required this.canUseSpeech,
    required this.startWithScene,
    required this.firstMinutesOnly,
  });

  /// False when the video has no sound: scene captions are then fixed.
  final bool canUseSpeech;

  /// Which one is picked first.
  final bool startWithScene;

  /// Set when the video is longer than scene captions cover.
  final int? firstMinutesOnly;
}

/// Confirm sheet: spoken language (auto by default) and caption style.
/// Paying: credits when the balance covers [creditCost] (any plan; credits
/// also come from events), else an ad. Short on credits, a free user is
/// offered a plan (monthly credits) and a subscriber sees when credits
/// refill. Language always
/// starts at auto-detect (each video differs); the style is remembered.
/// With [scene] the user picks between speech and AI scene captions.
/// Returns null when dismissed.
Future<AutoCaptionOptions?> showAutoCaptionsSheet(
  BuildContext context, {
  required int maxMinutes,
  SceneCaptionChoice? scene,
}) async {
  final credits = CreditService.instance;
  // Fresh balance (cost may have changed on the dashboard too), fetched
  // while the sheet is already up; the pay buttons rebuild when it lands.
  // Waiting for it first held the sheet back by a network round trip.
  unawaited(
    credits.refresh().timeout(const Duration(seconds: 4), onTimeout: () {}),
  );
  final prefs = await SharedPreferences.getInstance();
  final packs = TextTemplatePackService.instance;
  await packs.ensureInitialized();
  var language = 'auto';
  // Earlier builds remembered the language; drop that so auto is the start.
  await prefs.remove(_prefLegacyLanguage);
  final hasPass = await AutoCaptionPass.has();
  // Load the ad now so "광고 시청" shows it the moment it is tapped.
  if (!hasPass && PlatformHelper.supportsAds) preloadAutoCaptionAd();
  var pack = packs.itemById(prefs.getString(_prefPack));
  if (pack != null && !packs.isInstalled(pack)) pack = null;
  var mode = scene != null && (scene.startWithScene || !scene.canUseSpeech)
      ? CaptionMode.scene
      : CaptionMode.speech;
  var tone =
      SceneTone.values.asNameMap()[prefs.getString(_prefTone)] ??
      SceneTone.info;
  if (!context.mounted) return null;
  // Each video wants its own request, so it always starts empty.
  var focus = '';

  final result = await showModalBottomSheet<AutoCaptionOptions>(
    context: context,
    showDragHandle: true,
    isScrollControlled: true,
    builder: (sheetContext) {
      final l10n = sheetContext.l10n;
      final theme = Theme.of(sheetContext);
      final muted = theme.textTheme.bodySmall?.copyWith(color: AppTheme.muted);
      return StatefulBuilder(
        builder: (context, setSheetState) {
          final sceneMode = mode == CaptionMode.scene;
          final sceneLanguage = Localizations.localeOf(context).languageCode;
          return SafeArea(
            child: SingleChildScrollView(
              // Keeps the place field and the buttons above the keyboard.
              padding: EdgeInsets.fromLTRB(
                24,
                0,
                24,
                16 + MediaQuery.viewInsetsOf(context).bottom,
              ),
              child: Column(
                key: const Key('auto-captions-sheet'),
                mainAxisSize: MainAxisSize.min,
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(l10n.autoCaptionsTitle, style: AppType.title),
                  const SizedBox(height: 4),
                  const SizedBox(height: 12),
                  if (scene != null) ...[
                    SizedBox(
                      width: double.infinity,
                      child: SegmentedButton<CaptionMode>(
                        key: const Key('caption-mode'),
                        showSelectedIcon: false,
                        segments: [
                          ButtonSegment(
                            value: CaptionMode.speech,
                            enabled: scene.canUseSpeech,
                            icon: const Icon(Icons.mic_none, size: 18),
                            label: Text(l10n.captionModeSpeech),
                          ),
                          ButtonSegment(
                            value: CaptionMode.scene,
                            icon: const Icon(
                              Icons.landscape_outlined,
                              size: 18,
                            ),
                            label: Text(l10n.captionModeScene),
                          ),
                        ],
                        selected: {mode},
                        onSelectionChanged: (v) =>
                            setSheetState(() => mode = v.first),
                      ),
                    ),
                    if (!scene.canUseSpeech) ...[
                      const SizedBox(height: 6),
                      Text(l10n.sceneCaptionsNoAudio, style: muted),
                    ],
                    const SizedBox(height: 12),
                  ],
                  if (sceneMode && scene != null) ...[
                    Text(l10n.sceneCaptionsIntro),
                    const SizedBox(height: 8),
                    Text(l10n.sceneCaptionsPrivacy, style: muted),
                    if (scene.firstMinutesOnly != null) ...[
                      const SizedBox(height: 4),
                      Text(
                        l10n.sceneCaptionsFirstMinutes(scene.firstMinutesOnly!),
                        key: const Key('scene-captions-first-seconds'),
                        style: muted,
                      ),
                    ],
                    const SizedBox(height: 16),
                    Text(l10n.sceneCaptionsTone, style: AppType.headline),
                    const SizedBox(height: 6),
                    Wrap(
                      spacing: 8,
                      runSpacing: 8,
                      children: [
                        for (final t in SceneTone.values)
                          AppPill(
                            key: Key('scene-tone-${t.name}'),
                            label: switch (t) {
                              SceneTone.info => l10n.sceneCaptionsToneInfo,
                              SceneTone.mood => l10n.sceneCaptionsToneMood,
                              SceneTone.fun => l10n.sceneCaptionsToneFun,
                            },
                            selected: tone == t,
                            onTap: () => setSheetState(() => tone = t),
                          ),
                      ],
                    ),
                    const SizedBox(height: 16),
                    Text(l10n.sceneCaptionsFocus, style: AppType.headline),
                    const SizedBox(height: 6),
                    _SceneFocusInput(onChanged: (v) => focus = v),
                  ] else ...[
                    Text(l10n.autoCaptionsIntro),
                    const SizedBox(height: 8),
                    Text(l10n.autoCaptionsMaxNote(maxMinutes), style: muted),
                    const SizedBox(height: 20),
                    Text(l10n.autoCaptionsLanguage, style: AppType.headline),
                    const SizedBox(height: 6),
                    DropdownButtonFormField<String>(
                      key: const Key('auto-captions-language'),
                      initialValue: language,
                      isExpanded: true,
                      dropdownColor: AppTheme.surfaceElevated,
                      borderRadius: BorderRadius.circular(AppRadius.m),
                      decoration: InputDecoration(
                        isDense: true,
                        filled: true,
                        fillColor: AppTheme.surfaceElevated,
                        border: OutlineInputBorder(
                          borderRadius: BorderRadius.circular(AppRadius.m),
                          borderSide: BorderSide.none,
                        ),
                      ),
                      items: [
                        DropdownMenuItem(
                          value: 'auto',
                          child: Text(l10n.autoCaptionsLanguageAuto),
                        ),
                        for (final (code, name) in autoCaptionLanguages)
                          DropdownMenuItem(value: code, child: Text(name)),
                      ],
                      onChanged: (v) =>
                          setSheetState(() => language = v ?? 'auto'),
                    ),
                    const SizedBox(height: 4),
                    Text(l10n.autoCaptionsLanguageHint, style: muted),
                  ],
                  const SizedBox(height: 16),
                  Text(l10n.autoCaptionsStyle, style: AppType.headline),
                  const SizedBox(height: 6),
                  Row(
                    children: [
                      Expanded(
                        child: OutlinedButton.icon(
                          key: const Key('auto-captions-style'),
                          style: OutlinedButton.styleFrom(
                            alignment: Alignment.centerLeft,
                            padding: const EdgeInsets.symmetric(
                              horizontal: 12,
                              vertical: 14,
                            ),
                          ),
                          icon: const Icon(Icons.text_fields, size: 18),
                          label: Row(
                            children: [
                              Expanded(
                                child: Text(
                                  pack?.title ?? l10n.autoCaptionsStyleDefault,
                                  overflow: TextOverflow.ellipsis,
                                ),
                              ),
                              AppRow.chevron,
                            ],
                          ),
                          onPressed: () async {
                            final picked = await showCaptionStylePicker(
                              context,
                              initial: pack,
                            );
                            setSheetState(() => pack = picked);
                          },
                        ),
                      ),
                      if (pack != null)
                        IconButton(
                          key: const Key('auto-captions-style-reset'),
                          tooltip: l10n.autoCaptionsStyleDefault,
                          icon: const Icon(Icons.close),
                          onPressed: () => setSheetState(() => pack = null),
                        ),
                    ],
                  ),
                  const SizedBox(height: 20),
                  ListenableBuilder(
                    listenable: credits,
                    builder: (context, _) => Column(
                      crossAxisAlignment: CrossAxisAlignment.stretch,
                      children: aiPayButtons(
                        context,
                        sheetContext,
                        keyPrefix: 'auto-captions',
                        labels: AiPayLabels(
                          watchAd: l10n.autoCaptionsWatchAd,
                          subscribeToUse: l10n.autoCaptionsSubscribeToUse,
                          subscribersOnly: l10n.autoCaptionsSubscribersOnly,
                        ),
                        featureId: sceneMode
                            ? sceneCaptionsFeatureId
                            : autoCaptionsFeatureId,
                        units: 1,
                        adAllowed: true,
                        onStart: (payment) => Navigator.of(sheetContext).pop(
                          AutoCaptionOptions(
                            mode: mode,
                            language: sceneMode ? sceneLanguage : language,
                            tone: tone,
                            focus: sceneMode && focus.trim().isNotEmpty
                                ? focus.trim()
                                : null,
                            pack: pack,
                            payment: payment,
                          ),
                        ),
                        hasPass: hasPass,
                        onCreditsChanged: () => setSheetState(() {}),
                      ),
                    ),
                  ),
                ],
              ),
            ),
          );
        },
      );
    },
  );
  if (result != null) {
    if (result.mode == CaptionMode.scene) {
      await prefs.setString(_prefTone, result.tone.name);
    }
    if (result.pack == null) {
      await prefs.remove(_prefPack);
    } else {
      await prefs.setString(_prefPack, result.pack!.id);
    }
  }
  return result;
}

/// Credit ids (the dashboard "크레딧 · AI" tab sets their costs).
const autoCaptionsFeatureId = 'auto_captions';
const sceneCaptionsFeatureId = 'scene_captions';

/// What [aiPayButtons] say for one AI feature.
class AiPayLabels {
  const AiPayLabels({
    required this.watchAd,
    required this.subscribeToUse,
    required this.subscribersOnly,
  });

  /// The ad button.
  final String watchAd;

  /// Mac, not subscribed: the button that opens the plans.
  final String subscribeToUse;

  /// Mac, not subscribed: the note under it.
  final String subscribersOnly;
}

/// Start buttons of a paid AI feature (auto captions, AI narration): a saved
/// free run alone when there is one. Otherwise the ad and "크레딧 N으로
/// 시작" (whenever the server prices the feature): credits on top when
/// affordable, the ad on top when short. Tapped while short, the credits
/// button explains (plan offer / refill date). Button keys start with
/// [keyPrefix]. [units] times the feature's cost is charged (AI narration:
/// per 90 s of speech); without [adAllowed] only credits can pay.
List<Widget> aiPayButtons(
  BuildContext context,
  BuildContext sheetContext, {
  required String keyPrefix,
  required AiPayLabels labels,
  required String featureId,
  required int units,
  required bool adAllowed,
  required void Function(AutoCaptionPayment payment) onStart,
  required bool hasPass,
  required VoidCallback onCreditsChanged,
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

  // A saved free run (an earlier ad gave no captions): just that button.
  if (hasPass) {
    return [
      SizedBox(
        width: double.infinity,
        child: FilledButton.icon(
          key: Key('$keyPrefix-start-pass'),
          icon: const Icon(Icons.replay),
          onPressed: () => onStart(AutoCaptionPayment.pass),
          label: Text(l10n.autoCaptionsRetryFree),
        ),
      ),
      const SizedBox(height: 8),
      Text(l10n.autoCaptionsRetryFreeNote, style: muted),
    ];
  }

  // Short on credits: say why only after "크레딧 N으로 시작" is tapped.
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

  // Affordable: credits lead (most will use them), the ad stays below for
  // those saving credits. Otherwise the ad leads and the credits button
  // explains how to get some.
  final adButton = SizedBox(
    width: double.infinity,
    child: (canPay ? OutlinedButton.icon : FilledButton.icon)(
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
      onPressed: canPay
          ? () => onStart(AutoCaptionPayment.credits)
          : explainShort,
      label: Text(l10n.autoCaptionsUseCredits(cost, balance)),
    ),
  );
  // Mac has no ads: AI is for subscribers, who start with their monthly
  // credits (short → refill date).
  if (!PlatformHelper.supportsAds) {
    if (!subscribed) {
      return [
        SizedBox(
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
        ),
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
          onPressed: canPay
              ? () => onStart(AutoCaptionPayment.credits)
              : explainShort,
          label: Text(l10n.autoCaptionsUseCredits(cost, balance)),
        ),
      ),
    ];
  }
  if (!sellsForCredits) return [adButton];
  if (!adAllowed) return [creditsButton];
  return canPay
      ? [creditsButton, const SizedBox(height: 8), adButton]
      : [adButton, const SizedBox(height: 8), creditsButton];
}

/// Scene captions: the request typed for the AI; the hint shows an example.
/// Owns its controller, so it outlives the sheet's closing animation.
class _SceneFocusInput extends StatefulWidget {
  const _SceneFocusInput({required this.onChanged});

  final ValueChanged<String> onChanged;

  @override
  State<_SceneFocusInput> createState() => _SceneFocusInputState();
}

class _SceneFocusInputState extends State<_SceneFocusInput> {
  final _controller = TextEditingController();

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    return TextField(
      key: const Key('scene-focus'),
      controller: _controller,
      maxLength: sceneFocusMaxChars,
      minLines: 1,
      maxLines: 3,
      textInputAction: TextInputAction.done,
      onChanged: widget.onChanged,
      decoration: InputDecoration(
        isDense: true,
        filled: true,
        fillColor: AppTheme.surfaceElevated,
        hintText: l10n.sceneCaptionsFocusHint,
        border: OutlineInputBorder(
          borderRadius: BorderRadius.circular(AppRadius.m),
          borderSide: BorderSide.none,
        ),
      ),
    );
  }
}

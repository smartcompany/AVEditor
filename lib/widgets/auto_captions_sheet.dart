import 'dart:async';

import 'package:aveditor/l10n/l10n_extensions.dart';
import 'package:aveditor/models/text_template_pack.dart';
import 'package:aveditor/screens/paywall_screen.dart';
import 'package:aveditor/services/auto_caption_ad.dart';
import 'package:aveditor/services/auto_caption_pass.dart';
import 'package:aveditor/services/auto_caption_service.dart';
import 'package:aveditor/services/credit_service.dart';
import 'package:aveditor/services/pro_service.dart';
import 'package:aveditor/services/text_template_pack_service.dart';
import 'package:aveditor/theme/app_theme.dart';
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
    this.place = '',
    this.pack,
    this.payment = AutoCaptionPayment.ad,
  });

  final CaptionMode mode;

  /// Scene captions: voice, and what the user said about the video.
  final SceneTone tone;
  final String place;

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

/// Scene captions on the sheet (video clips only, not voice recordings).
class SceneCaptionChoice {
  const SceneCaptionChoice({
    required this.canUseSpeech,
    required this.startWithScene,
    required this.firstSecondsOnly,
    required this.findPlace,
  });

  /// False when the video has no sound: scene captions are then fixed.
  final bool canUseSpeech;

  /// Which one is picked first.
  final bool startWithScene;

  /// Set when the video is longer than scene captions cover.
  final int? firstSecondsOnly;

  /// Asks the AI where this was filmed; null when it can't tell.
  final Future<String?> Function(String language) findPlace;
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
  if (!hasPass) preloadAutoCaptionAd();
  var pack = packs.itemById(prefs.getString(_prefPack));
  if (pack != null && !packs.isInstalled(pack)) pack = null;
  var mode = scene != null && (scene.startWithScene || !scene.canUseSpeech)
      ? CaptionMode.scene
      : CaptionMode.speech;
  var tone =
      SceneTone.values.asNameMap()[prefs.getString(_prefTone)] ??
      SceneTone.info;
  var place = '';
  if (!context.mounted) return null;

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
                  Row(
                    children: [
                      const Icon(Icons.auto_awesome, size: 22),
                      const SizedBox(width: 8),
                      Text(
                        l10n.autoCaptionsTitle,
                        style: theme.textTheme.titleMedium,
                      ),
                    ],
                  ),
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
                    if (scene.firstSecondsOnly != null) ...[
                      const SizedBox(height: 4),
                      Text(
                        l10n.sceneCaptionsFirstSeconds(scene.firstSecondsOnly!),
                        key: const Key('scene-captions-first-seconds'),
                        style: muted,
                      ),
                    ],
                    const SizedBox(height: 16),
                    _ScenePlaceField(
                      initial: place,
                      onChanged: (v) => place = v,
                      findPlace: () => scene.findPlace(sceneLanguage),
                    ),
                    const SizedBox(height: 16),
                    Text(
                      l10n.sceneCaptionsTone,
                      style: theme.textTheme.labelLarge,
                    ),
                    const SizedBox(height: 6),
                    Wrap(
                      spacing: 8,
                      children: [
                        for (final t in SceneTone.values)
                          ChoiceChip(
                            key: Key('scene-tone-${t.name}'),
                            label: Text(switch (t) {
                              SceneTone.info => l10n.sceneCaptionsToneInfo,
                              SceneTone.mood => l10n.sceneCaptionsToneMood,
                              SceneTone.fun => l10n.sceneCaptionsToneFun,
                            }),
                            selected: tone == t,
                            onSelected: (_) => setSheetState(() => tone = t),
                          ),
                      ],
                    ),
                  ] else ...[
                    Text(l10n.autoCaptionsIntro),
                    const SizedBox(height: 8),
                    Text(l10n.autoCaptionsMaxNote(maxMinutes), style: muted),
                    const SizedBox(height: 20),
                    Text(
                      l10n.autoCaptionsLanguage,
                      style: theme.textTheme.labelLarge,
                    ),
                    const SizedBox(height: 6),
                    DropdownButtonFormField<String>(
                      key: const Key('auto-captions-language'),
                      initialValue: language,
                      isExpanded: true,
                      decoration: const InputDecoration(
                        isDense: true,
                        border: OutlineInputBorder(),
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
                  Text(
                    l10n.autoCaptionsStyle,
                    style: theme.textTheme.labelLarge,
                  ),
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
                          label: Text(
                            pack?.title ?? l10n.autoCaptionsStyleDefault,
                            overflow: TextOverflow.ellipsis,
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
                      children: _payButtons(
                        context,
                        sheetContext,
                        featureId: sceneMode
                            ? sceneCaptionsFeatureId
                            : autoCaptionsFeatureId,
                        onStart: (payment) => Navigator.of(sheetContext).pop(
                          AutoCaptionOptions(
                            mode: mode,
                            language: sceneMode ? sceneLanguage : language,
                            tone: tone,
                            place: place.trim(),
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

/// Start buttons: a saved free run alone when there is one. Otherwise the
/// ad and "크레딧 N으로 시작" (whenever the server prices the feature):
/// credits on top when affordable, the ad on top when short. Tapped while
/// short, the credits button explains (plan offer / refill date).
List<Widget> _payButtons(
  BuildContext context,
  BuildContext sheetContext, {
  required String featureId,
  required void Function(AutoCaptionPayment payment) onStart,
  required bool hasPass,
  required VoidCallback onCreditsChanged,
}) {
  final l10n = context.l10n;
  final credits = CreditService.instance;
  final cost = credits.featureCost(featureId);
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
          key: const Key('auto-captions-start-pass'),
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
        key: const Key('auto-captions-credits-short'),
        title: Text(l10n.autoCaptionsCreditsShortTitle),
        content: Text(
          subscribed
              ? l10n.autoCaptionsCreditsShortSubscribed(cost, balance)
              : l10n.autoCaptionsCreditsShortFree(cost, balance),
        ),
        actions: [
          TextButton(
            key: const Key('auto-captions-short-close'),
            onPressed: () => Navigator.of(dialogContext).pop(),
            child: Text(
              subscribed
                  ? MaterialLocalizations.of(dialogContext).okButtonLabel
                  : MaterialLocalizations.of(dialogContext).closeButtonLabel,
            ),
          ),
          if (!subscribed)
            FilledButton(
              key: const Key('auto-captions-get-credits'),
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
      key: const Key('auto-captions-start'),
      icon: const Icon(Icons.play_circle_outline),
      onPressed: () => onStart(AutoCaptionPayment.ad),
      label: Text(l10n.autoCaptionsWatchAd),
    ),
  );
  final creditsButton = SizedBox(
    width: double.infinity,
    child: (canPay ? FilledButton.icon : OutlinedButton.icon)(
      key: const Key('auto-captions-start-credits'),
      icon: const Icon(Icons.toll_outlined),
      onPressed: canPay
          ? () => onStart(AutoCaptionPayment.credits)
          : explainShort,
      label: Text(l10n.autoCaptionsUseCredits(cost, balance)),
    ),
  );
  if (!sellsForCredits) return [adButton];
  return canPay
      ? [creditsButton, const SizedBox(height: 8), adButton]
      : [adButton, const SizedBox(height: 8), creditsButton];
}

/// "Where / what was filmed" with a button that lets the AI guess the place.
/// The guess lands in the field, so the user confirms or fixes it there.
class _ScenePlaceField extends StatefulWidget {
  const _ScenePlaceField({
    required this.initial,
    required this.onChanged,
    required this.findPlace,
  });

  final String initial;
  final ValueChanged<String> onChanged;
  final Future<String?> Function() findPlace;

  @override
  State<_ScenePlaceField> createState() => _ScenePlaceFieldState();
}

enum _PlaceSearch { idle, running, found, notFound, failed }

class _ScenePlaceFieldState extends State<_ScenePlaceField> {
  late final _controller = TextEditingController(text: widget.initial);
  var _search = _PlaceSearch.idle;

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  Future<void> _find() async {
    final before = _controller.text;
    setState(() => _search = _PlaceSearch.running);
    String? place;
    var failed = false;
    try {
      place = await widget.findPlace();
    } catch (e) {
      debugPrint('[SceneCaptions] find place failed: $e');
      failed = true;
    }
    if (!mounted) return;
    // Never overwrite what the user typed meanwhile.
    final typed = _controller.text != before;
    if (place != null && !typed) {
      _controller.text = place;
      widget.onChanged(place);
    }
    setState(() {
      _search = typed
          ? _PlaceSearch.idle
          : failed
          ? _PlaceSearch.failed
          : place == null
          ? _PlaceSearch.notFound
          : _PlaceSearch.found;
    });
  }

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    final theme = Theme.of(context);
    final running = _search == _PlaceSearch.running;
    final note = switch (_search) {
      _PlaceSearch.idle || _PlaceSearch.running => null,
      _PlaceSearch.found => l10n.sceneCaptionsPlaceFound,
      _PlaceSearch.notFound => l10n.sceneCaptionsPlaceNotFound,
      _PlaceSearch.failed => l10n.sceneCaptionsPlaceFailed,
    };
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(l10n.sceneCaptionsPlace, style: theme.textTheme.labelLarge),
        const SizedBox(height: 6),
        TextField(
          key: const Key('scene-place'),
          controller: _controller,
          maxLength: 80,
          textInputAction: TextInputAction.done,
          decoration: InputDecoration(
            isDense: true,
            counterText: '',
            border: const OutlineInputBorder(),
            hintText: l10n.sceneCaptionsPlaceHint,
          ),
          onChanged: widget.onChanged,
        ),
        const SizedBox(height: 4),
        TextButton.icon(
          key: const Key('scene-find-place'),
          onPressed: running ? null : _find,
          icon: running
              ? const SizedBox.square(
                  dimension: 16,
                  child: CircularProgressIndicator(strokeWidth: 2),
                )
              : const Icon(Icons.location_searching, size: 18),
          label: Text(
            running
                ? l10n.sceneCaptionsFindingPlace
                : l10n.sceneCaptionsFindPlace,
          ),
        ),
        if (note != null)
          Text(
            note,
            key: const Key('scene-place-note'),
            style: theme.textTheme.bodySmall?.copyWith(color: AppTheme.muted),
          ),
      ],
    );
  }
}

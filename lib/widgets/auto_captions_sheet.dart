import 'package:aveditor/l10n/l10n_extensions.dart';
import 'package:aveditor/models/text_template_pack.dart';
import 'package:aveditor/services/text_template_pack_service.dart';
import 'package:aveditor/theme/app_theme.dart';
import 'package:aveditor/widgets/text_template_pack_browser.dart';
import 'package:flutter/material.dart';
import 'package:shared_preferences/shared_preferences.dart';

/// What the user picked on the auto captions sheet.
class AutoCaptionOptions {
  const AutoCaptionOptions({required this.language, this.pack});

  /// ISO 639-1 language code, or `auto`.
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

const _prefLanguage = 'auto_captions_language';
const _prefPack = 'auto_captions_pack';

/// Confirm sheet: spoken language (auto by default) and caption style.
/// With [withAd] the start button says an ad plays first. The last choices
/// are remembered. Returns null when dismissed.
Future<AutoCaptionOptions?> showAutoCaptionsSheet(
  BuildContext context, {
  required bool withAd,
  required int maxMinutes,
}) async {
  final prefs = await SharedPreferences.getInstance();
  final packs = TextTemplatePackService.instance;
  await packs.ensureInitialized();
  var language = prefs.getString(_prefLanguage) ?? 'auto';
  if (language != 'auto' &&
      !autoCaptionLanguages.any((l) => l.$1 == language)) {
    language = 'auto';
  }
  var pack = packs.itemById(prefs.getString(_prefPack));
  if (pack != null && !packs.isInstalled(pack)) pack = null;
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
          return SafeArea(
            child: Padding(
              padding: const EdgeInsets.fromLTRB(24, 0, 24, 16),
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
                  Text(l10n.autoCaptionsIntro),
                  if (withAd) ...[
                    const SizedBox(height: 8),
                    Text(l10n.autoCaptionsAdNote(maxMinutes), style: muted),
                  ],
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
                          onPressed: () => showTextTemplatePackBrowser(
                            context: context,
                            onSelected: (item) =>
                                setSheetState(() => pack = item),
                          ),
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
                  SizedBox(
                    width: double.infinity,
                    child: FilledButton.icon(
                      key: const Key('auto-captions-start'),
                      icon: Icon(
                        withAd ? Icons.play_circle_outline : Icons.auto_awesome,
                      ),
                      onPressed: () => Navigator.of(
                        sheetContext,
                      ).pop(AutoCaptionOptions(language: language, pack: pack)),
                      label: Text(
                        withAd
                            ? l10n.autoCaptionsWatchAd
                            : l10n.autoCaptionsStart,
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
    await prefs.setString(_prefLanguage, result.language);
    if (result.pack == null) {
      await prefs.remove(_prefPack);
    } else {
      await prefs.setString(_prefPack, result.pack!.id);
    }
  }
  return result;
}

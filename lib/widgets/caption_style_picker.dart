import 'package:aveditor/l10n/l10n_extensions.dart';
import 'package:aveditor/models/text_overlay.dart';
import 'package:aveditor/models/text_template_pack.dart';
import 'package:aveditor/services/text_template_pack_service.dart';
import 'package:aveditor/theme/app_theme.dart';
import 'package:aveditor/widgets/editor_dock_chrome.dart';
import 'package:aveditor/widgets/overlay_text_layout.dart';
import 'package:aveditor/widgets/text_studio_panel.dart';
import 'package:aveditor/widgets/text_template_pack_browser.dart';
import 'package:flutter/material.dart';

/// Caption look for auto captions, previewed on a sample sentence. Returns
/// the pack (null = basic).
Future<TextTemplatePackItem?> showCaptionStylePicker(
  BuildContext context, {
  TextTemplatePackItem? initial,
}) async {
  var packId = initial?.id;
  await showTextStylePicker(
    context,
    TextOverlay(
      text: context.l10n.autoCaptionsStylePreview,
      start: Duration.zero,
      end: const Duration(seconds: 3),
      fontSize: 64,
      packItemId: initial?.id,
      fontFamily: initial?.style.preferredFontId,
    ),
    onChanged: (picked, {required toAll}) => packId = picked.packItemId,
  );
  return TextTemplatePackService.instance.itemById(packId);
}

/// Title, "apply to all" checkbox and X, in one row at the top of the sheet.
const _pickerHeaderHeight = 44.0;

/// Picks a look for [initial] with the editor's own text panel (text effects +
/// text templates) under a live preview of its words.
///
/// The choice applies as it is tapped, so closing the sheet only closes it:
/// [onChanged] gets [initial] in the picked look (words and timing unchanged)
/// on every change. `toAll` is the "apply to all texts" checkbox, shown if
/// [offerApplyToAll]; it starts off.
Future<void> showTextStylePicker(
  BuildContext context,
  TextOverlay initial, {
  required void Function(TextOverlay picked, {required bool toAll}) onChanged,
  bool offerApplyToAll = false,
}) {
  var overlay = initial;
  var toAll = false;
  return showModalBottomSheet<void>(
    context: context,
    isScrollControlled: true,
    backgroundColor: Colors.transparent,
    builder: (sheetContext) {
      final height = MediaQuery.sizeOf(sheetContext).height * 0.6;
      return StatefulBuilder(
        builder: (context, setSheetState) {
          void update(VoidCallback change) {
            setSheetState(change);
            onChanged(overlay, toAll: toAll);
          }

          // One panel: compact preview card on top, the text panel below.
          return DecoratedBox(
            key: const Key('caption-style-picker'),
            decoration: EditorDockChrome.panelDecoration(),
            child: SizedBox(
              height: height,
              child: Column(
                children: [
                  SizedBox(
                    height: _pickerHeaderHeight,
                    child: Row(
                      children: [
                        const SizedBox(width: 16),
                        Expanded(
                          child: Text(
                            context.l10n.textStyle,
                            style: Theme.of(context).textTheme.titleMedium,
                          ),
                        ),
                        if (offerApplyToAll)
                          _ApplyToAllCheckbox(
                            value: toAll,
                            onChanged: (value) => update(() => toAll = value),
                          ),
                        EditorDockChrome.closeButton(
                          onPressed: () => Navigator.of(sheetContext).pop(),
                          tooltip: MaterialLocalizations.of(
                            context,
                          ).closeButtonTooltip,
                        ),
                        const SizedBox(width: 4),
                      ],
                    ),
                  ),
                  Padding(
                    padding: const EdgeInsets.symmetric(horizontal: 12),
                    child: _CaptionPreview(overlay: overlay),
                  ),
                  Expanded(
                    child: TextStudioPanel(
                      overlay: overlay,
                      chrome: false,
                      // Only the look changes: templates would swap in their
                      // sample text, and scrolling ones a longer duration.
                      onChanged: (next) =>
                          update(() => overlay = initial.withLookOf(next)),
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
}

class _ApplyToAllCheckbox extends StatelessWidget {
  const _ApplyToAllCheckbox({required this.value, required this.onChanged});

  final bool value;
  final ValueChanged<bool> onChanged;

  @override
  Widget build(BuildContext context) {
    return Material(
      type: MaterialType.transparency,
      child: MergeSemantics(
        child: InkWell(
          key: const Key('text-style-apply-all'),
          borderRadius: BorderRadius.circular(8),
          onTap: () => onChanged(!value),
          child: Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              Checkbox(
                value: value,
                onChanged: (next) => onChanged(next ?? false),
                visualDensity: VisualDensity.compact,
                materialTapTargetSize: MaterialTapTargetSize.shrinkWrap,
              ),
              Text(
                context.l10n.textStyleApplyToAll,
                style: Theme.of(context).textTheme.bodyMedium,
              ),
              const SizedBox(width: 8),
            ],
          ),
        ),
      ),
    );
  }
}

/// Soft "footage" tone so light and dark looks both read.
const _footageGradient = LinearGradient(
  begin: Alignment.topLeft,
  end: Alignment.bottomRight,
  colors: [Color(0xFF3B3350), Color(0xFF1E1A2B), Color(0xFF2B2338)],
);

/// Square button showing a sample in [overlay]'s look; opens the style picker.
class TextStyleButton extends StatelessWidget {
  const TextStyleButton({
    super.key,
    required this.overlay,
    required this.onPressed,
  });

  final TextOverlay overlay;
  final VoidCallback onPressed;

  static const _size = 48.0;

  @override
  Widget build(BuildContext context) {
    final pack = TextTemplatePackService.instance.itemById(overlay.packItemId);
    return Tooltip(
      message: context.l10n.textStyle,
      child: Semantics(
        button: true,
        label: context.l10n.textStyle,
        excludeSemantics: true,
        child: Material(
          type: MaterialType.transparency,
          child: Ink(
            width: _size,
            height: _size,
            decoration: BoxDecoration(
              borderRadius: BorderRadius.circular(8),
              gradient: _footageGradient,
            ),
            child: InkWell(
              borderRadius: BorderRadius.circular(8),
              onTap: onPressed,
              child: Padding(
                padding: const EdgeInsets.all(6),
                child: FittedBox(
                  fit: BoxFit.scaleDown,
                  child: OverlayTextDisplay(
                    text:
                        pack?.tilePreviewText ??
                        TextTemplatePackItem.defaultEffectSampleText,
                    color: overlay.color,
                    fontSize: 22,
                    maxWidth: 64,
                    template: resolveOverlayTemplate(overlay),
                    fontFamily: overlay.fontFamily,
                    composition: pack?.composition,
                  ),
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}

/// Small frame showing one caption as it will look, centred and scaled down
/// to fit (multi-line templates included).
class _CaptionPreview extends StatelessWidget {
  const _CaptionPreview({required this.overlay});

  final TextOverlay overlay;

  static const _height = 60.0;

  @override
  Widget build(BuildContext context) {
    final width = MediaQuery.sizeOf(context).width - 24;
    final text = OverlayTextDisplay(
      text: overlay.text,
      color: overlay.color,
      fontSize: 22,
      maxWidth: width - 32,
      template: resolveOverlayTemplate(overlay),
      fontFamily: overlay.fontFamily,
      textAlign: overlay.textAlign,
      // Multi-slot text templates, drawn the way the captions will be.
      composition: TextTemplatePackService.instance
          .itemById(overlay.packItemId)
          ?.composition,
    );
    final packId = overlay.packItemId;
    return Container(
      height: _height,
      width: double.infinity,
      clipBehavior: Clip.antiAlias,
      decoration: BoxDecoration(
        borderRadius: BorderRadius.circular(12),
        border: Border.all(color: AppTheme.muted.withValues(alpha: 0.18)),
        gradient: _footageGradient,
      ),
      padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 6),
      child: Center(
        child: FittedBox(
          fit: BoxFit.scaleDown,
          child: packId == null
              ? text
              : Stack(
                  alignment: Alignment.center,
                  clipBehavior: Clip.none,
                  children: [
                    PackLottieDecoration(
                      packItemId: packId,
                      width: width * 0.6,
                      height: _height - 12,
                    ),
                    text,
                  ],
                ),
        ),
      ),
    );
  }
}

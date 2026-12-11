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

/// Caption look for auto captions, picked with the editor's own text panel
/// (text effects + text templates) under a live caption preview. The choice
/// applies as it is tapped; closing the sheet keeps it. Returns the pack
/// (null = basic).
Future<TextTemplatePackItem?> showCaptionStylePicker(
  BuildContext context, {
  TextTemplatePackItem? initial,
}) async {
  final sample = context.l10n.autoCaptionsStylePreview;
  var overlay = TextOverlay(
    text: sample,
    start: Duration.zero,
    end: const Duration(seconds: 3),
    fontSize: 64,
    packItemId: initial?.id,
    fontFamily: initial?.style.preferredFontId,
  );
  await showModalBottomSheet<void>(
    context: context,
    isScrollControlled: true,
    backgroundColor: Colors.transparent,
    builder: (sheetContext) {
      final height = MediaQuery.sizeOf(sheetContext).height * 0.6;
      return StatefulBuilder(
        builder: (context, setSheetState) {
          // One panel: compact preview card on top, the text panel below.
          return DecoratedBox(
            key: const Key('caption-style-picker'),
            decoration: EditorDockChrome.panelDecoration(),
            child: SizedBox(
              height: height,
              child: Column(
                children: [
                  Padding(
                    padding: const EdgeInsets.fromLTRB(12, 12, 12, 4),
                    child: _CaptionPreview(overlay: overlay),
                  ),
                  Expanded(
                    child: TextStudioPanel(
                      overlay: overlay,
                      chrome: false,
                      // Keep the caption wording (templates would swap in
                      // their sample text); only the look changes.
                      onChanged: (next) => setSheetState(
                        () => overlay = next.copyWith(text: sample),
                      ),
                      onConfirm: () => Navigator.of(sheetContext).pop(),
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
  return TextTemplatePackService.instance.itemById(overlay.packItemId);
}

/// Small frame showing one caption as it will look, centred and scaled down
/// to fit (multi-line templates included).
class _CaptionPreview extends StatelessWidget {
  const _CaptionPreview({required this.overlay});

  final TextOverlay overlay;

  static const _height = 88.0;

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
        // Soft "footage" tone so light and dark looks both read.
        gradient: const LinearGradient(
          begin: Alignment.topLeft,
          end: Alignment.bottomRight,
          colors: [Color(0xFF3B3350), Color(0xFF1E1A2B), Color(0xFF2B2338)],
        ),
      ),
      padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 10),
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
                      height: _height - 20,
                    ),
                    text,
                  ],
                ),
        ),
      ),
    );
  }
}

import 'package:aveditor/l10n/l10n_extensions.dart';
import 'package:aveditor/models/text_entrance_animation.dart';
import 'package:aveditor/models/text_fx.dart';
import 'package:aveditor/models/text_overlay.dart';
import 'package:aveditor/models/text_template_pack.dart';
import 'package:aveditor/services/text_template_pack_service.dart';
import 'package:aveditor/theme/app_theme.dart';
import 'package:aveditor/widgets/editor_dock_chrome.dart';
import 'package:aveditor/widgets/overlay_text_layout.dart';
import 'package:aveditor/utils/text_fx_eval.dart';
import 'package:aveditor/widgets/text_entrance.dart';
import 'package:aveditor/widgets/text_studio_panel.dart';
import 'package:aveditor/widgets/text_template_pack_browser.dart';
import 'package:flutter/material.dart';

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
          return KeyedSubtree(
            key: const Key('caption-style-picker'),
            child: EditorDockChrome.shell(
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
                            ApplyToAllCheckbox(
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
            ),
          );
        },
      );
    },
  );
}

/// "Apply to all texts" checkbox with its label.
class ApplyToAllCheckbox extends StatelessWidget {
  const ApplyToAllCheckbox({
    super.key,
    required this.value,
    required this.onChanged,
  });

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
const _footageTone = Color(0xFF3A3A42);

/// Button showing a sample in [overlay]'s look, with an accent frame and a
/// label so it reads as a button; leads to its position, size and style.
class TextStyleButton extends StatelessWidget {
  const TextStyleButton({
    super.key,
    required this.overlay,
    required this.onPressed,
  });

  final TextOverlay overlay;
  final VoidCallback onPressed;

  static const _width = 76.0;
  static const _sampleHeight = 38.0;

  @override
  Widget build(BuildContext context) {
    final pack = TextTemplatePackService.instance.itemById(overlay.packItemId);
    return Tooltip(
      message: context.l10n.textBatchStyleButton,
      child: Semantics(
        button: true,
        label: context.l10n.textBatchStyleButton,
        excludeSemantics: true,
        child: Material(
          type: MaterialType.transparency,
          child: Ink(
            width: _width,
            decoration: BoxDecoration(
              borderRadius: BorderRadius.circular(8),
              color: AppTheme.accent.withValues(alpha: 0.12),
              border: Border.all(color: AppTheme.accent, width: 1.2),
            ),
            child: InkWell(
              borderRadius: BorderRadius.circular(8),
              onTap: onPressed,
              child: Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  Container(
                    width: double.infinity,
                    height: _sampleHeight,
                    margin: const EdgeInsets.all(3),
                    padding: const EdgeInsets.all(4),
                    decoration: BoxDecoration(
                      borderRadius: BorderRadius.circular(5),
                      color: _footageTone,
                    ),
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
                        composition: overlayComposition(overlay),
                      ),
                    ),
                  ),
                  Padding(
                    padding: const EdgeInsets.fromLTRB(4, 0, 4, 4),
                    child: FittedBox(
                      fit: BoxFit.scaleDown,
                      child: Row(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          const Icon(
                            Icons.tune_rounded,
                            size: 13,
                            color: AppTheme.accent,
                          ),
                          const SizedBox(width: 3),
                          Text(
                            context.l10n.textBatchStyleButton,
                            maxLines: 1,
                            style: const TextStyle(
                              fontSize: 11,
                              fontWeight: FontWeight.w600,
                              color: AppTheme.accent,
                            ),
                          ),
                        ],
                      ),
                    ),
                  ),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }
}

/// Small frame showing one caption as it will look, centred and scaled down
/// to fit (multi-line templates included). A template's entrance animation
/// or text FX plays on a loop, so a pick shows how the captions will move.
class _CaptionPreview extends StatefulWidget {
  const _CaptionPreview({required this.overlay});

  final TextOverlay overlay;

  @override
  State<_CaptionPreview> createState() => _CaptionPreviewState();
}

class _CaptionPreviewState extends State<_CaptionPreview>
    with SingleTickerProviderStateMixin {
  static const _height = 60.0;
  static const _fontSize = 22.0;

  /// The settled look stays up this long before the loop starts over.
  static const _holdMs = 900;

  /// Star Crawl / Credits run ~16 s on the canvas; compressed for the frame.
  static const _continuousMs = 4200;

  /// Text FX: the rest between intro and outro.
  static const _fxRestMs = 1000;

  late final AnimationController _loop = AnimationController(vsync: this);
  late TextEntranceAnimation _animation;
  TextFx? _fx;

  @override
  void initState() {
    super.initState();
    _resolve();
  }

  @override
  void didUpdateWidget(covariant _CaptionPreview oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (!oldWidget.overlay.hasSameLookAs(widget.overlay)) _resolve();
  }

  @override
  void dispose() {
    _loop.dispose();
    super.dispose();
  }

  void _resolve() {
    _animation = resolveOverlayAnimation(widget.overlay);
    _fx = resolveOverlayFx(widget.overlay);
    if (_animation.isContinuous) {
      _animation = _animation.copyWith(
        durationMs: _continuousMs,
        scrollStartFactor: 2.8,
        scrollEndFactor: -3.6,
      );
    }
    if (_fx == null && _animation.isNone) {
      _loop
        ..stop()
        ..value = 1;
      return;
    }
    _loop
      ..duration = Duration(milliseconds: _loopMs)
      ..stop()
      ..repeat();
  }

  int get _fxSpanMs => textFxMotionMs(_fx!, _text) + _fxRestMs;

  int get _entranceMs => _animation.isContinuous
      ? _continuousMs
      : _animation.durationMs.clamp(100, 10000);

  int get _loopMs {
    if (_fx != null) return _fxSpanMs + _holdMs ~/ 2;
    if (_animation.isContinuous) return _continuousMs;
    return _entranceMs + _holdMs;
  }

  String get _text => widget.overlay.text;

  TextEntranceState _entrance() {
    if (_animation.isNone) return TextEntranceState.fullyVisible;
    final elapsed = _loop.value * _loopMs;
    return evaluateTextEntrance(
      animationId: _animation.id,
      animation: _animation,
      text: _text,
      progress: (elapsed / _entranceMs).clamp(0.0, 1.0),
      fontSize: _fontSize,
      slotCount: TextTemplatePackService.instance
          .itemById(widget.overlay.packItemId)
          ?.composition
          ?.paintedSlotCount(_text),
    );
  }

  TextFxFrame? _fxFrame() {
    final fx = _fx;
    if (fx == null) return null;
    return evaluateTextFx(
      fx: fx,
      text: _text,
      elapsedMs: (_loop.value * _loopMs).round(),
      spanMs: _fxSpanMs,
      fontSize: _fontSize,
    );
  }

  @override
  Widget build(BuildContext context) {
    if (_fx == null && _animation.isNone) return _frame(null, null);
    return AnimatedBuilder(
      animation: _loop,
      builder: (context, _) =>
          _frame(_fx == null ? _entrance() : null, _fxFrame()),
    );
  }

  Widget _frame(TextEntranceState? entrance, TextFxFrame? fx) {
    final overlay = widget.overlay;
    final width = MediaQuery.sizeOf(context).width - 24;
    final text = OverlayTextDisplay(
      text: overlay.text,
      color: overlay.color,
      fontSize: _fontSize,
      maxWidth: width - 32,
      template: resolveOverlayTemplate(overlay),
      fontFamily: overlay.fontFamily,
      textAlign: overlay.textAlign,
      // Multi-slot text templates, drawn the way the captions will be.
      composition: overlayComposition(overlay),
      entrance: entrance,
      fx: fx,
    );
    final packId = overlay.packItemId;
    return Container(
      height: _height,
      width: double.infinity,
      clipBehavior: Clip.antiAlias,
      decoration: BoxDecoration(
        borderRadius: BorderRadius.circular(12),
        color: _footageTone,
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

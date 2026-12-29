import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';

/// The text field under [context], once it is built.
EditableTextState? findEditableText(BuildContext? context) {
  EditableTextState? found;
  void visit(Element element) {
    if (found != null) return;
    if (element case StatefulElement(state: final EditableTextState state)) {
      found = state;
      return;
    }
    element.visitChildren(visit);
  }

  context?.visitChildElements(visit);
  return found;
}

/// Puts a dark edge around the caret of the text field in [child]. A light
/// caret with it shows on any text and any video, whatever their colours.
class OutlinedCaret extends StatefulWidget {
  const OutlinedCaret({super.key, required this.width, required this.child});

  /// Caret colour that goes with the edge.
  static const color = Colors.white;

  /// Caret and edge on each side, in pixels on screen.
  static const screenWidth = 3.0;
  static const _screenEdge = 1.0;

  /// The field's own caret width, in the field's pixels.
  final double width;
  final Widget child;

  @override
  State<OutlinedCaret> createState() => _OutlinedCaretState();
}

class _OutlinedCaretState extends State<OutlinedCaret> {
  RenderEditable? _editable;
  _CaretEdgePainter? _painter;

  @override
  void initState() {
    super.initState();
    _attachAfterFrame();
  }

  @override
  void didUpdateWidget(OutlinedCaret oldWidget) {
    super.didUpdateWidget(oldWidget);
    _attachAfterFrame();
  }

  void _attachAfterFrame() => WidgetsBinding.instance.addPostFrameCallback((_) {
    if (mounted) _attach();
  });

  void _attach() {
    final editable = findEditableText(context)?.renderEditable;
    if (editable == null) return;
    final edge =
        widget.width * OutlinedCaret._screenEdge / OutlinedCaret.screenWidth;
    final old = _painter;
    if (identical(editable, _editable) &&
        old?.edge == edge &&
        identical(old?.visible, editable.showCursor)) {
      return;
    }
    final painter = _CaretEdgePainter(edge: edge, visible: editable.showCursor);
    editable.foregroundPainter = painter;
    old?.dispose();
    _editable = editable;
    _painter = painter;
  }

  @override
  void dispose() {
    _painter?.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => widget.child;
}

/// Blinks with the field's own caret, which stays on while typing or dragging.
class _CaretEdgePainter extends RenderEditablePainter {
  _CaretEdgePainter({required this.edge, required this.visible}) {
    visible.addListener(notifyListeners);
  }

  final double edge;
  final ValueListenable<bool> visible;
  final _paint = Paint()..color = Colors.black;

  @override
  void dispose() {
    visible.removeListener(notifyListeners);
    super.dispose();
  }

  @override
  void paint(Canvas canvas, Size size, RenderEditable renderEditable) {
    // iOS moves a caret of its own while the space bar is held.
    if (!visible.value || renderEditable.floatingCursorOn) return;
    final selection = renderEditable.selection;
    if (selection == null || !selection.isValid || !selection.isCollapsed) {
      return;
    }
    final caret = renderEditable.getLocalRectForCaret(selection.extent);
    final radius = renderEditable.cursorRadius ?? Radius.zero;
    final inner = RRect.fromRectAndRadius(caret, radius);
    // A ring, as this is painted over the caret.
    canvas.drawDRRect(inner.inflate(edge), inner, _paint);
  }

  @override
  bool shouldRepaint(RenderEditablePainter? oldDelegate) =>
      !identical(oldDelegate, this);
}

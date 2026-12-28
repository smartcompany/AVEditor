import 'dart:async';
import 'dart:typed_data';

import 'package:aveditor/l10n/l10n_extensions.dart';
import 'package:aveditor/models/canvas_ratio.dart';
import 'package:aveditor/models/clip_frame.dart';
import 'package:aveditor/services/analytics_service.dart';
import 'package:aveditor/theme/app_theme.dart';
import 'package:aveditor/utils/crop_rect.dart';
import 'package:aveditor/utils/logged_snackbar.dart';
import 'package:aveditor/widgets/app_ui.dart';
import 'package:flutter/material.dart';

/// Crop and 90° turns of one clip, on a still of it. Pops the new [ClipFrame],
/// or null when closed without applying.
class ClipFrameScreen extends StatefulWidget {
  const ClipFrameScreen({
    super.key,
    required this.initial,
    required this.loadStill,
  });

  final ClipFrame initial;

  /// The clip's picture as recorded (upright, not framed).
  final Future<Uint8List?> Function() loadStill;

  @override
  State<ClipFrameScreen> createState() => _ClipFrameScreenState();
}

class _ClipFrameScreenState extends State<ClipFrameScreen>
    with AnalyticsScreen {
  @override
  String get analyticsScreen => 'clip_frame';

  static const _ratios = [
    CanvasRatio.vertical,
    CanvasRatio.square,
    CanvasRatio.portrait,
    CanvasRatio.wide,
  ];

  late ClipFrame _frame = widget.initial;

  /// Shape the crop keeps; null: free.
  CanvasRatio? _ratio;
  Uint8List? _still;

  /// Width / height of [_still].
  double? _stillAspect;

  @override
  void initState() {
    super.initState();
    unawaited(_load());
  }

  Future<void> _load() async {
    try {
      final still = await widget.loadStill();
      if (still == null) throw StateError('clip_still_missing');
      final image = await decodeImageFromList(still);
      final aspect = image.width / image.height;
      image.dispose();
      if (!mounted) return;
      setState(() {
        _still = still;
        _stillAspect = aspect;
      });
    } catch (error, stack) {
      if (!mounted) return;
      showLoggedSnackBar(
        context,
        context.l10n.videoLoadError,
        error: error,
        stackTrace: stack,
      );
      Navigator.of(context).pop();
    }
  }

  /// [_ratio] in the units of the crop.
  double? get _cropRatio {
    final ratio = _ratio;
    final aspect = _stillAspect;
    if (ratio == null || aspect == null) return null;
    final turned = _frame.turnedAspect(aspect);
    return ratio.frameAspect(turned) / turned;
  }

  void _pickRatio(CanvasRatio? ratio) => setState(() {
    _ratio = ratio;
    _fitRatio();
  });

  void _fitRatio() {
    final ratio = _cropRatio;
    if (ratio != null) {
      _frame = _frame.withCrop(cropForRatio(_frame.crop, ratio));
    }
  }

  void _turn() => setState(() {
    _frame = _frame.turned();
    _fitRatio();
  });

  void _reset() => setState(() {
    _ratio = null;
    _frame = ClipFrame.none;
  });

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    final still = _still;
    final aspect = _stillAspect;
    return Scaffold(
      appBar: AppBar(
        leading: const CloseButton(),
        title: Text(l10n.editorToolFrame),
        actions: [
          TextButton(
            key: const Key('clip-frame-done'),
            onPressed: still == null
                ? null
                : () => Navigator.of(context).pop(_frame),
            child: Text(l10n.photoDone),
          ),
        ],
      ),
      body: SafeArea(
        child: Column(
          children: [
            Expanded(
              child: Padding(
                padding: const EdgeInsets.all(AppSpace.xl),
                child: Center(
                  child: still == null || aspect == null
                      ? const CircularProgressIndicator(strokeWidth: 2.5)
                      : AspectRatio(
                          aspectRatio: _frame.turnedAspect(aspect),
                          child: Stack(
                            fit: StackFit.expand,
                            children: [
                              RotatedBox(
                                quarterTurns: _frame.quarterTurns,
                                child: Image.memory(still, fit: BoxFit.fill),
                              ),
                              _CropFrame(
                                crop: _frame.crop,
                                ratio: _cropRatio,
                                onChanged: (crop) => setState(
                                  () => _frame = _frame.withCrop(crop),
                                ),
                              ),
                            ],
                          ),
                        ),
                ),
              ),
            ),
            SingleChildScrollView(
              scrollDirection: Axis.horizontal,
              padding: const EdgeInsets.symmetric(horizontal: AppSpace.l),
              child: Row(
                spacing: AppSpace.s,
                children: [
                  AppPill(
                    label: l10n.clipFrameFree,
                    selected: _ratio == null,
                    onTap: () => _pickRatio(null),
                  ),
                  for (final ratio in _ratios)
                    AppPill(
                      key: ValueKey('clip-frame-${ratio.name}'),
                      label: ratio.ratioLabel,
                      selected: _ratio == ratio,
                      onTap: () => _pickRatio(ratio),
                    ),
                ],
              ),
            ),
            Padding(
              padding: const EdgeInsets.all(AppSpace.l),
              child: Row(
                children: [
                  Expanded(
                    child: OutlinedButton.icon(
                      key: const Key('clip-frame-reset'),
                      onPressed: _frame.isNone ? null : _reset,
                      icon: const Icon(Icons.restart_alt_rounded, size: 20),
                      label: OneLineText(l10n.clipFrameReset),
                    ),
                  ),
                  const SizedBox(width: AppSpace.m),
                  Expanded(
                    child: OutlinedButton.icon(
                      key: const Key('clip-frame-turn'),
                      onPressed: still == null ? null : _turn,
                      icon: const Icon(
                        Icons.rotate_90_degrees_cw_rounded,
                        size: 20,
                      ),
                      label: OneLineText(l10n.clipFrameTurn),
                    ),
                  ),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }
}

/// The crop over the picture: drag a corner to resize, the inside to move.
class _CropFrame extends StatefulWidget {
  const _CropFrame({
    required this.crop,
    required this.ratio,
    required this.onChanged,
  });

  final Rect crop;
  final double? ratio;
  final ValueChanged<Rect> onChanged;

  @override
  State<_CropFrame> createState() => _CropFrameState();
}

class _CropFrameState extends State<_CropFrame> {
  /// How far from a corner a finger still takes it.
  static const _reach = 32.0;

  /// Corner being dragged; null while the whole crop moves.
  ({bool left, bool top})? _corner;

  /// Crop and finger where the drag began: each update counts from there, so
  /// a finger past the edge comes back without a jump.
  Rect? _from;
  Offset _touch = Offset.zero;

  void _begin(Offset at, Size size) {
    final crop = widget.crop;
    _from = crop;
    _touch = at;
    _corner = null;
    var nearest = _reach;
    for (final left in const [true, false]) {
      for (final top in const [true, false]) {
        final corner = Offset(
          (left ? crop.left : crop.right) * size.width,
          (top ? crop.top : crop.bottom) * size.height,
        );
        final distance = (at - corner).distance;
        if (distance > nearest) continue;
        nearest = distance;
        _corner = (left: left, top: top);
      }
    }
  }

  void _drag(Offset at, Size size) {
    final from = _from;
    if (from == null) return;
    final by = Offset(
      (at.dx - _touch.dx) / size.width,
      (at.dy - _touch.dy) / size.height,
    );
    final corner = _corner;
    widget.onChanged(
      corner == null
          ? moveCrop(from, by)
          : resizeCrop(
              from,
              by,
              left: corner.left,
              top: corner.top,
              ratio: widget.ratio,
            ),
    );
  }

  @override
  Widget build(BuildContext context) {
    return LayoutBuilder(
      builder: (context, constraints) {
        final size = constraints.biggest;
        return GestureDetector(
          key: const Key('clip-frame-crop'),
          behavior: HitTestBehavior.opaque,
          // From the touch itself: a pan reports its start a little later.
          onPanDown: (d) => _begin(d.localPosition, size),
          onPanUpdate: (d) => _drag(d.localPosition, size),
          onPanEnd: (_) => _from = null,
          child: CustomPaint(painter: _CropPainter(widget.crop)),
        );
      },
    );
  }
}

class _CropPainter extends CustomPainter {
  const _CropPainter(this.crop);

  final Rect crop;

  @override
  void paint(Canvas canvas, Size size) {
    final part = Rect.fromLTRB(
      crop.left * size.width,
      crop.top * size.height,
      crop.right * size.width,
      crop.bottom * size.height,
    );
    canvas.drawPath(
      Path()
        ..fillType = PathFillType.evenOdd
        ..addRect(Offset.zero & size)
        ..addRect(part),
      Paint()..color = Colors.black54,
    );
    final thin = Paint()
      ..color = Colors.white38
      ..strokeWidth = 1;
    for (final third in const [1 / 3, 2 / 3]) {
      final x = part.left + part.width * third;
      final y = part.top + part.height * third;
      canvas.drawLine(Offset(x, part.top), Offset(x, part.bottom), thin);
      canvas.drawLine(Offset(part.left, y), Offset(part.right, y), thin);
    }
    canvas.drawRect(
      part,
      Paint()
        ..color = Colors.white
        ..style = PaintingStyle.stroke
        ..strokeWidth = 1.5,
    );
    // Grips at the corners.
    final grip = Paint()
      ..color = Colors.white
      ..strokeWidth = 4
      ..strokeCap = StrokeCap.round;
    const length = 18.0;
    for (final (corner, x, y) in [
      (part.topLeft, 1, 1),
      (part.topRight, -1, 1),
      (part.bottomLeft, 1, -1),
      (part.bottomRight, -1, -1),
    ]) {
      canvas.drawLine(corner, corner.translate(length * x, 0), grip);
      canvas.drawLine(corner, corner.translate(0, length * y), grip);
    }
  }

  @override
  bool shouldRepaint(_CropPainter old) => old.crop != crop;
}

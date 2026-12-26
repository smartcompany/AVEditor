import 'dart:math' as math;
import 'dart:typed_data';
import 'dart:ui' as ui;

import 'package:aveditor/models/video_effect.dart';
import 'package:flutter/material.dart';

/// White drawings of every [EffectShape] in one row; layers tint them.
/// Listeners hear when it is ready.
class VideoEffectSprites extends ChangeNotifier {
  VideoEffectSprites._();

  static final VideoEffectSprites shared = VideoEffectSprites._();

  static const cell = 128.0;

  ui.Image? _sheet;
  Future<void>? _making;

  /// Null until [ensure] is done.
  ui.Image? get sheet => _sheet;

  Future<void> ensure() => _making ??= _make();

  Future<void> _make() async {
    final recorder = ui.PictureRecorder();
    final canvas = Canvas(recorder);
    for (final shape in EffectShape.values) {
      canvas
        ..save()
        ..translate((shape.index + 0.5) * cell, cell / 2)
        ..clipRect(
          Rect.fromCenter(center: Offset.zero, width: cell, height: cell),
        );
      _draw(canvas, shape);
      canvas.restore();
    }
    final picture = recorder.endRecording();
    _sheet = await picture.toImage(
      (cell * EffectShape.values.length).round(),
      cell.round(),
    );
    picture.dispose();
    notifyListeners();
  }

  static void _draw(Canvas canvas, EffectShape shape) {
    // Clear edge pixels, so scaled sprites never pick up a neighbour.
    const r = cell / 2 - 3;
    final white = Paint()..color = Colors.white;
    Paint radial(List<double> alphas, List<double> stops, double radius) =>
        Paint()
          ..shader = ui.Gradient.radial(Offset.zero, radius, [
            for (final alpha in alphas) Colors.white.withValues(alpha: alpha),
          ], stops);

    switch (shape) {
      case EffectShape.sparkle:
        canvas.drawCircle(
          Offset.zero,
          r * 0.6,
          radial([0.55, 0.16, 0], [0, 0.4, 1], r * 0.6),
        );
        final star = Path()..moveTo(0, -r);
        for (var i = 0; i < 4; i++) {
          final end = Offset.fromDirection(i * math.pi / 2, r);
          final dent = Offset.fromDirection((i - 0.5) * math.pi / 2, r * 0.1);
          star.quadraticBezierTo(dent.dx, dent.dy, end.dx, end.dy);
        }
        canvas
          ..drawPath(star..close(), white)
          ..drawCircle(Offset.zero, r * 0.14, white);
      case EffectShape.dot:
        canvas.drawCircle(
          Offset.zero,
          r,
          radial([1, 0.95, 0.3, 0], [0, 0.35, 0.6, 1], r),
        );
      case EffectShape.glow:
        canvas.drawCircle(
          Offset.zero,
          r,
          radial([1, 0.78, 0.37, 0.1, 0], [0, 0.25, 0.5, 0.75, 1], r),
        );
      case EffectShape.ring:
        canvas
          ..drawCircle(
            Offset.zero,
            r - 2,
            Paint()..color = Colors.white.withValues(alpha: 0.35),
          )
          ..drawCircle(
            Offset.zero,
            r - 4,
            Paint()
              ..style = PaintingStyle.stroke
              ..strokeWidth = 4
              ..color = Colors.white.withValues(alpha: 0.9),
          );
      case EffectShape.heart:
        canvas.drawPath(
          Path()
            ..moveTo(0, r * 0.85)
            ..cubicTo(-r * 1.5, -r * 0.1, -r * 0.75, -r * 1.15, 0, -r * 0.4)
            ..cubicTo(r * 0.75, -r * 1.15, r * 1.5, -r * 0.1, 0, r * 0.85)
            ..close(),
          white,
        );
      case EffectShape.petal:
        canvas.drawPath(
          Path()
            ..moveTo(0, r * 0.9)
            ..cubicTo(
              -r * 0.95,
              r * 0.3,
              -r * 0.6,
              -r * 0.8,
              -r * 0.15,
              -r * 0.85,
            )
            ..lineTo(0, -r * 0.62)
            ..lineTo(r * 0.15, -r * 0.85)
            ..cubicTo(r * 0.6, -r * 0.8, r * 0.95, r * 0.3, 0, r * 0.9)
            ..close(),
          white,
        );
      case EffectShape.paper:
        canvas.drawRRect(
          RRect.fromRectAndRadius(
            Rect.fromCenter(
              center: Offset.zero,
              width: r * 0.8,
              height: r * 1.5,
            ),
            const Radius.circular(4),
          ),
          white,
        );
    }
  }
}

/// Draws [effect] over a frame of [size], [elapsed] after it started. The
/// preview and the export both use this, and the same time gives the same
/// picture. Nothing is drawn until the sprites are ready.
void paintVideoEffect(
  Canvas canvas,
  Size size,
  VideoEffect effect,
  Duration elapsed,
) {
  final sheet = VideoEffectSprites.shared.sheet;
  if (sheet == null || size.isEmpty) return;
  final loop = effect.loop.inMicroseconds;
  final time = (elapsed.inMicroseconds % loop) / loop;
  canvas
    ..save()
    ..clipRect(Offset.zero & size);
  for (final (index, layer) in effect.layers.indexed) {
    _paintLayer(canvas, size, sheet, layer, time, seed: index + 1);
  }
  canvas.restore();
}

void _paintLayer(
  Canvas canvas,
  Size size,
  ui.Image sheet,
  EffectLayer layer,
  double time, {
  required int seed,
}) {
  const cell = VideoEffectSprites.cell;
  final random = math.Random(seed * 1000 + layer.count);
  final transforms = Float32List(layer.count * 4);
  final rects = Float32List(layer.count * 4);
  final colors = Int32List(layer.count);
  final still = layer.drift == Offset.zero;
  final left = layer.shape.index * cell;

  for (var i = 0; i < layer.count; i++) {
    final phase = random.nextDouble();
    final startX = random.nextDouble() - layer.drift.dx / 2;
    final startY = random.nextDouble() - layer.drift.dy / 2;
    final weight = random.nextDouble();
    final angle = random.nextDouble();
    final color = layer.colors[random.nextInt(layer.colors.length)];

    // Each shape lives [cycles] whole lives per loop, so the end of the loop
    // meets its start. Moving ones stay full for most of the way.
    final life = (time * layer.cycles + phase) % 1;
    final shown = still
        ? math.pow(math.sin(math.pi * life), 2).toDouble()
        : math.min(1.0, 5 * math.min(life, 1 - life));

    final x =
        startX +
        layer.drift.dx * life +
        layer.sway * math.sin(2 * math.pi * (life + phase));
    final y = startY + layer.drift.dy * life;
    // Many small ones, few big ones.
    final wide =
        (layer.minSize + (layer.maxSize - layer.minSize) * weight * weight) *
        size.shortestSide *
        (layer.shape == EffectShape.sparkle ? 0.4 + 0.6 * shown : 1);
    final turn = layer.spin == 0
        ? 0.0
        : 2 * math.pi * (angle + layer.spin * life);

    final scos = math.cos(turn) * wide / cell;
    final ssin = math.sin(turn) * wide / cell;
    final at = i * 4;
    transforms[at] = scos;
    transforms[at + 1] = ssin;
    transforms[at + 2] = x * size.width - (scos - ssin) * cell / 2;
    transforms[at + 3] = y * size.height - (ssin + scos) * cell / 2;
    rects[at] = left;
    rects[at + 1] = 0;
    rects[at + 2] = left + cell;
    rects[at + 3] = cell;
    colors[i] = color.withValues(alpha: shown * layer.opacity).toARGB32();
  }
  canvas.drawRawAtlas(
    sheet,
    transforms,
    rects,
    colors,
    BlendMode.modulate,
    null,
    Paint()..filterQuality = FilterQuality.medium,
  );
}

/// [paintVideoEffect] as a widget. It lets touches through.
class VideoEffectView extends StatefulWidget {
  const VideoEffectView({
    super.key,
    required this.effect,
    required this.elapsed,
  });

  final VideoEffect effect;
  final Duration elapsed;

  @override
  State<VideoEffectView> createState() => _VideoEffectViewState();
}

class _VideoEffectViewState extends State<VideoEffectView> {
  @override
  void initState() {
    super.initState();
    VideoEffectSprites.shared.ensure();
  }

  @override
  Widget build(BuildContext context) => IgnorePointer(
    child: CustomPaint(
      size: Size.infinite,
      painter: _VideoEffectPainter(widget.effect, widget.elapsed),
    ),
  );
}

/// A still of [effect] for a small tile. Drawn enlarged, or its shapes would
/// be specks.
class VideoEffectThumbnail extends StatelessWidget {
  const VideoEffectThumbnail(this.effect, {super.key});

  final VideoEffect effect;

  @override
  Widget build(BuildContext context) => ClipRect(
    child: Transform.scale(
      scale: 2,
      child: VideoEffectView(effect: effect, elapsed: effect.loop * 0.4),
    ),
  );
}

class _VideoEffectPainter extends CustomPainter {
  _VideoEffectPainter(this.effect, this.elapsed)
    : super(repaint: VideoEffectSprites.shared);

  final VideoEffect effect;
  final Duration elapsed;

  @override
  void paint(Canvas canvas, Size size) =>
      paintVideoEffect(canvas, size, effect, elapsed);

  @override
  bool shouldRepaint(_VideoEffectPainter old) =>
      old.effect != effect || old.elapsed != elapsed;
}

import 'dart:math' as math;
import 'dart:typed_data';

import 'package:aveditor/models/text_fx.dart';
import 'package:aveditor/services/text_pack_image_cache.dart';
import 'package:aveditor/utils/text_fx_eval.dart';
import 'package:characters/characters.dart';
import 'package:flutter/painting.dart';

/// Where the text block sits on the canvas, for FX layers.
class TextFxBlock {
  TextFxBlock({
    required this.rect,
    required this.fontSize,
    required this.accent,
    required this.glyphCentersOf,
  });

  final Rect rect;
  final double fontSize;
  final Color accent;

  /// Computes [glyphCenters]; only called when a glyph-origin burst runs.
  final List<Offset> Function() glyphCentersOf;
  List<Offset>? _centers;

  /// Centres of painted (non-blank) glyphs, computed on first use.
  List<Offset> get glyphCenters => _centers ??= glyphCentersOf();
}

/// Centres of the non-blank graphemes of [painter]'s text at [origin].
List<Offset> textFxGlyphCenters({
  required TextPainter painter,
  required String text,
  required Offset origin,
}) {
  final centers = <Offset>[];
  var utf16 = 0;
  for (final g in text.characters) {
    final next = utf16 + g.length;
    if (g.trim().isNotEmpty) {
      final boxes = painter.getBoxesForSelection(
        TextSelection(baseOffset: utf16, extentOffset: next),
      );
      if (boxes.isNotEmpty) {
        final b = boxes.first;
        centers.add(
          origin + Offset((b.left + b.right) / 2, (b.top + b.bottom) / 2),
        );
      }
    }
    utf16 = next;
  }
  return centers;
}

/// Image layers and particles behind the text.
void paintTextFxBack(Canvas canvas, TextFxFrame frame, TextFxBlock block) {
  _paintImages(canvas, frame.images, FxZ.back, block);
  _paintParticles(canvas, frame.back, block);
}

/// Image layers and particles in front of the text.
void paintTextFxFront(Canvas canvas, TextFxFrame frame, TextFxBlock block) {
  _paintImages(canvas, frame.images, FxZ.front, block);
  _paintParticles(canvas, frame.front, block);
}

void _paintImages(
  Canvas canvas,
  List<FxImageSample> samples,
  FxZ z,
  TextFxBlock block,
) {
  for (final sample in samples) {
    final layer = sample.layer;
    if (layer.z != z || sample.opacity <= 0.01) continue;
    final image = TextPackImageCache.instance.fx(layer.url);
    if (image == null) continue;
    final width = layer.width > 0
        ? layer.width * block.rect.width
        : (layer.widthEm > 0 ? layer.widthEm * block.fontSize : block.rect.width);
    final aspect = image.width == 0 ? layer.aspect : image.height / image.width;
    final height = width * aspect;
    final anchor = layer.anchor.unit;
    final centre = block.rect.center +
        Offset(
          anchor.x * block.rect.width / 2 + layer.dx * block.fontSize + sample.dx,
          anchor.y * block.rect.height / 2 + layer.dy * block.fontSize + sample.dy,
        );
    final paint = Paint()
      ..filterQuality = FilterQuality.medium
      ..color = Color.fromRGBO(255, 255, 255, sample.opacity);
    if (layer.tint) {
      paint.colorFilter = ColorFilter.mode(
        block.accent.withValues(alpha: sample.opacity),
        BlendMode.srcIn,
      );
    }
    canvas
      ..save()
      ..translate(centre.dx, centre.dy)
      ..rotate(sample.rotation)
      ..scale(sample.scale * sample.sx, sample.scale * sample.sy);
    canvas.drawImageRect(
      image,
      Rect.fromLTWH(0, 0, image.width.toDouble(), image.height.toDouble()),
      Rect.fromCenter(center: Offset.zero, width: width, height: height),
      paint,
    );
    canvas.restore();
  }
}

Offset _originOf(FxParticleSample p, TextFxBlock block) {
  if (p.origin == FxOrigin.glyphs) {
    final centers = block.glyphCenters;
    if (centers.isNotEmpty) {
      final i = (p.glyphPick * centers.length).floor().clamp(
        0,
        centers.length - 1,
      );
      return centers[i];
    }
  }
  final r = block.rect;
  return Offset(r.left + r.width * p.ou, r.top + r.height * p.ov);
}

void _paintParticles(
  Canvas canvas,
  List<FxParticleSample> samples,
  TextFxBlock block,
) {
  for (final p in samples) {
    if (p.opacity <= 0.01 || p.size <= 0.2) continue;
    final at = _originOf(p, block) + Offset(p.dx, p.dy);
    final base = p.color == null ? block.accent : Color(p.color!);
    final color = base.withValues(alpha: (base.a * p.opacity).clamp(0.0, 1.0));
    final paint = Paint()
      ..color = color
      ..isAntiAlias = true;
    if (p.blur > 0.3) {
      paint.maskFilter = MaskFilter.blur(BlurStyle.normal, p.blur);
    }
    switch (p.shape) {
      case FxShape.spark:
        final speed = math.sqrt(p.vx * p.vx + p.vy * p.vy);
        final len = p.size + speed * p.stretch;
        final dir = speed < 1 ? const Offset(1, 0) : Offset(p.vx, p.vy) / speed;
        paint
          ..strokeWidth = math.max(1.0, p.size * 0.35)
          ..strokeCap = StrokeCap.round;
        canvas.drawLine(at - dir * len, at, paint);
      case FxShape.smoke:
        paint
          ..color = color.withValues(alpha: color.a * 0.55)
          ..maskFilter = MaskFilter.blur(
            BlurStyle.normal,
            math.max(p.blur, p.size * 0.3),
          );
        canvas.drawCircle(at, p.size / 2, paint);
      case FxShape.circle:
        canvas.drawCircle(at, p.size / 2, paint);
      case FxShape.ring:
        paint
          ..style = PaintingStyle.stroke
          ..strokeWidth = math.max(1.0, p.size * 0.12);
        canvas.drawCircle(at, p.size / 2, paint);
      case FxShape.image:
        final image =
            p.image == null ? null : TextPackImageCache.instance.fx(p.image!);
        if (image == null) continue;
        final h = p.size * image.height / math.max(1, image.width);
        canvas
          ..save()
          ..translate(at.dx, at.dy)
          ..rotate(p.rotation);
        canvas.drawImageRect(
          image,
          Rect.fromLTWH(0, 0, image.width.toDouble(), image.height.toDouble()),
          Rect.fromCenter(center: Offset.zero, width: p.size, height: h),
          Paint()
            ..filterQuality = FilterQuality.medium
            ..color = Color.fromRGBO(255, 255, 255, p.opacity),
        );
        canvas.restore();
      case FxShape.square:
      case FxShape.confetti:
      case FxShape.shard:
      case FxShape.star:
      case FxShape.heart:
        canvas
          ..save()
          ..translate(at.dx, at.dy)
          ..rotate(p.rotation);
        if (p.shape == FxShape.confetti) {
          // Tumbling paper: height flips with the spin.
          final flip = (math.cos(p.rotation * 1.7)).abs() * 0.5 + 0.08;
          canvas.drawRect(
            Rect.fromCenter(
              center: Offset.zero,
              width: p.size,
              height: p.size * flip,
            ),
            paint,
          );
        } else {
          canvas.drawPath(fxShapePath(p.shape, p.size), paint);
        }
        canvas.restore();
    }
  }
}

final _pathCache = <FxShape, Path>{};

/// Unit-size (1×1) path for a particle shape, scaled to [size].
Path fxShapePath(FxShape shape, double size) {
  final unit = _pathCache.putIfAbsent(shape, () => _unitPath(shape));
  return unit.transform(_scaleMatrix(size));
}

/// Column-major 4×4 uniform scale for [Path.transform].
Float64List _scaleMatrix(double s) => Float64List(16)
  ..[0] = s
  ..[5] = s
  ..[10] = 1
  ..[15] = 1;

Path _unitPath(FxShape shape) {
  switch (shape) {
    case FxShape.shard:
      return Path()
        ..moveTo(-0.5, -0.32)
        ..lineTo(0.42, -0.5)
        ..lineTo(0.18, 0.5)
        ..close();
    case FxShape.star:
      final path = Path();
      for (var i = 0; i < 10; i++) {
        final r = i.isEven ? 0.5 : 0.21;
        final a = -math.pi / 2 + i * math.pi / 5;
        final pt = Offset(math.cos(a) * r, math.sin(a) * r);
        if (i == 0) {
          path.moveTo(pt.dx, pt.dy);
        } else {
          path.lineTo(pt.dx, pt.dy);
        }
      }
      return path..close();
    case FxShape.heart:
      return Path()
        ..moveTo(0, 0.42)
        ..cubicTo(-0.55, 0.05, -0.5, -0.45, 0, -0.18)
        ..cubicTo(0.5, -0.45, 0.55, 0.05, 0, 0.42)
        ..close();
    case FxShape.square:
    case FxShape.confetti:
    case FxShape.circle:
    case FxShape.spark:
    case FxShape.smoke:
    case FxShape.ring:
    case FxShape.image:
      return Path()..addRect(const Rect.fromLTWH(-0.5, -0.5, 1, 1));
  }
}

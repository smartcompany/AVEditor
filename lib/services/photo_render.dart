import 'dart:math' as math;
import 'dart:ui' as ui;

import 'package:aveditor/models/photo_edit.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/painting.dart';
import 'package:image/image.dart' as img;

/// Drawing for the photo tools. The same paint functions draw the live
/// preview (any size) and the saved picture (full size), so what people see
/// is what gets saved.
abstract final class PhotoRender {
  /// Long side of collage / canvas output.
  static const outputLongSide = 1920.0;

  /// Long side batch-edited photos keep at most.
  static const batchLongSide = 2400;

  /// Decodes [bytes] with the long side at most [maxSide] (keeps the shape).
  static Future<ui.Image> decode(Uint8List bytes, {int maxSide = 2400}) async {
    final buffer = await ui.ImmutableBuffer.fromUint8List(bytes);
    final descriptor = await ui.ImageDescriptor.encoded(buffer);
    final w = descriptor.width;
    final h = descriptor.height;
    final scale = math.min(1.0, maxSide / math.max(w, h));
    final codec = await descriptor.instantiateCodec(
      targetWidth: (w * scale).round(),
      targetHeight: (h * scale).round(),
    );
    final frame = await codec.getNextFrame();
    codec.dispose();
    descriptor.dispose();
    buffer.dispose();
    return frame.image;
  }

  /// Output size for a frame of [aspect] (width / height).
  static Size frameSize(double aspect) => aspect >= 1
      ? Size(outputLongSide, (outputLongSide / aspect).roundToDouble())
      : Size((outputLongSide * aspect).roundToDouble(), outputLongSide);

  /// Part of an image of [image] size that fills [target]'s shape (centre
  /// crop).
  static Rect coverSource(Size image, Size target) {
    final imageAspect = image.width / image.height;
    final targetAspect = target.width / target.height;
    if (imageAspect > targetAspect) {
      final w = image.height * targetAspect;
      return Rect.fromLTWH((image.width - w) / 2, 0, w, image.height);
    }
    final h = image.width / targetAspect;
    return Rect.fromLTWH(0, (image.height - h) / 2, image.width, h);
  }

  static Size _sizeOf(ui.Image image) =>
      Size(image.width.toDouble(), image.height.toDouble());

  static Paint _paint(List<double>? matrix) => Paint()
    ..filterQuality = FilterQuality.high
    ..isAntiAlias = true
    ..colorFilter = matrix == null ? null : ColorFilter.matrix(matrix);

  /// [image] centre-cropped to fill [dst].
  static void paintCover(
    Canvas canvas,
    ui.Image image,
    Rect dst, {
    List<double>? matrix,
    double radius = 0,
  }) {
    final src = coverSource(_sizeOf(image), dst.size);
    if (radius > 0) {
      canvas.save();
      canvas.clipRRect(RRect.fromRectAndRadius(dst, Radius.circular(radius)));
    }
    canvas.drawImageRect(image, src, dst, _paint(matrix));
    if (radius > 0) canvas.restore();
  }

  /// Where each of [layout]'s cells lands in a frame of [size]. [spacing]
  /// is the gap as a fraction of the short side (also the outer margin).
  static List<Rect> collageCells(
    Size size,
    CollageLayout layout, {
    double spacing = 0,
  }) {
    final gap = size.shortestSide * spacing;
    final inner = Rect.fromLTWH(
      gap,
      gap,
      size.width - gap * 2,
      size.height - gap * 2,
    );
    return [
      for (final cell in layout.cells)
        Rect.fromLTWH(
          inner.left + cell.left * inner.width + gap / 2,
          inner.top + cell.top * inner.height + gap / 2,
          math.max(0, cell.width * inner.width - gap),
          math.max(0, cell.height * inner.height - gap),
        ),
    ];
  }

  /// Collage: [images] in [layout]'s cells (same order).
  static void paintCollage(
    Canvas canvas,
    Size size,
    List<ui.Image> images,
    CollageLayout layout, {
    double spacing = 0,
    Color background = const Color(0xFFFFFFFF),
    double cornerRadius = 0,
  }) {
    canvas.drawRect(Offset.zero & size, Paint()..color = background);
    final cells = collageCells(size, layout, spacing: spacing);
    for (var i = 0; i < cells.length && i < images.length; i++) {
      final dst = cells[i];
      if (dst.width <= 0 || dst.height <= 0) continue;
      paintCover(
        canvas,
        images[i],
        dst,
        radius: cornerRadius * size.shortestSide,
      );
    }
  }

  /// Canvas: [image] fitted inside the frame at [scale] (1 = touches the
  /// edges), the rest filled by [background].
  static void paintCanvas(
    Canvas canvas,
    Size size,
    ui.Image image,
    CanvasBackground background, {
    double scale = 1,
  }) {
    final frame = Offset.zero & size;
    switch (background) {
      case CanvasBackground.blur:
        final sigma = size.shortestSide * 0.04;
        canvas.save();
        canvas.clipRect(frame);
        canvas.saveLayer(
          frame,
          Paint()..imageFilter = ui.ImageFilter.blur(sigmaX: sigma, sigmaY: sigma),
        );
        // Over-draw so the blur has no soft dark edge.
        paintCover(canvas, image, frame.inflate(sigma * 2));
        canvas.restore();
        canvas.drawRect(frame, Paint()..color = const Color(0x40000000));
        canvas.restore();
      case CanvasBackground.white:
        canvas.drawRect(frame, Paint()..color = const Color(0xFFFFFFFF));
      case CanvasBackground.black:
        canvas.drawRect(frame, Paint()..color = const Color(0xFF000000));
    }
    final imageSize = _sizeOf(image);
    final fit = math.min(
      size.width / imageSize.width,
      size.height / imageSize.height,
    );
    final w = imageSize.width * fit * scale;
    final h = imageSize.height * fit * scale;
    final dst = Rect.fromCenter(center: frame.center, width: w, height: h);
    canvas.drawImageRect(image, Offset.zero & imageSize, dst, _paint(null));
  }

  /// Size a batch-edited photo is saved at: [ratio]'s centre crop of
  /// [image], long side at most [batchLongSide].
  static Size batchSize(Size image, PhotoRatio ratio) {
    final aspect = ratio.aspect;
    final crop = aspect == null
        ? image
        : coverSource(image, Size(aspect, 1)).size;
    final scale = math.min(1.0, batchLongSide / crop.longestSide);
    return Size(
      (crop.width * scale).roundToDouble(),
      (crop.height * scale).roundToDouble(),
    );
  }

  /// Batch edit: [image] cropped to [size]'s shape with [matrix] applied.
  static void paintBatch(
    Canvas canvas,
    Size size,
    ui.Image image, {
    List<double>? matrix,
  }) {
    paintCover(canvas, image, Offset.zero & size, matrix: matrix);
  }

  /// Runs [paint] onto a new picture of [size].
  static Future<ui.Image> record(Size size, void Function(Canvas) paint) {
    final recorder = ui.PictureRecorder();
    final canvas = Canvas(recorder, Offset.zero & size);
    paint(canvas);
    final picture = recorder.endRecording();
    final out = picture.toImage(size.width.round(), size.height.round());
    picture.dispose();
    return out;
  }

  /// JPEG bytes of [image] (encoded off the UI thread).
  static Future<Uint8List> encodeJpeg(ui.Image image, {int quality = 92}) async {
    final data = await image.toByteData(format: ui.ImageByteFormat.rawRgba);
    if (data == null) throw StateError('photo_encode_failed');
    return compute(_encodeJpeg, (
      width: image.width,
      height: image.height,
      rgba: data.buffer.asUint8List(data.offsetInBytes, data.lengthInBytes),
      quality: quality,
    ));
  }
}

Uint8List _encodeJpeg(
  ({int width, int height, Uint8List rgba, int quality}) job,
) {
  final picture = img.Image.fromBytes(
    width: job.width,
    height: job.height,
    bytes: job.rgba.buffer,
    numChannels: 4,
  );
  return img.encodeJpg(picture, quality: job.quality);
}

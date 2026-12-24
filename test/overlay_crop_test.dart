import 'dart:typed_data';
import 'dart:ui' as ui;

import 'package:aveditor/models/text_overlay.dart';
import 'package:aveditor/services/overlay_raster_service.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  group('paintedPixelBounds', () {
    test('null when every pixel is clear', () {
      expect(paintedPixelBounds(Uint32List(20), width: 5, height: 4), isNull);
    });

    test('wraps the painted pixels with one pixel of margin', () {
      const w = 10, h = 8;
      final px = Uint32List(w * h);
      px[3 * w + 4] = 0xFF000000; // (4, 3)
      px[5 * w + 6] = 0x01000000; // (6, 5), barely visible
      expect(
        paintedPixelBounds(px, width: w, height: h),
        const ui.Rect.fromLTRB(3, 2, 8, 7),
      );
    });

    test('margin stops at the frame edges', () {
      const w = 4, h = 3;
      final px = Uint32List(w * h)..fillRange(0, w * h, 0xFFFFFFFF);
      expect(
        paintedPixelBounds(px, width: w, height: h),
        const ui.Rect.fromLTRB(0, 0, 4, 3),
      );
    });
  });

  test('a caption PNG is cut to its text and placed where it was', () async {
    const service = OverlayRasterService();
    final overlay = TextOverlay(
      text: '자막 한 줄',
      start: Duration.zero,
      end: const Duration(seconds: 2),
      fontSize: 64,
      color: Colors.white,
      offset: const Offset(0, 0.6),
    );
    const width = 360, height = 640;
    final cut = await service.renderCroppedPng(
      overlay,
      width: width,
      height: height,
    );
    final full = await service.renderToPng(
      overlay,
      width: width,
      height: height,
    );

    // Much smaller than the frame, inside it, in the lower part.
    expect(cut.rect.width * cut.rect.height, lessThan(width * height / 4));
    expect(cut.rect.left, greaterThanOrEqualTo(0));
    expect(cut.rect.right, lessThanOrEqualTo(width));
    expect(cut.rect.bottom, lessThanOrEqualTo(height));
    expect(cut.rect.top, greaterThan(height / 2));

    // Same pixels as the full-frame render at that spot.
    Future<Uint32List> pixels(Uint8List png) async {
      final codec = await ui.instantiateImageCodec(png);
      final image = (await codec.getNextFrame()).image;
      final data = await image.toByteData(format: ui.ImageByteFormat.rawRgba);
      return data!.buffer.asUint32List();
    }

    final cutPx = await pixels(cut.png);
    final fullPx = await pixels(full);
    final cw = cut.rect.width.round();
    final ch = cut.rect.height.round();
    var painted = 0;
    for (var y = 0; y < ch; y++) {
      for (var x = 0; x < cw; x++) {
        final a = cutPx[y * cw + x];
        final b =
            fullPx[(y + cut.rect.top.round()) * width + x + cut.rect.left.round()];
        expect(a, b, reason: 'pixel ($x, $y)');
        if (a != 0) painted++;
      }
    }
    expect(painted, greaterThan(0));
    // Nothing painted outside the cut.
    var outside = 0;
    for (var y = 0; y < height; y++) {
      for (var x = 0; x < width; x++) {
        if (cut.rect.contains(Offset(x + 0.5, y + 0.5))) continue;
        if (fullPx[y * width + x] != 0) outside++;
      }
    }
    expect(outside, 0);
  });
}

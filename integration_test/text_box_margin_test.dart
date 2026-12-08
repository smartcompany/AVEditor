import 'dart:ui' as ui;

import 'package:aveditor/models/text_overlay.dart';
import 'package:aveditor/models/text_overlay_style.dart';
import 'package:aveditor/widgets/overlay_fonts.dart';
import 'package:aveditor/widgets/overlay_geometry.dart';
import 'package:aveditor/widgets/overlay_ink_metrics.dart';
import 'package:aveditor/widgets/overlay_text_layout.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

import 'support/harness.dart';

/// E8: a box-style text background leaves the same margin above and below
/// the letters, whatever the font (ink is measured, not font metrics).
/// Awaits [future] while frames keep coming (image readback needs them).
Future<T> pumpFor<T>(WidgetTester tester, Future<T> future) async {
  var done = false;
  late T value;
  future.then((v) {
    value = v;
    done = true;
  });
  while (!done) {
    await tester.pump(const Duration(milliseconds: 16));
  }
  return value;
}

void main() {
  initBinding();

  testWidgets('E8 box background margins are even across fonts', (
    tester,
  ) async {
    const size = 600.0;
    const bg = Color(0xFF2050FF);
    final results = <String, (int, int)>{};
    for (final font in ['overlay', 'jua', 'doHyeon', 'gaegu', 'blackHanSans']) {
      await pumpFor(tester, OverlayFonts.ensureLoaded(font));
      await pumpFor(
        tester,
        OverlayInkMetrics.ensure(overlayInkProbeStyle(font)),
      );
      debugPrint(
        '[E8] $font ink=${OverlayInkMetrics.of(overlayInkProbeStyle(font))?.hangul?.top}',
      );
      final overlay = TextOverlay(
        text: '가나다라',
        start: Duration.zero,
        end: const Duration(seconds: 3),
        fontSize: 120,
        color: bg,
        style: TextOverlayStyle.box,
        fontFamily: font,
      );
      final recorder = ui.PictureRecorder();
      paintOverlayTextLayer(
        canvas: Canvas(recorder),
        overlay: overlay,
        box: const OverlayBox(
          width: size,
          height: 300,
          fontSize: 120,
          offset: Offset.zero,
        ),
        frameWidth: size,
        frameHeight: 300,
      );
      final data = await pumpFor(tester, () async {
        final image = await recorder.endRecording().toImage(600, 300);
        return image.toByteData(format: ui.ImageByteFormat.rawRgba);
      }());
      int? bgTop, bgBottom, inkTop, inkBottom;
      for (var y = 0; y < 300; y++) {
        var bgRow = false;
        var inkRow = false;
        for (var x = 0; x < 600; x++) {
          final i = (y * 600 + x) * 4;
          final a = data!.getUint8(i + 3);
          if (a < 200) continue;
          final r = data.getUint8(i), g = data.getUint8(i + 1);
          final b = data.getUint8(i + 2);
          final dist = (r - 0x20).abs() + (g - 0x50).abs() + (b - 0xFF).abs();
          if (dist < 40) {
            bgRow = true;
          } else if (dist > 80) {
            inkRow = true;
          }
        }
        if (bgRow) {
          bgTop ??= y;
          bgBottom = y;
        }
        if (inkRow) {
          inkTop ??= y;
          inkBottom = y;
        }
      }
      debugPrint('[E8] rows bg=$bgTop..$bgBottom ink=$inkTop..$inkBottom');
      if (inkTop == null || bgTop == null) continue;
      final top = inkTop - bgTop;
      final bottom = bgBottom! - inkBottom!;
      results[font] = (top, bottom);
      debugPrint(
        '[E8] $font bg=$bgTop..$bgBottom ink=$inkTop..$inkBottom '
        'top=$top bottom=$bottom',
      );
    }
    for (final e in results.entries) {
      final (top, bottom) = e.value;
      // Within 6% of the font size (120px → 7px).
      expect((top - bottom).abs(), lessThanOrEqualTo(7), reason: e.key);
    }
  });
}

import 'dart:typed_data';

import 'package:aveditor/models/canvas_ratio.dart';
import 'package:aveditor/services/export_service.dart';
import 'package:aveditor/services/native_video_engine.dart';
import 'package:aveditor/widgets/video_preview.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:image/image.dart' as img;

import 'support/fixtures.dart';
import 'support/harness.dart';

/// TEST_CASES.md FR6–FR8: a wide recording that was turned upright halfway,
/// shown in a 9:16 frame. Preview and export must show the same picture.
void main() {
  initBinding();
  late Fixtures fixtures;

  setUpAll(() async {
    await ensureFirebase();
    fixtures = await Fixtures.create();
  });

  testWidgets('FR6-FR8 a turned clip fills the chosen ratio', (tester) async {
    final wide = await fixtures.topRedBottomBlueVideo(
      'turned_halfway.mp4',
      width: 1280,
      height: 720,
    );
    final id = await openEditor(tester, [wide]);
    await panPlayheadTo(tester, 1000);
    await splitAtPlayhead(tester);
    await panPlayheadTo(tester, 2000);
    await splitAtPlayhead(tester);
    expect(timelineSegments(tester), hasLength(3));

    // The part filmed upright, turned on the crop page.
    await selectClipAt(tester, 1500);
    await _openCropPage(tester);
    await tester.tap(find.byKey(const Key('clip-frame-turn')));
    await settle(tester, const Duration(milliseconds: 400));
    await screenshot(tester, 'FR6_crop_page');
    await _closeCropPage(tester);
    await waitForNativePreview(tester);

    // Original: the frame stays wide, bars at the sides of the turned clip.
    expect(nativePreviewAspect(), closeTo(16 / 9, aspectTolerance));
    await _deselect(tester);
    var seen = await _preview(tester, 'FR6_original');
    expect(seen.left, 'black');
    expect(seen.right, 'black');

    // 9:16: nothing but the clip.
    await _choose(tester, CanvasRatio.vertical);
    expect(nativePreviewAspect(), closeTo(9 / 16, aspectTolerance));
    expect(editorCanvasAspect(tester), closeTo(9 / 16, aspectTolerance));
    expect(
      NativeVideoEngine.instance.sourceAspect,
      closeTo(16 / 9, aspectTolerance),
    );
    expect(timelinePlayhead(tester).inMilliseconds, closeTo(1500, 60));
    seen = await _preview(tester, 'FR6_vertical_turned');
    expect(seen.toString(), 'blue red | blue red');

    // The wide part keeps its bars above and below.
    await panPlayheadTo(tester, 500);
    seen = await _preview(tester, 'FR6_vertical_wide');
    expect(seen.above, 'black');
    expect(seen.below, 'black');

    // ...until it is cropped to 9:16.
    await selectClipAt(tester, 500);
    await _openCropPage(tester);
    await tester.tap(find.byKey(const ValueKey('clip-frame-vertical')));
    await settle(tester, const Duration(milliseconds: 400));
    await _closeCropPage(tester);
    await waitForNativePreview(tester);
    await _deselect(tester);
    seen = await _preview(tester, 'FR7_vertical_cropped');
    expect(seen.above, 'red');
    expect(seen.below, 'blue');

    // The export shows the same.
    await settle(tester, const Duration(seconds: 1));
    final out = await const ExportService().exportToFile(await loadSaved(id));
    final turned = await fixtures.frameAt(
      out,
      const Duration(milliseconds: 1500),
    );
    reportFrame('FR8_export_turned', turned);
    expect(_Seen.of(turned).toString(), 'blue red | blue red');
    final cropped = await fixtures.frameAt(
      out,
      const Duration(milliseconds: 500),
    );
    reportFrame('FR8_export_cropped', cropped);
    expect(_Seen.of(cropped).above, 'red');
    expect(_Seen.of(cropped).below, 'blue');

    // Undoing takes the ratio back, and so does Original.
    await _choose(tester, CanvasRatio.square);
    expect(nativePreviewAspect(), closeTo(1, aspectTolerance));
    await undo(tester);
    await waitForNativePreview(tester);
    expect(nativePreviewAspect(), closeTo(9 / 16, aspectTolerance));
    await _choose(tester, CanvasRatio.original);
    expect(nativePreviewAspect(), closeTo(16 / 9, aspectTolerance));
    expect(editorCanvasAspect(tester), closeTo(16 / 9, aspectTolerance));

    // Changing it while playing keeps playing.
    await NativeVideoEngine.instance.preroll(Duration.zero);
    await NativeVideoEngine.instance.play();
    await settle(tester, const Duration(milliseconds: 300));
    await _choose(tester, CanvasRatio.vertical);
    await waitForNativePreview(tester);
    expect(nativePreviewAspect(), closeTo(9 / 16, aspectTolerance));
    expect(NativeVideoEngine.instance.hasFrame, isTrue);
  });
}

Future<void> _choose(WidgetTester tester, CanvasRatio ratio) async {
  await chooseCanvasRatio(tester, ratio);
  await waitForNativePreview(tester);
  await tapIcon(tester, Icons.close);
}

Future<void> _openCropPage(WidgetTester tester) async {
  await tester.tap(find.text(l10n(tester).editorToolFrame).last);
  await pumpUntil(
    tester,
    () => find.byKey(const Key('clip-frame-crop')).evaluate().isNotEmpty,
    reason: 'crop page',
  );
  await settle(tester, const Duration(milliseconds: 400));
}

Future<void> _closeCropPage(WidgetTester tester) async {
  await tester.tap(find.byKey(const Key('clip-frame-done')));
  await settle(tester, const Duration(seconds: 1));
}

/// Taps the empty lane, so that no bar covers the picture.
Future<void> _deselect(WidgetTester tester) async {
  final surface = trackSurface(tester);
  await tapAt(tester, Offset(surface.center.dx, surface.top + 110));
}

Future<_Seen> _preview(WidgetTester tester, String name) async {
  final box = tester.getRect(find.byType(VideoPreviewWithOverlays));
  final view = tester.view.physicalSize / tester.view.devicePixelRatio;
  final png = await screenshotBytes(tester, name);
  return _Seen.of(png!, box: box, view: view);
}

/// Colours near the edges of a frame, or of [box] on a screenshot of [view].
class _Seen {
  const _Seen(this.left, this.right, this.above, this.below, this._corners);

  factory _Seen.of(Uint8List png, {Rect? box, Size? view}) {
    // Simulator screenshots have 16 bits a channel.
    final picture = img.decodePng(png)!.convert(format: img.Format.uint8);
    final scale = view == null ? 1.0 : picture.width / view.width;
    final frame =
        box ??
        Rect.fromLTWH(
          0,
          0,
          picture.width.toDouble(),
          picture.height.toDouble(),
        );
    String at(double x, double y) {
      final pixel = picture.getPixel(
        ((frame.left + frame.width * x) * scale).round(),
        ((frame.top + frame.height * y) * scale).round(),
      );
      if (pixel.r > 150 && pixel.b < 100) return 'red';
      if (pixel.b > 150 && pixel.r < 100) return 'blue';
      if (pixel.r < 40 && pixel.g < 40 && pixel.b < 40) return 'black';
      return '${pixel.r},${pixel.g},${pixel.b}';
    }

    return _Seen(
      at(.03, .5),
      at(.97, .5),
      at(.4, .27),
      at(.4, .73),
      '${at(.03, .25)} ${at(.97, .25)} | ${at(.03, .8)} ${at(.97, .8)}',
    );
  }

  final String left;
  final String right;
  final String above;
  final String below;
  final String _corners;

  @override
  String toString() => _corners;
}

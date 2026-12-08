import 'dart:ui' as ui;

import 'package:aveditor/services/native_video_engine.dart';
import 'package:aveditor/services/video_filmstrip_cache.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:image/image.dart' as img;

import 'support/fixtures.dart';
import 'support/harness.dart';

/// FS1–FS3: one native decoder session returns every filmstrip tile.
void main() {
  initBinding();

  (int, int, int) colorAt(Uint8List jpeg, double fx, double fy) {
    final image = img.decodeJpg(jpeg)!;
    final px = image.getPixel(
      (image.width * fx).toInt(),
      (image.height * fy).toInt(),
    );
    return (px.r.toInt(), px.g.toInt(), px.b.toInt());
  }

  Future<(int, int)> sizeOf(Uint8List jpeg) async {
    final codec = await ui.instantiateImageCodec(jpeg);
    final frame = await codec.getNextFrame();
    return (frame.image.width, frame.image.height);
  }

  testWidgets('FS1 exact batch returns the right frame for each time', (
    tester,
  ) async {
    final fixtures = await Fixtures.create();
    final video = await fixtures.twoToneVideo(
      'fs_red_blue.mp4',
      first: 'red',
      second: 'blue',
      width: 1280,
      height: 720,
    );
    final watch = Stopwatch()..start();
    final frames = await tester.runAsync(
      () => NativeVideoEngine.instance.grabFrames(
        video,
        const [3500, 500, 3000, 1000],
        maxHeight: 160,
        exact: true,
      ),
    );
    debugPrint('[FS1] ${watch.elapsedMilliseconds}ms');
    expect(frames, isNotNull);
    expect(frames!.every((f) => f != null), isTrue);
    final colors = [for (final f in frames) colorAt(f!, 0.5, 0.5)];
    debugPrint('[FS1] colors=$colors');
    bool isRed((int, int, int) c) => c.$1 > 180 && c.$3 < 80;
    bool isBlue((int, int, int) c) => c.$3 > 180 && c.$1 < 80;
    expect(isBlue(colors[0]), isTrue, reason: '3500ms is blue');
    expect(isRed(colors[1]), isTrue, reason: '500ms is red');
    expect(isBlue(colors[2]), isTrue, reason: '3000ms is blue');
    expect(isRed(colors[3]), isTrue, reason: '1000ms is red');
    final (w, h) = (await tester.runAsync(() => sizeOf(frames[0]!)))!;
    expect(h, inInclusiveRange(150, 170));
    expect(w / h, closeTo(16 / 9, 0.1));
  });

  testWidgets('FS2 keyframe batch snaps to keyframes and keeps rotation', (
    tester,
  ) async {
    final fixtures = await Fixtures.create();
    final video = await fixtures.rotatedPortraitVideo();
    final frames = await tester.runAsync(
      () => NativeVideoEngine.instance.grabFrames(video, const [
        200,
        1200,
        2400,
      ], maxHeight: 160),
    );
    expect(frames, isNotNull);
    expect(frames!.every((f) => f != null), isTrue);
    final (w, h) = (await tester.runAsync(() => sizeOf(frames[0]!)))!;
    debugPrint('[FS2] tile ${w}x$h');
    expect(h, greaterThan(w), reason: 'portrait display orientation');
  });

  testWidgets('FS3 filmstrip cache fills all tiles via the batch', (
    tester,
  ) async {
    final fixtures = await Fixtures.create();
    final video = await fixtures.shortsVideo();
    VideoFilmstripCache.instance.clear();
    final seen = <int>[];
    final out = await tester.runAsync(
      () => VideoFilmstripCache.instance.loadTimes(
        video: video,
        timesMs: const [
          150,
          450,
          750,
          1050,
          1350,
          1650,
          1950,
          2250,
          2550,
          2850,
        ],
        maxHeight: VideoFilmstripCache.stripMaxHeight,
        quality: VideoFilmstripCache.stripQuality,
        onFrame: (i, _) => seen.add(i),
      ),
    );
    expect(out!.every((f) => f != null), isTrue);
    expect(seen.toSet().length, 10);
  });
}

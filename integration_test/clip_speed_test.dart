import 'package:aveditor/models/clip_segment.dart';
import 'package:aveditor/services/export_service.dart';
import 'package:aveditor/services/media_pick_batch.dart';
import 'package:aveditor/services/native_video_engine.dart';
import 'package:aveditor/services/video_probe_service.dart';
import 'package:aveditor/utils/clip_segment_ops.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

import 'support/fixtures.dart';
import 'support/harness.dart';

/// TEST_CASES.md — V1 (export), V2 (mixed speeds), V3 (editor).
void main() {
  initBinding();
  late Fixtures fixtures;

  setUpAll(() async {
    await ensureFirebase();
    fixtures = await Fixtures.create();
  });

  Future<String> redGreen() => fixtures.twoToneVideo(
    'speed_red_green.mp4',
    first: 'red',
    second: 'lime',
    width: 720,
    height: 1280,
  );
  Future<String> blueYellow() => fixtures.twoToneVideo(
    'speed_blue_yellow.mp4',
    first: 'blue',
    second: 'yellow',
    width: 720,
    height: 1280,
  );

  Future<void> expectColor(
    String video,
    int atMs,
    (bool, bool, bool) rgb,
  ) async {
    final (r, g, b) = Fixtures.colorAt(
      await fixtures.frameAt(video, Duration(milliseconds: atMs)),
      0.5,
      0.5,
    );
    expect(
      (r > 128, g > 128, b > 128),
      rgb,
      reason: 'colour at $atMs ms: $r,$g,$b',
    );
  }

  const red = (true, false, false);
  const green = (false, true, false);
  const blue = (false, false, true);
  const yellow = (true, true, false);

  Future<void> expectLength(String video, int ms) async {
    final duration = await const VideoProbeService().readDuration(video);
    expect(duration!.inMilliseconds, closeTo(ms, 70));
  }

  testWidgets('V1 each speed exports its length, picture, sound and pitch', (
    tester,
  ) async {
    final id = await storage.createFromImports(
      MediaPickBatch.paths([await redGreen()]),
    );
    final project = await loadSaved(id);
    final sourceMs = project.segments.single.sourceDuration.inMilliseconds;
    for (final speed in kClipSpeeds) {
      final out = await const ExportService().exportToFile(
        project.copyWith(
          segments: [project.segments.single.copyWith(speed: speed)],
        ),
      );
      final ms = (sourceMs / speed).round();
      await expectLength(out, ms);
      // The file turns green at 2 s.
      final turn = (2000 / speed).round();
      await expectColor(out, turn - 150, red);
      await expectColor(out, turn + 150, green);
      final near = await fixtures.meanVolume(
        out,
        start: Duration(milliseconds: ms - 500),
        length: const Duration(milliseconds: 400),
        aroundHz: 440,
      );
      expect(near, greaterThan(-35), reason: '$speed sound at the end');
      if (speed == 1) continue;
      final shifted = await fixtures.meanVolume(
        out,
        start: const Duration(milliseconds: 200),
        length: Duration(milliseconds: ms - 400),
        aroundHz: (440 * speed).round(),
      );
      debugPrint('[it] speed $speed 440Hz $near dB, shifted $shifted dB');
      expect(shifted, lessThan(near - 10), reason: '$speed keeps the pitch');
    }
  });

  testWidgets('V2 fast, normal and slow clips with a transition', (
    tester,
  ) async {
    final id = await storage.createFromImports(
      MediaPickBatch.paths([await redGreen(), await blueYellow()]),
    );
    final project = await loadSaved(id);
    final [a, b] = project.segments;
    // Red-green 0–2 s (2x), blue-yellow 2–6 s, red-green again 6–14 s (0.5x).
    final mixed = project.copyWith(
      segments: [
        a.copyWith(
          speed: 2,
          transitionId: 'fade',
          transitionDuration: const Duration(seconds: 1),
        ),
        b,
        ClipSegment(mediaId: a.mediaId, start: a.start, end: a.end, speed: 0.5),
      ],
    );
    final total = exportTimelineDuration(mixed.segments).inMilliseconds;
    final out = await const ExportService().exportToFile(mixed);
    await expectLength(out, total);
    await expectColor(out, 700, red);
    await expectColor(out, 1300, green);
    await expectColor(out, 3500, blue);
    await expectColor(out, 4400, yellow);
    await expectColor(out, 9500, red);
    await expectColor(out, 10500, green);
    for (final start in [200, 3000, 7000, 12500]) {
      final level = await fixtures.meanVolume(
        out,
        start: Duration(milliseconds: start),
        length: const Duration(seconds: 1),
      );
      expect(level, greaterThan(-35), reason: 'sound at $start ms');
    }
  });

  testWidgets('V3 speed button: bar, 2x, undo, preview follows', (
    tester,
  ) async {
    final id = await openEditor(tester, [await redGreen()]);
    expect(find.byKey(const ValueKey('editor-tool-speed')), findsNothing);
    await selectClipAt(tester, 500);
    await tester.tap(find.byKey(const ValueKey('editor-tool-speed')));
    await settle(tester, const Duration(milliseconds: 600));
    await screenshot(tester, 'V3_speed_bar');
    await tester.tap(find.byKey(const ValueKey('clip-speed-2x')));
    await settle(tester, const Duration(seconds: 1));
    await waitForNativePreview(tester);
    expect(timelineSegments(tester).single.speed, 2);
    expect(
      timelineSegments(tester).single.duration.inMilliseconds,
      closeTo(2000, 40),
    );
    expect(
      NativeVideoEngine.instance.duration.inMilliseconds,
      closeTo(2000, 70),
    );
    await panPlayheadTo(tester, 1500);
    await screenshot(tester, 'V3_2x_at_1500_green');
    await tester.tap(find.byKey(const ValueKey('clip-speed-close')));
    await settle(tester, const Duration(milliseconds: 500));

    await undo(tester);
    expect(timelineSegments(tester).single.speed, 1);
    await redo(tester);
    expect(timelineSegments(tester).single.speed, 2);
    await settle(tester, const Duration(seconds: 2));
    expect((await loadSaved(id)).segments.single.speed, 2);
  });
}

import 'package:aveditor/models/canvas_ratio.dart';
import 'package:aveditor/services/export_service.dart';
import 'package:aveditor/services/media_pick_batch.dart';
import 'package:aveditor/services/video_probe_service.dart';
import 'package:aveditor/utils/clip_segment_ops.dart';
import 'package:flutter_test/flutter_test.dart';

import 'support/fixtures.dart';
import 'support/harness.dart';

/// TEST_CASES.md — B2 (export frame per canvas ratio), B6 (export length).
void main() {
  initBinding();
  late Fixtures fixtures;

  setUpAll(() async {
    await ensureFirebase();
    fixtures = await Fixtures.create();
  });

  testWidgets('B2/B6 every canvas ratio exports that frame and full length', (
    tester,
  ) async {
    final id = await storage.createFromImports(
      MediaPickBatch.paths([
        await fixtures.landscapePhoto(),
        await fixtures.shortsVideo(),
      ]),
    );
    final project = await loadSaved(id);
    const landscape = 1200 / 900;
    const probe = VideoProbeService();
    final expectedMs = exportTimelineDuration(project.segments).inMilliseconds;

    for (final ratio in CanvasRatio.values) {
      final out = await const ExportService().exportToFile(
        project.copyWith(canvas: ratio),
      );
      final size = await probe.readFrameSize(out);
      expect(
        size.width / size.height,
        closeTo(ratio.frameAspect(landscape), aspectTolerance),
        reason: '${ratio.name} ${size.width}x${size.height}',
      );
      expect(
        size.width.isEven && size.height.isEven,
        isTrue,
        reason: '${ratio.name} odd size ${size.width}x${size.height}',
      );
      final duration = await probe.readDuration(out);
      expect(duration, isNotNull);
      // ±1 frame at 30 fps, plus encoder padding.
      expect(
        duration!.inMilliseconds,
        closeTo(expectedMs, 70),
        reason: '${ratio.name} length',
      );
    }
  });

  // A photo-only project failed with "No video track" (1.0.11 user log,
  // 2026-12-20): the first photo was sent as the source video.
  testWidgets('B7 photo-only project exports full length', (tester) async {
    final id = await storage.createFromImports(
      MediaPickBatch.paths([
        await fixtures.landscapePhoto(),
        await fixtures.portraitPhoto(),
      ]),
    );
    final project = await loadSaved(id);
    expect(project.mediaAssets.every((a) => !a.isVideo), isTrue);
    final expectedMs = exportTimelineDuration(project.segments).inMilliseconds;

    final out = await const ExportService().exportToFile(project);
    const probe = VideoProbeService();
    final size = await probe.readFrameSize(out);
    expect(size.width > 0 && size.height > 0, isTrue);
    final duration = await probe.readDuration(out);
    expect(duration, isNotNull);
    expect(duration!.inMilliseconds, closeTo(expectedMs, 70));
  });

  // One untouched photo was copied as if it were a video and failed at once
  // (1.0.15 user log, 2026-12-24).
  testWidgets('B8 a single untouched photo exports', (tester) async {
    final id = await storage.createFromImports(
      MediaPickBatch.paths([await fixtures.portraitPhoto()]),
    );
    final project = await loadSaved(id);
    final expectedMs = exportTimelineDuration(project.segments).inMilliseconds;

    final out = await const ExportService().exportToFile(project);
    const probe = VideoProbeService();
    final size = await probe.readFrameSize(out);
    expect(size.height, greaterThan(size.width));
    final duration = await probe.readDuration(out);
    expect(duration!.inMilliseconds, closeTo(expectedMs, 70));
  });
}

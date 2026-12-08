import 'package:aveditor/services/export_service.dart';
import 'package:aveditor/utils/clip_segment_ops.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:image/image.dart' as img;

import 'support/fixtures.dart';
import 'support/harness.dart';

/// B10 (phone only): export the user's own project read-only and check that
/// frame 0 has the same colours as the frames right after it. Galaxy A30
/// encoded frame 0 as raw YUV-in-RGB (green sky).
///
/// Run on the phone with
///   `--dart-define=B10_PROJECT=project-id`
void main() {
  initBinding();
  const projectId = String.fromEnvironment('B10_PROJECT');

  testWidgets('B10 user project export frame 0 colours match frame 3', (
    tester,
  ) async {
    if (projectId.isEmpty) {
      markTestSkipped('B10_PROJECT not set');
      return;
    }
    await ensureFirebase();
    final fixtures = await Fixtures.create();
    final project = await loadSaved(projectId);
    final out = (await tester.runAsync(
      () => const ExportService().exportToFile(project),
    ))!;
    Future<(double, double, double)> meanAt(Duration at) async {
      final png = (await tester.runAsync(() => fixtures.frameAt(out, at)))!;
      final image = img.decodePng(png)!;
      var r = 0.0, g = 0.0, b = 0.0;
      for (final p in image) {
        r += p.r;
        g += p.g;
        b += p.b;
      }
      final n = image.width * image.height;
      return (r / n, g / n, b / n);
    }

    final f0 = await meanAt(Duration.zero);
    final f3 = await meanAt(const Duration(milliseconds: 100));
    debugPrint('[B10] out=$out frame0=$f0 frame3=$f3');
    final diff =
        (f0.$1 - f3.$1).abs() + (f0.$2 - f3.$2).abs() + (f0.$3 - f3.$3).abs();
    debugPrint('[B10] colour diff=$diff');
    expect(diff, lessThan(20), reason: 'frame 0 colours like frame 3');

    // Nothing may be dropped to get there: every frame from 0 is present.
    final (frames, firstPts) = (await tester.runAsync(
      () => fixtures.videoFrameStats(out),
    ))!;
    final expected =
        exportTimelineDuration(project.segments).inMilliseconds * 30 / 1000;
    debugPrint('[B10] frames=$frames expected≈$expected firstPts=$firstPts');
    expect(firstPts, lessThan(0.02));
    expect((frames - expected).abs(), lessThan(8), reason: 'no lost frames');
  });
}

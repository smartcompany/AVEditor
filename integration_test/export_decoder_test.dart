import 'package:aveditor/services/export_service.dart';
import 'package:aveditor/services/media_pick_batch.dart';
import 'package:aveditor/services/native_video_engine.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter_test/flutter_test.dart';

import 'support/fixtures.dart';
import 'support/harness.dart';

/// B9: exporting while the editor preview engine is live (it holds hardware
/// decoders) must still encode the picture — not overlays on black — and the
/// preview must work again afterwards.
void main() {
  initBinding();

  testWidgets('B9 export with a live preview engine keeps the picture', (
    tester,
  ) async {
    await ensureFirebase();
    final fixtures = await Fixtures.create();
    final red = await fixtures.solidVideo(
      'b9_red.mp4',
      color: 'red',
      width: 720,
      height: 1280,
    );
    final id = await storage.createFromImports(MediaPickBatch.paths([red]));
    final project = await loadSaved(id);
    final engine = NativeVideoEngine.instance;

    final texture = await tester.runAsync(
      () => engine.prepareTimeline(
        sourcePath: project.sourcePath,
        segments: project.segments,
        project: project,
      ),
    );
    expect(texture, isNotNull, reason: 'preview engine is live');

    final out = (await tester.runAsync(
      () => const ExportService().exportToFile(project),
    ))!;
    final frame = (await tester.runAsync(
      () => fixtures.frameAt(out, const Duration(milliseconds: 1500)),
    ))!;
    final (r, g, b) = Fixtures.colorAt(frame, 0.5, 0.5);
    debugPrint('[B9] export centre rgb=($r,$g,$b)');
    expect(
      r > 180 && g < 80 && b < 80,
      isTrue,
      reason: 'red picture, not black',
    );

    // Frame 0 must be the picture too (it used to sample an empty texture).
    final first = (await tester.runAsync(
      () => fixtures.frameAt(out, Duration.zero),
    ))!;
    final (r0, g0, b0) = Fixtures.colorAt(first, 0.5, 0.5);
    debugPrint('[B9] export frame0 rgb=($r0,$g0,$b0)');
    expect(r0 > 180 && g0 < 80 && b0 < 80, isTrue, reason: 'frame 0 is red');

    // Preview reopens its decoders after the export.
    await tester.runAsync(() async {
      await engine.seek(const Duration(milliseconds: 1000));
      await engine.play();
      await Future<void>.delayed(const Duration(milliseconds: 800));
      await engine.pause();
    });
    final pos = engine.position;
    debugPrint('[B9] preview position after export=$pos');
    expect(pos, greaterThan(const Duration(milliseconds: 1000)));
    await tester.runAsync(() => engine.dispose());
  });
}

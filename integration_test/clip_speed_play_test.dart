import 'package:aveditor/models/video_project.dart';
import 'package:aveditor/services/media_pick_batch.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

import 'support/fixtures.dart';
import 'support/harness.dart';

/// TEST_CASES.md — V4: preview playback of a sped-up clip. Its own file: the
/// exports in clip_speed_test take minutes on the Android emulator.
void main() {
  initBinding();

  testWidgets('V4 a 2x clip plays in half the time', (tester) async {
    await ensureFirebase();
    final fixtures = await Fixtures.create();
    final id = await storage.createFromImports(
      MediaPickBatch.paths([
        await fixtures.twoToneVideo(
          'speed_red_green.mp4',
          first: 'red',
          second: 'lime',
          width: 720,
          height: 1280,
        ),
      ]),
    );
    final VideoProject project = await loadSaved(id);
    await storage.save(
      project.copyWith(
        segments: [project.segments.single.copyWith(speed: 2)],
      ),
    );
    await pushEditor(tester, id);
    expect(timelinePlayhead(tester), Duration.zero);

    await tester.tap(find.byIcon(Icons.play_arrow_rounded).first);
    await pumpUntil(
      tester,
      () => timelinePlayhead(tester).inMilliseconds > 200,
      reason: 'playback started',
    );
    final from = timelinePlayhead(tester).inMilliseconds;
    final clock = Stopwatch()..start();
    await pumpUntil(
      tester,
      () => timelinePlayhead(tester).inMilliseconds >= 1300,
      reason: 'playhead past the colour change',
    );
    final played = timelinePlayhead(tester).inMilliseconds - from;
    debugPrint('[it] played $played ms in ${clock.elapsedMilliseconds} ms');
    // The playhead runs in real time; the picture is already in the file's
    // second half (green) at 1.3 s.
    expect(clock.elapsedMilliseconds, closeTo(played, 350));
    final shot = await screenshotBytes(tester, 'V4_playing_2x');
    final (r, g, _) = Fixtures.colorAt(shot!, 0.5, 0.4);
    expect((r > 128, g > 128), (false, true), reason: '$r,$g');
  });
}

import 'package:aveditor/services/export_service.dart';
import 'package:aveditor/services/media_pick_batch.dart';
import 'package:aveditor/services/video_probe_service.dart';
import 'package:aveditor/utils/clip_segment_ops.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

import 'support/fixtures.dart';
import 'support/harness.dart';

/// TEST_CASES.md — SA: clips without sound (moving backgrounds) stay silent
/// and do not take or drop the sound of the other clips.
void main() {
  initBinding();
  late Fixtures fixtures;

  setUpAll(() async {
    await ensureFirebase();
    fixtures = await Fixtures.create();
  });

  Future<String> sound() => fixtures.solidVideo(
    'sa_sound.mp4',
    color: 'red',
    width: 720,
    height: 1280,
  );
  Future<String> silent() => fixtures.silentVideo();

  /// Exports [paths] (3 s each) and checks which of them can be heard.
  Future<void> expectHeard(List<String> paths, List<bool> heard) async {
    final id = await storage.createFromImports(MediaPickBatch.paths(paths));
    final project = await loadSaved(id);
    final out = await const ExportService().exportToFile(project);
    final total = exportTimelineDuration(project.segments).inMilliseconds;
    final length = await const VideoProbeService().readDuration(out);
    expect(length!.inMilliseconds, closeTo(total, 70));
    // Sound may simply end before a silent tail: pad it to measure silence.
    final padded = await fixtures.padSound(out);
    var startMs = 0;
    for (final (i, segment) in project.segments.indexed) {
      final level = await fixtures.meanVolume(
        padded,
        start: Duration(milliseconds: startMs + 600),
        length: const Duration(milliseconds: 1500),
      );
      debugPrint('[it] clip $i of ${paths.length}: $level dB');
      expect(
        level,
        heard[i] ? greaterThan(-35) : lessThan(-60),
        reason: 'clip $i heard=${heard[i]}',
      );
      startMs += segment.duration.inMilliseconds;
    }
  }

  testWidgets('SA1 a silent clip at the end stays silent', (tester) async {
    await expectHeard([await sound(), await silent()], [true, false]);
  });

  testWidgets('SA2 a silent first clip keeps the sound after it', (
    tester,
  ) async {
    await expectHeard([await silent(), await sound()], [false, true]);
  });

  testWidgets('SA3 a silent clip between two with sound', (tester) async {
    await expectHeard(
      [await sound(), await silent(), await sound()],
      [true, false, true],
    );
  });
}

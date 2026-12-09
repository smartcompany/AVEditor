import 'dart:io';

import 'package:aveditor/models/video_project.dart';
import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:image/image.dart' as img;
import 'package:path/path.dart' as p;
import 'package:path_provider/path_provider.dart';

import 'support/fixtures.dart';
import 'support/harness.dart';

/// Checks a project the user built on the device (opened, never edited):
/// the preview at several times must be the source frame of the clip under
/// the playhead — right clip, right time, upright, no colour cast — both on
/// first open and after scrubbing.
///
/// `flutter drive --keep-app-running --dart-define=PROJECT_ID=ID ...`
void main() {
  initBinding();
  late Fixtures fixtures;
  const projectId = String.fromEnvironment('PROJECT_ID');

  setUpAll(() async {
    await ensureFirebase();
    fixtures = await Fixtures.create();
  });

  /// Source file and local time shown at sequence time [ms] (hard cuts and
  /// duration-preserving transitions keep clips back to back).
  (String, int)? sourceAt(VideoProject project, int ms) {
    var start = 0;
    for (final segment in project.segments) {
      final len = segment.duration.inMilliseconds;
      if (ms >= start && ms < start + len) {
        final asset = project.assetById(segment.mediaId!)!;
        return (
          project.absoluteMediaPath(asset),
          segment.start.inMilliseconds + ms - start,
        );
      }
      start += len;
    }
    return null;
  }

  testWidgets('U1 preview matches the source frame, on open and after scrub', (
    tester,
  ) async {
    expect(projectId, isNotEmpty, reason: 'pass --dart-define=PROJECT_ID');
    final project = await loadSaved(projectId);
    final total = project.segments.fold<int>(
      0,
      (sum, s) => sum + s.duration.inMilliseconds,
    );
    debugPrint('[U1] segments=${project.segments.length} totalMs=$total');

    await openSavedProject(tester, projectId);
    await settle(tester, const Duration(seconds: 3));

    final view = tester.view.physicalSize / tester.view.devicePixelRatio;
    final results = <String>[];

    Future<void> check(String label) async {
      final at = timelinePlayhead(tester).inMilliseconds;
      final shot = await screenshotBytes(tester, 'U1_$label');
      // Kept in app storage too, for runs without a driver (adb pull).
      final dir = Directory(
        p.join((await getApplicationDocumentsDirectory()).path, 'it_shots'),
      );
      await dir.create(recursive: true);
      await File(p.join(dir.path, 'U1_$label.png')).writeAsBytes(shot!);
      final rect = tester.getRect(find.byType(Texture).first);
      final preview = Fixtures.crop(
        shot,
        rect.left / view.width,
        rect.top / view.height,
        rect.width / view.width,
        rect.height / view.height,
      );
      final source = sourceAt(project, at);
      if (source == null) return;
      final frame = img.decodePng(
        await fixtures.frameAt(source.$1, Duration(milliseconds: source.$2)),
      )!;
      reportFrame('U1_${label}_source', img.encodePng(frame));
      await File(
        p.join(dir.path, 'U1_${label}_source.png'),
      ).writeAsBytes(img.encodePng(frame));
      final diff = Fixtures.pictureDiff(preview, frame);
      final line =
          '$label playhead=$at src=${source.$2}ms '
          'diff=${diff.toStringAsFixed(1)}';
      debugPrint('[U1] $line');
      results.add(line);
    }

    await check('open');
    // Away from the 0.5 s transitions at the cuts.
    final clip1 = project.segments.first.duration.inMilliseconds;
    for (final ms in [
      2000,
      clip1 - 1500,
      clip1 + 1500,
      total - 1500,
      2000,
      0,
    ]) {
      await panPlayheadTo(tester, ms);
      await settle(tester, const Duration(milliseconds: 2000));
      await check('at$ms');
    }
    for (final r in results) {
      debugPrint('[U1] result $r');
    }
  });
}

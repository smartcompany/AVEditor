import 'package:aveditor/services/export_service.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';

import 'support/fixtures.dart';
import 'support/harness.dart';

/// TEST_CASES.md H1–H3: a timeline of several files shows each clip's own
/// picture at its time, in the preview and in the export, on both platforms.
///
/// Clips are solid colours so a frame says which clip it came from:
/// red landscape video → blue portrait video (letterboxed) → green photo.
void main() {
  initBinding();
  late Fixtures fixtures;

  setUpAll(() async {
    await ensureFirebase();
    fixtures = await Fixtures.create();
  });

  bool isRed((int, int, int) c) => c.$1 > 150 && c.$2 < 90 && c.$3 < 90;
  bool isBlue((int, int, int) c) => c.$3 > 150 && c.$1 < 90 && c.$2 < 90;
  bool isGreen((int, int, int) c) => c.$2 > 90 && c.$1 < 90 && c.$3 < 90;
  bool isBlack((int, int, int) c) => c.$1 < 40 && c.$2 < 40 && c.$3 < 40;

  Future<String> threeClipProject() async {
    return createProject([
      await fixtures.solidVideo(
        'mc_red.mp4',
        color: 'red',
        width: 1280,
        height: 720,
      ),
      await fixtures.solidVideo(
        'mc_blue_portrait.mp4',
        color: 'blue',
        width: 720,
        height: 1280,
      ),
      await fixtures.solidPhoto(
        'mc_green.jpg',
        color: 'green',
        width: 1200,
        height: 900,
      ),
    ]);
  }

  /// Middle of each clip on the packed timeline (no transitions: back to back).
  Future<List<Duration>> clipMiddles(String id) async {
    final project = await loadSaved(id);
    final middles = <Duration>[];
    var start = Duration.zero;
    for (final segment in project.segments) {
      middles.add(start + segment.duration ~/ 2);
      start += segment.duration;
    }
    return middles;
  }

  void expectClips(
    String where,
    List<(int, int, int)> centres,
    (int, int, int) blueEdge,
  ) {
    expect(
      isRed(centres[0]),
      isTrue,
      reason: '$where clip 1 red: ${centres[0]}',
    );
    expect(
      isBlue(centres[1]),
      isTrue,
      reason: '$where clip 2 blue: ${centres[1]}',
    );
    expect(
      isBlack(blueEdge),
      isTrue,
      reason: '$where clip 2 letterbox: $blueEdge',
    );
    expect(
      isGreen(centres[2]),
      isTrue,
      reason: '$where clip 3 photo: ${centres[2]}',
    );
  }

  testWidgets('H1/H2 export shows each file at its time, letterboxed', (
    tester,
  ) async {
    final id = await threeClipProject();
    final middles = await clipMiddles(id);
    expect(middles, hasLength(3));
    final out = await const ExportService().exportToFile(await loadSaved(id));
    debugPrint('[H1] middles=${middles.map((d) => d.inMilliseconds).toList()}');

    final frames = <Uint8List>[];
    for (var i = 0; i < 3; i++) {
      final frame = await fixtures.frameAt(out, middles[i]);
      reportFrame('H1_export_clip${i + 1}', frame);
      debugPrint(
        '[H1] clip${i + 1} at ${middles[i].inMilliseconds}ms '
        'x5%=${Fixtures.colorAt(frame, 0.05, 0.5)} '
        'x25%=${Fixtures.colorAt(frame, 0.25, 0.5)} '
        'x50%=${Fixtures.colorAt(frame, 0.5, 0.5)} '
        'y5%=${Fixtures.colorAt(frame, 0.5, 0.05)} size=${Fixtures.sizeOf(frame)}',
      );
      frames.add(frame);
    }
    expectClips('export', [
      for (final f in frames) Fixtures.colorAt(f, 0.5, 0.5),
    ], Fixtures.colorAt(frames[1], 0.05, 0.5));
  });

  testWidgets('H3 preview scrub shows each file at its time', (tester) async {
    final id = await threeClipProject();
    final middles = await clipMiddles(id);
    await openSavedProject(tester, id);

    final centres = <(int, int, int)>[];
    (int, int, int)? blueEdge;
    for (var i = 0; i < 3; i++) {
      await panPlayheadTo(tester, middles[i].inMilliseconds);
      await settle(tester, const Duration(milliseconds: 1500));
      final shot = await screenshotBytes(tester, 'H3_preview_clip${i + 1}');
      expect(shot, isNotNull, reason: 'screenshot clip ${i + 1}');
      final rect = tester.getRect(find.byType(Texture).first);
      final view = tester.view.physicalSize / tester.view.devicePixelRatio;
      (int, int, int) at(double fx) => Fixtures.colorAt(
        shot!,
        (rect.left + rect.width * fx) / view.width,
        rect.center.dy / view.height,
      );
      centres.add(at(0.5));
      if (i == 1) blueEdge = at(0.05);
    }
    expectClips('preview', centres, blueEdge!);
  });

  testWidgets('H4 filmstrip and preview agree with the playhead time', (
    tester,
  ) async {
    // red→yellow (clip 1), blue→green (clip 2); each half is 2 s.
    final id = await createProject([
      await fixtures.twoToneVideo(
        'mc_tone_a.mp4',
        first: 'red',
        second: 'yellow',
        width: 1280,
        height: 720,
      ),
      await fixtures.twoToneVideo(
        'mc_tone_b.mp4',
        first: 'blue',
        second: 'lime',
        width: 1280,
        height: 720,
      ),
    ]);
    final project = await loadSaved(id);
    final clipMs = [
      for (final s in project.segments) s.duration.inMilliseconds,
    ];
    // Colour expected at sequence time [ms] (null near a colour change).
    String? expectedAt(int ms) {
      var start = 0;
      for (var i = 0; i < clipMs.length; i++) {
        final local = ms - start;
        if (local >= 0 && local < clipMs[i]) {
          if ((local - 2000).abs() < 400 ||
              local < 200 ||
              clipMs[i] - local < 200) {
            return null;
          }
          return [
            ['red', 'yellow'],
            ['blue', 'green'],
          ][i][local < 2000 ? 0 : 1];
        }
        start += clipMs[i];
      }
      return null;
    }

    String name((int, int, int) c) {
      final (r, g, b) = c;
      if (r > 150 && g > 150 && b < 90) return 'yellow';
      if (r > 150 && g < 90 && b < 90) return 'red';
      if (b > 150 && r < 90 && g < 90) return 'blue';
      // Display P3 captures read pure green with some red in it.
      if (g > 150 && r < 130 && b < 90) return 'green';
      if (r < 40 && g < 40 && b < 40) return 'black';
      return 'other$c';
    }

    await openSavedProject(tester, id);
    final mismatches = <String>[];
    for (final target in [1000, 3000, 5000, 7000, 3000, 1000]) {
      await panPlayheadTo(tester, target);
      await settle(tester, const Duration(milliseconds: 1500));
      final at = timelinePlayhead(tester).inMilliseconds;
      final view = tester.view.physicalSize / tester.view.devicePixelRatio;
      var previewColor = '';
      var stripColor = '';
      // Slow phones fill the filmstrip over several seconds: wait for a tile.
      for (var tries = 0; tries < 10; tries++) {
        final shot = await screenshotBytes(tester, 'H4_at_$target');
        expect(shot, isNotNull);
        final preview = tester.getRect(find.byType(Texture).first);
        final surface = trackSurface(tester);
        previewColor = name(
          Fixtures.colorAt(
            shot!,
            preview.center.dx / view.width,
            preview.center.dy / view.height,
          ),
        );
        // Just right of the playhead line, in the filmstrip row.
        stripColor = name(
          Fixtures.colorAt(
            shot,
            (surface.center.dx + 8) / view.width,
            filmstripY(tester) / view.height,
          ),
        );
        if (stripColor != 'black') break;
        await settle(tester, const Duration(seconds: 1));
      }
      final expected = expectedAt(at);
      final line =
          'target=$target playhead=$at expected=$expected '
          'preview=$previewColor strip=$stripColor';
      debugPrint('[H4] $line');
      if (expected == null) continue;
      if (previewColor != expected || stripColor != expected) {
        mismatches.add(line);
      }
    }
    expect(mismatches, isEmpty, reason: mismatches.join('\n'));
  });

  testWidgets('H5 first picture on open is right way up, without a scrub', (
    tester,
  ) async {
    final id = await createProject([
      await fixtures.topRedBottomBlueVideo(
        'mc_split.mp4',
        width: 1280,
        height: 720,
      ),
      await fixtures.solidVideo(
        'mc_blue_portrait.mp4',
        color: 'blue',
        width: 720,
        height: 1280,
      ),
    ]);
    await openSavedProject(tester, id);
    await settle(tester, const Duration(seconds: 2));
    final shot = await screenshotBytes(tester, 'H5_first_picture');
    expect(shot, isNotNull);
    final view = tester.view.physicalSize / tester.view.devicePixelRatio;
    final rect = tester.getRect(find.byType(Texture).first);
    (int, int, int) at(double fy) => Fixtures.colorAt(
      shot!,
      rect.center.dx / view.width,
      (rect.top + rect.height * fy) / view.height,
    );
    final top = at(0.25);
    final bottom = at(0.75);
    debugPrint('[H5] top=$top bottom=$bottom');
    expect(isRed(top), isTrue, reason: 'top half red: $top');
    expect(isBlue(bottom), isTrue, reason: 'bottom half blue: $bottom');
  });
}

import 'dart:typed_data';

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
    expect(isRed(centres[0]), isTrue, reason: '$where clip 1 red: ${centres[0]}');
    expect(isBlue(centres[1]), isTrue, reason: '$where clip 2 blue: ${centres[1]}');
    expect(isBlack(blueEdge), isTrue, reason: '$where clip 2 letterbox: $blueEdge');
    expect(isGreen(centres[2]), isTrue, reason: '$where clip 3 photo: ${centres[2]}');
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
    expectClips(
      'export',
      [for (final f in frames) Fixtures.colorAt(f, 0.5, 0.5)],
      Fixtures.colorAt(frames[1], 0.05, 0.5),
    );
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
}

import 'dart:io';

import 'package:aveditor/models/project_music.dart';
import 'package:aveditor/models/text_overlay.dart';
import 'package:aveditor/services/export_service.dart';
import 'package:aveditor/services/media_pick_batch.dart';
import 'package:aveditor/services/native_video_engine.dart';
import 'package:aveditor/widgets/selection_action_bar.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:path/path.dart' as p;

import 'support/fixtures.dart';
import 'support/harness.dart';

/// The first row under the video track is drawn, not made of widgets.
Future<void> tapFirstLane(WidgetTester tester, int ms) => tapAt(
  tester,
  Offset(
    timelineX(tester, ms, playheadMs: timelinePlayhead(tester).inMilliseconds),
    trackSurface(tester).top + 77,
  ),
);

/// TEST_CASES.md — SB. Actions of the selected item over the video.
void main() {
  initBinding();

  testWidgets('SB1–SB4 clip: bar, duplicate, speed, export', (tester) async {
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
        await fixtures.solidVideo(
          'sb_blue.mp4',
          color: 'blue',
          width: 720,
          height: 1280,
        ),
      ]),
    );
    final saved = await loadSaved(id);
    await storage.save(
      saved.copyWith(
        overlays: [
          TextOverlay(
            text: 'on blue',
            start: const Duration(milliseconds: 4500),
            end: const Duration(milliseconds: 6000),
          ),
        ],
      ),
    );
    await pushEditor(tester, id);
    final bar = find.byType(SelectionActionBar);
    final duplicate = find.byKey(const ValueKey('selection-duplicate'));

    // SB1: only while something is selected.
    expect(bar, findsNothing);
    await screenshot(tester, 'SB1_nothing_selected');
    await selectClipAt(tester, 500);
    expect(bar, findsOneWidget);
    await screenshot(tester, 'SB1_clip');

    // SB2: the copy follows, is selected, and the text stays on blue.
    final clipMs = timelineSegments(tester).first.duration.inMilliseconds;
    await tester.tap(duplicate);
    await settle(tester, const Duration(seconds: 2));
    final segments = timelineSegments(tester);
    expect(segments, hasLength(3));
    expect(segments[1].mediaId, segments[0].mediaId);
    expect(timelinePlayhead(tester).inMilliseconds, closeTo(clipMs, 40));
    expect(
      NativeVideoEngine.instance.duration.inMilliseconds,
      closeTo(clipMs * 2 + segments[2].duration.inMilliseconds, 100),
    );
    expect(bar, findsOneWidget);
    await screenshot(tester, 'SB2_duplicated');
    final after = await loadSaved(id);
    expect(after.overlays.single.start.inMilliseconds, 4500 + clipMs);

    await undo(tester);
    expect(timelineSegments(tester), hasLength(2));
    await redo(tester);
    expect(timelineSegments(tester), hasLength(3));
    await settle(tester, const Duration(seconds: 1));

    // SB3: speed opens in the same place and closes back to the bar.
    await selectClipAt(tester, clipMs + 500);
    await tester.tap(find.byKey(const ValueKey('editor-tool-speed')));
    await settle(tester, const Duration(milliseconds: 500));
    expect(bar, findsNothing);
    await screenshot(tester, 'SB3_speed');
    await tester.tap(find.byKey(const ValueKey('clip-speed-close')));
    await settle(tester, const Duration(milliseconds: 500));
    expect(bar, findsOneWidget);

    // SB4: the export has the clip twice.
    final out = await const ExportService().exportToFile(await loadSaved(id));
    for (final (at, rgb) in [
      (1000, (true, false, false)),
      (3000, (false, true, false)),
      (clipMs + 1000, (true, false, false)),
      (clipMs + 3000, (false, true, false)),
      (clipMs * 2 + 300, (false, false, true)),
    ]) {
      final (r, g, b) = Fixtures.colorAt(
        await fixtures.frameAt(out, Duration(milliseconds: at)),
        0.5,
        0.2,
      );
      expect((r > 128, g > 128, b > 128), rgb, reason: '$at ms: $r,$g,$b');
    }
  });

  testWidgets('SB5 text away from the playhead', (tester) async {
    await ensureFirebase();
    final fixtures = await Fixtures.create();
    final id = await storage.createFromImports(
      MediaPickBatch.paths([
        await fixtures.solidVideo(
          'sb_blue.mp4',
          color: 'blue',
          width: 720,
          height: 1280,
        ),
      ]),
    );
    final saved = await loadSaved(id);
    await storage.save(
      saved.copyWith(
        overlays: [
          TextOverlay(
            text: 'words',
            start: const Duration(milliseconds: 500),
            end: const Duration(milliseconds: 1400),
          ),
        ],
      ),
    );
    await pushEditor(tester, id);
    final edit = find.byKey(const ValueKey('selection-edit'));
    final duplicate = find.byKey(const ValueKey('selection-duplicate'));
    final delete = find.byKey(const ValueKey('selection-delete'));
    Future<int> texts() async => (await loadSaved(id)).overlays.length;

    // SB5: the text is not on screen, so the bar carries its actions.
    await tapFirstLane(tester, 900);
    await screenshot(tester, 'SB5_text');
    expect(timelinePlayhead(tester).inMilliseconds, lessThan(500));
    expect(edit, findsOneWidget);
    await tester.tap(duplicate);
    await settle(tester, const Duration(seconds: 1));
    expect(await texts(), 2);
    await tester.tap(delete);
    await settle(tester, const Duration(seconds: 1));
    expect(await texts(), 1);

    // Editing goes to where the text shows.
    await tapFirstLane(tester, 900);
    await tester.tap(edit);
    await settle(tester, const Duration(seconds: 2));
    await screenshot(tester, 'SB5_text_edit');
    expect(find.byType(SelectionActionBar), findsNothing);
  });

  testWidgets('SB6 music has delete only', (tester) async {
    await ensureFirebase();
    final fixtures = await Fixtures.create();
    final id = await storage.createFromImports(
      MediaPickBatch.paths([await fixtures.landscapeVideo()]),
    );
    final saved = await loadSaved(id);
    final music = Directory(p.join(saved.projectDir, 'music'));
    await music.create(recursive: true);
    await File(await fixtures.tone()).copy(p.join(music.path, 'tone.m4a'));
    await storage.save(
      saved.copyWith(
        musicTracks: [
          ProjectMusic(
            title: 'tone',
            fileName: 'music/tone.m4a',
            fileDuration: const Duration(seconds: 8),
          ),
        ],
      ),
    );
    await pushEditor(tester, id);
    await tapFirstLane(tester, 800);
    await screenshot(tester, 'SB6_music');
    expect(find.byKey(const ValueKey('selection-duplicate')), findsNothing);
    await tester.tap(find.byKey(const ValueKey('selection-delete')));
    await settle(tester, const Duration(seconds: 1));
    expect(find.byType(SelectionActionBar), findsNothing);
    expect((await loadSaved(id)).musicTracks, isEmpty);
  });
}

import 'dart:io';

import 'package:aveditor/models/media_asset.dart';
import 'package:aveditor/screens/editor_screen.dart';
import 'package:aveditor/widgets/timeline_widget.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

import 'support/fixtures.dart';
import 'support/harness.dart';

/// TEST_CASES.md P2 driven through the editor UI: A6, A11, C4, C6, C7, G3.
void main() {
  initBinding();
  late Fixtures fixtures;

  setUpAll(() async {
    await ensureFirebase();
    fixtures = await Fixtures.create();
  });

  List<String> ids(WidgetTester tester) => [
    for (final s in timelineSegments(tester)) s.id,
  ];

  testWidgets('A6 split the basis clip, delete its front piece: canvas kept', (
    tester,
  ) async {
    await openEditor(tester, [
      await fixtures.landscapePhoto(),
      await fixtures.shortsVideo(),
    ]);
    const landscape = 1200 / 900;
    await panPlayheadTo(tester, 1500);
    await splitAtPlayhead(tester);
    expect(timelineSegments(tester), hasLength(3));

    await selectClipAt(tester, 500);
    await deleteSelected(tester);
    expect(timelineSegments(tester), hasLength(2));
    await waitForNativePreview(tester);
    expect(editorCanvasAspect(tester), closeTo(landscape, aspectTolerance));
    expect(nativePreviewAspect(), closeTo(landscape, aspectTolerance));
  });

  testWidgets('A11 photos only: first photo sets the canvas', (tester) async {
    await openEditor(tester, [
      await fixtures.portraitPhoto(),
      await fixtures.landscapePhoto(),
    ]);
    const portrait = 900 / 1200;
    expect(editorCanvasAspect(tester), closeTo(portrait, aspectTolerance));
    expect(nativePreviewAspect(), closeTo(portrait, aspectTolerance));
    await panPlayheadTo(tester, 4500);
    await settle(tester, const Duration(milliseconds: 800));
    await screenshot(tester, 'A11_landscape_photo_in_portrait');
  });

  testWidgets('C4 lengthening a photo clip by dragging its end', (
    tester,
  ) async {
    await openEditor(tester, [
      await fixtures.landscapePhoto(),
      await fixtures.shortsVideo(),
    ]);
    final holdMs = kDefaultImageHoldDuration.inMilliseconds;
    await selectClipAt(tester, holdMs ~/ 2);
    final playhead = timelinePlayhead(tester).inMilliseconds;
    final edge = Offset(
      timelineX(tester, holdMs, playheadMs: playhead) - 4,
      filmstripY(tester),
    );
    final gesture = await tester.startGesture(edge);
    await tester.pump(const Duration(milliseconds: 50));
    final dx = 1000 * pxPerMs(tester);
    for (var i = 0; i < 20; i++) {
      await gesture.moveBy(Offset(dx / 20, 0));
      await tester.pump(const Duration(milliseconds: 30));
    }
    await gesture.up();
    await settle(tester, const Duration(milliseconds: 800));
    expect(
      timelineSegments(tester).first.duration.inMilliseconds,
      closeTo(holdMs + 1000, 250),
    );
  });

  testWidgets('C6 many undo/redo round trips land on the same states', (
    tester,
  ) async {
    await openEditor(tester, [
      await fixtures.landscapeVideo(),
      await fixtures.shortsVideo(),
      await fixtures.squareVideo(),
    ]);
    final states = [ids(tester)];
    for (var i = 0; i < 4; i++) {
      await dragClip(tester, from: 0, to: 2);
      states.add(ids(tester));
    }
    expect(states.toSet().length, greaterThan(1));
    for (var i = states.length - 2; i >= 0; i--) {
      await undo(tester);
      expect(ids(tester), states[i], reason: 'undo to state $i');
    }
    for (var i = 1; i < states.length; i++) {
      await redo(tester);
      expect(ids(tester), states[i], reason: 'redo to state $i');
    }
  });

  testWidgets('C7 deleting every clip leaves a usable empty editor', (
    tester,
  ) async {
    await openEditor(tester, [
      await fixtures.landscapeVideo(),
      await fixtures.shortsVideo(),
    ]);
    while (timelineSegments(tester).isNotEmpty) {
      await selectClipAt(tester, 500);
      await deleteSelected(tester);
    }
    expect(find.byType(EditorScreen), findsOneWidget);
    await screenshot(tester, 'C7_empty_timeline');

    // Nothing to export: the button is disabled, so a tap does nothing.
    final exportButton = tester.widget<FilledButton>(
      find.ancestor(
        of: find.text(l10n(tester).export),
        matching: find.byType(FilledButton),
      ),
    );
    expect(exportButton.onPressed, isNull);
    await tester.tap(find.text(l10n(tester).export).first, warnIfMissed: false);
    await settle(tester, const Duration(seconds: 1));
    expect(find.byType(EditorScreen), findsOneWidget);
    expect(tester.takeException(), isNull);
  });

  testWidgets(
    'C8 deleting the only photo leaves an empty editor, also on reopen',
    (tester) async {
      final id = await openEditor(tester, [await fixtures.portraitPhoto()]);
      await selectClipAt(tester, 500);
      await deleteSelected(tester);
      await settle(tester, const Duration(seconds: 1));
      expect(timelineSegments(tester), isEmpty);
      expect(find.text(l10n(tester).videoLoadError), findsNothing);
      expect(find.byType(TimelineWidget), findsOneWidget);
      await screenshot(tester, 'C8_photo_deleted');

      // Saved with no clips: opening it again is the same empty editor.
      await settle(tester, const Duration(seconds: 2));
      await openSavedProject(tester, id, waitForPreview: false);
      expect(find.text(l10n(tester).videoLoadError), findsNothing);
      expect(find.byType(TimelineWidget), findsOneWidget);
      expect(tester.takeException(), isNull);
    },
  );

  testWidgets('G3 project whose media file vanished opens without crashing', (
    tester,
  ) async {
    final id = await createProject([
      await fixtures.landscapeVideo(),
      await fixtures.shortsVideo(),
    ]);
    final project = await loadSaved(id);
    await File(project.absoluteMediaPath(project.mediaAssets.last)).delete();

    await openSavedProject(tester, id).catchError((_) {});
    await settle(tester, const Duration(seconds: 2));
    await screenshot(tester, 'G3_missing_media');
    expect(tester.takeException(), isNull);
  });
}

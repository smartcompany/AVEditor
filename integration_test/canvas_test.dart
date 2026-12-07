import 'package:aveditor/models/canvas_ratio.dart';
import 'package:aveditor/services/export_service.dart';
import 'package:aveditor/services/video_probe_service.dart';
import 'package:flutter_test/flutter_test.dart';

import 'support/fixtures.dart';
import 'support/harness.dart';

/// TEST_CASES.md — A (canvas / letterbox) and B1 (preview == export).
void main() {
  initBinding();
  late Fixtures fixtures;

  setUpAll(() async {
    await ensureFirebase();
    fixtures = await Fixtures.create();
  });

  testWidgets(
    'A1/A2/A4/B1 landscape photo + shorts: canvas stays landscape after reorder',
    (tester) async {
      final photo = await fixtures.landscapePhoto();
      final shorts = await fixtures.shortsVideo();
      final id = await openEditor(tester, [photo, shorts]);
      const landscape = 1200 / 900;

      // A1: first loaded clip (landscape photo) sets the canvas.
      expect(editorCanvasAspect(tester), closeTo(landscape, aspectTolerance));
      expect(nativePreviewAspect(), closeTo(landscape, aspectTolerance));
      await screenshot(tester, 'A1_photo_first');

      // A2: long-press the photo and drop it after the Shorts clip.
      final before = timelineMediaIds(tester);
      await dragClip(tester, from: 0, to: 1);
      await pumpUntil(
        tester,
        () => timelineMediaIds(tester).first == before.last,
        reason: 'shorts clip moved to the front',
      );
      await waitForNativePreview(tester);
      expect(editorCanvasAspect(tester), closeTo(landscape, aspectTolerance));
      expect(nativePreviewAspect(), closeTo(landscape, aspectTolerance));
      await screenshot(tester, 'A2_shorts_first_letterboxed');

      // A4: the pin survives save and reload.
      await settle(tester, const Duration(seconds: 1));
      final saved = await loadSaved(id);
      expect(saved.segments.first.mediaId, before.last);
      expect(saved.canvasMediaId, before.first);

      // B1: export uses the same canvas.
      final out = await const ExportService().exportToFile(saved);
      final size = await const VideoProbeService().readFrameSize(out);
      expect(size.width / size.height, closeTo(landscape, aspectTolerance));
    },
  );

  testWidgets('A10 rotated portrait video sets a portrait canvas', (
    tester,
  ) async {
    final rotated = await fixtures.rotatedPortraitVideo();
    final photo = await fixtures.landscapePhoto();
    await openEditor(tester, [rotated, photo]);
    const portrait = 720 / 1280;
    expect(editorCanvasAspect(tester), closeTo(portrait, aspectTolerance));
    expect(nativePreviewAspect(), closeTo(portrait, aspectTolerance));
    await screenshot(tester, 'A10_rotated_portrait');
  });

  testWidgets('A3 undo/redo of a reorder never changes the canvas', (
    tester,
  ) async {
    final photo = await fixtures.landscapePhoto();
    final shorts = await fixtures.shortsVideo();
    await openEditor(tester, [photo, shorts]);
    const landscape = 1200 / 900;
    final original = timelineMediaIds(tester);

    await dragClip(tester, from: 0, to: 1);
    expect(timelineMediaIds(tester), original.reversed.toList());
    await undo(tester);
    expect(timelineMediaIds(tester), original);
    await waitForNativePreview(tester);
    expect(editorCanvasAspect(tester), closeTo(landscape, aspectTolerance));
    expect(nativePreviewAspect(), closeTo(landscape, aspectTolerance));

    await redo(tester);
    expect(timelineMediaIds(tester), original.reversed.toList());
    await waitForNativePreview(tester);
    expect(editorCanvasAspect(tester), closeTo(landscape, aspectTolerance));
    expect(nativePreviewAspect(), closeTo(landscape, aspectTolerance));
  });

  testWidgets('A5 deleting the basis clip re-bases on the new first clip', (
    tester,
  ) async {
    final photo = await fixtures.landscapePhoto();
    final shorts = await fixtures.shortsVideo();
    await openEditor(tester, [photo, shorts]);

    await selectClipAt(tester, 500);
    await deleteSelected(tester);
    expect(timelineSegments(tester), hasLength(1));
    await waitForNativePreview(tester);
    await screenshot(tester, 'A5_basis_deleted');
    const portrait = 720 / 1280;
    expect(editorCanvasAspect(tester), closeTo(portrait, aspectTolerance));
    expect(nativePreviewAspect(), closeTo(portrait, aspectTolerance));
  });

  testWidgets('A7 adding media keeps the canvas; empty timeline adopts it', (
    tester,
  ) async {
    final shorts = await fixtures.shortsVideo();
    final landscape = await fixtures.landscapeVideo();
    final photo = await fixtures.landscapePhoto();
    final picker = FakeImportService();
    await openEditor(tester, [shorts], importService: picker);
    const portrait = 720 / 1280;
    const wide = 1280 / 720;

    // Existing media: the canvas stays portrait, the new clip is letterboxed.
    picker.next = [landscape];
    await tapAddMedia(tester);
    await pumpUntil(
      tester,
      () => timelineSegments(tester).length == 2,
      reason: 'landscape clip appended',
    );
    await waitForNativePreview(tester);
    expect(editorCanvasAspect(tester), closeTo(portrait, aspectTolerance));
    expect(nativePreviewAspect(), closeTo(portrait, aspectTolerance));

    // Empty the timeline, then add: the first added media sets the canvas.
    await selectClipAt(tester, 500);
    await deleteSelected(tester);
    await selectClipAt(tester, 500);
    await deleteSelected(tester);
    expect(timelineSegments(tester), isEmpty);
    picker.next = [landscape, photo];
    await tapAddMedia(tester);
    await pumpUntil(
      tester,
      () => timelineSegments(tester).length == 2,
      reason: 'media added to empty timeline',
    );
    await waitForNativePreview(tester);
    expect(editorCanvasAspect(tester), closeTo(wide, aspectTolerance));

    // ...and stays the basis when reordered right away.
    await dragClip(tester, from: 0, to: 1);
    await waitForNativePreview(tester);
    expect(editorCanvasAspect(tester), closeTo(wide, aspectTolerance));
    expect(nativePreviewAspect(), closeTo(wide, aspectTolerance));
    await screenshot(tester, 'A7_added_then_reordered');
  });

  testWidgets('A8/A9 preset ratios frame the canvas; Original restores it', (
    tester,
  ) async {
    final photo = await fixtures.landscapePhoto();
    final shorts = await fixtures.shortsVideo();
    await openEditor(tester, [photo, shorts]);
    const landscape = 1200 / 900;

    for (final ratio in [
      CanvasRatio.vertical,
      CanvasRatio.square,
      CanvasRatio.portrait,
      CanvasRatio.wide,
    ]) {
      await chooseCanvasRatio(tester, ratio);
      expect(
        editorCanvasAspect(tester),
        closeTo(ratio.frameAspect(landscape), aspectTolerance),
        reason: ratio.name,
      );
      await screenshot(tester, 'A8_${ratio.name}');
    }
    await chooseCanvasRatio(tester, CanvasRatio.original);
    expect(editorCanvasAspect(tester), closeTo(landscape, aspectTolerance));
  });
}

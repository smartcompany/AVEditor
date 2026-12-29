import 'package:aveditor/screens/editor_screen.dart';
import 'package:aveditor/services/media_pick_batch.dart';
import 'package:aveditor/services/native_video_engine.dart';
import 'package:aveditor/widgets/full_view_controls.dart';
import 'package:aveditor/widgets/video_preview.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

import 'support/fixtures.dart';
import 'support/harness.dart';

/// TEST_CASES.md — D5 (transition length bar), E5 (typing pauses playback),
/// E6 (exit confirm), E7 (full-view player chrome).
void main() {
  initBinding();
  late Fixtures fixtures;

  setUpAll(() async {
    await ensureFirebase();
    fixtures = await Fixtures.create();
  });

  testWidgets('D5 transition length bar is one row and drags', (tester) async {
    await openEditor(tester, [
      await fixtures.landscapeVideo(),
      await fixtures.shortsVideo(),
    ]);
    final segments = timelineSegments(tester);
    await panPlayheadTo(tester, segments.first.duration.inMilliseconds);
    final surface = trackSurface(tester);
    await tapAt(tester, Offset(surface.center.dx, surface.top + 27));
    final tiles = find.byWidgetPredicate(
      (w) => w.runtimeType.toString() == '_TransitionTile',
    );
    await pumpUntil(
      tester,
      () => tiles.evaluate().length > 1,
      reason: 'transition picker tiles',
      timeout: const Duration(seconds: 60),
    );
    await tester.tap(tiles.at(1));
    await settle(tester, const Duration(milliseconds: 800));

    final value = find.textContaining(RegExp(r'^\d+\.\ds$'));
    expect(value, findsOneWidget);
    final before = (tester.widget<Text>(value).data)!;
    await screenshot(tester, 'D5_duration_bar');
    // One row: no taller than a row of controls.
    final bar = find.ancestor(
      of: find.byType(Slider),
      matching: find.byWidgetPredicate(
        (w) => w.runtimeType.toString() == '_DurationBar',
      ),
    );
    expect(tester.getSize(bar).height, lessThanOrEqualTo(70));
    // Dragging the slider right lengthens the transition.
    await tester.drag(
      find.descendant(of: bar, matching: find.byType(Slider)),
      const Offset(60, 0),
    );
    await settle(tester, const Duration(milliseconds: 500));
    final after = (tester.widget<Text>(value).data)!;
    debugPrint('[D5] before=$before after=$after');
    double secs(String s) => double.parse(s.substring(0, s.length - 1));
    expect(secs(after), greaterThan(secs(before)));
  });

  testWidgets('E5 focusing text while playing pauses playback', (tester) async {
    await skipCoachMarks();
    await openEditor(tester, [await fixtures.landscapeVideo()]);
    final l = l10n(tester);
    await tester.tap(find.byTooltip(l.addText));
    await settle(tester, const Duration(seconds: 1));

    // The text panel covers the transport row; start the engine directly.
    await NativeVideoEngine.instance.play();
    await pumpUntil(
      tester,
      () => NativeVideoEngine.instance.isPlaying,
      reason: 'playback started',
    );
    await settle(tester, const Duration(milliseconds: 500));

    // New text sits in the middle of the preview; tapping its body edits it.
    await tester.tap(find.byType(VideoPreviewWithOverlays));
    await pumpUntil(
      tester,
      () => find.byType(EditableText).evaluate().isNotEmpty,
      reason: 'text field',
    );
    await settle(tester, const Duration(seconds: 1));
    debugPrint('[E5] playing=${NativeVideoEngine.instance.isPlaying}');
    expect(NativeVideoEngine.instance.isPlaying, isFalse);
    await screenshot(tester, 'E5_typing_paused');
  });

  testWidgets('E6 exit icon asks first only while the video fills the screen', (
    tester,
  ) async {
    await skipCoachMarks();
    final id = await storage.createFromImports(
      MediaPickBatch.paths([await fixtures.landscapeVideo()]),
    );
    final saved = await loadSaved(id);
    saved.name = 'Trip';
    await storage.save(saved);
    await pushEditor(tester, id);
    final l = l10n(tester);

    final grip = find.byWidgetPredicate(
      (w) => w.runtimeType.toString() == '_DockResizeGrip',
    );
    await tester.drag(grip, const Offset(0, 1200));
    await settle(tester, const Duration(seconds: 1));
    await tester.tap(find.byTooltip(l.editorExit));
    await settle(tester, const Duration(milliseconds: 600));
    expect(find.text(l.editorExitConfirm), findsOneWidget);
    await screenshot(tester, 'E6_exit_confirm');
    await tester.tap(find.text(l.cancel));
    await settle(tester, const Duration(milliseconds: 600));
    expect(find.byType(EditorScreen), findsOneWidget);

    await tester.drag(grip, const Offset(0, -300));
    await settle(tester, const Duration(seconds: 1));
    await tester.tap(find.byTooltip(l.editorExit));
    await settle(tester, const Duration(seconds: 1));
    expect(find.byType(EditorScreen), findsNothing);
  });

  testWidgets('E7 full view shows player chrome on tap, then hides it', (
    tester,
  ) async {
    await skipCoachMarks();
    await openEditor(tester, [
      await fixtures.landscapeVideo(),
      await fixtures.shortsVideo(),
    ]);
    // Lower the dock all the way: the preview takes the screen.
    final grip = find.byWidgetPredicate(
      (w) => w.runtimeType.toString() == '_DockResizeGrip',
    );
    await tester.drag(grip, const Offset(0, 1200));
    await settle(tester, const Duration(seconds: 1));
    expect(find.byType(FullViewControls), findsOneWidget);
    bool shown() =>
        tester.widget<FullViewControls>(find.byType(FullViewControls)).visible;
    expect(shown(), isFalse);

    await tester.tapAt(tester.getCenter(find.byType(VideoPreviewWithOverlays)));
    await settle(tester, const Duration(milliseconds: 500));
    expect(shown(), isTrue);
    await screenshot(tester, 'E7_chrome');
    await settle(tester, const Duration(milliseconds: 3500));
    expect(shown(), isFalse);

    // Show again, play from the centre button, then seek on the strip.
    await tester.tapAt(tester.getCenter(find.byType(VideoPreviewWithOverlays)));
    await settle(tester, const Duration(milliseconds: 400));
    await tester.tap(
      find.descendant(
        of: find.byType(FullViewControls),
        matching: find.byIcon(Icons.play_arrow_rounded),
      ),
    );
    await pumpUntil(
      tester,
      () => NativeVideoEngine.instance.isPlaying,
      reason: 'play from full view',
    );
    final strip = tester.getRect(
      find.descendant(
        of: find.byType(FullViewControls),
        matching: find.byType(ClipRRect),
      ),
    );
    await tester.tapAt(Offset(strip.left + strip.width / 2, strip.center.dy));
    await settle(tester, const Duration(seconds: 1));
    // The timeline is hidden in full view; the chrome shows the playhead.
    final chrome = tester.widget<FullViewControls>(
      find.byType(FullViewControls),
    );
    final total = chrome.duration.inMilliseconds;
    final pos = chrome.position.inMilliseconds;
    debugPrint(
      '[E7] total=$total pos=$pos '
      'playing=${NativeVideoEngine.instance.isPlaying}',
    );
    // Landed mid-strip, then kept playing for about the settle time.
    expect(pos, inInclusiveRange(total ~/ 2 - 200, total ~/ 2 + 1300));
    // A seek while playing keeps playing.
    expect(NativeVideoEngine.instance.isPlaying, isTrue);
  });
}

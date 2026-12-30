import 'dart:io';

import 'package:aveditor/models/text_overlay.dart';
import 'package:aveditor/navigation/app_navigator.dart';
import 'package:aveditor/services/native_video_engine.dart';
import 'package:aveditor/services/text_template_pack_service.dart';
import 'package:aveditor/widgets/editor_dock_chrome.dart';
import 'package:aveditor/widgets/text_studio_panel.dart';
import 'package:aveditor/widgets/video_preview.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:path/path.dart' as p;
import 'package:path_provider/path_provider.dart';

import 'support/fixtures.dart';
import 'support/harness.dart';

/// TP1: picking an animated text template plays the entrance once, then
/// pauses (like CapCut). TP4: tapping it again replays it. See TEST_CASES.md → TP.
void main() {
  initBinding();

  testWidgets('TP1 animated template plays once then pauses', (tester) async {
    await ensureFirebase();
    final fixtures = await Fixtures.create();
    final tmp = await getTemporaryDirectory();
    final clip = p.join(tmp.path, 'tp1.mp4');
    await File(await fixtures.landscapeVideo()).copy(clip);
    final id = await openEditor(tester, [clip]);
    addTearDown(() async {
      // Close the editor first: it saves the project on the way out.
      AppNavigator.key.currentState?.popUntil((route) => route.isFirst);
      await Future<void>.delayed(const Duration(seconds: 2));
      await storage.delete(id);
    });
    await settle(tester, const Duration(seconds: 3));

    await panPlayheadTo(tester, 1500);
    await tester.tap(find.byTooltip(l10n(tester).addText).first);
    await settle(tester, const Duration(seconds: 3));
    final hide = find.byIcon(Icons.keyboard_hide_rounded).hitTestable();
    if (hide.evaluate().isNotEmpty) await tester.tap(hide.first);
    await settle(tester, const Duration(seconds: 1));
    await tester.tap(find.text(l10n(tester).textStudioTabTextTemplates).first);
    await settle(tester, const Duration(seconds: 3));

    // Tap tiles until one moves: static looks must not play, animated ones must.
    final tiles = find.byType(EditorDockTile).hitTestable();
    expect(tiles, findsWidgets);
    var sawPlaying = false;
    var moving = -1;
    for (var i = 0; i < tiles.evaluate().length && i < 8 && !sawPlaying; i++) {
      moving = i;
      await tester.tap(tiles.at(i));
      final until = DateTime.now().add(const Duration(milliseconds: 1500));
      while (DateTime.now().isBefore(until)) {
        await tester.pump(const Duration(milliseconds: 100));
        if (NativeVideoEngine.instance.isPlaying) {
          sawPlaying = true;
          break;
        }
      }
    }
    // Optional frames of the motion, for a person to look at.
    const framesOut = String.fromEnvironment('TP_FRAMES');
    if (sawPlaying && framesOut.isNotEmpty) {
      for (var f = 0; f < 6; f++) {
        final png = await screenshotBytes(tester, 'tp1_$f');
        await File(p.join(framesOut, 'tp1_$f.png')).writeAsBytes(png!);
        await tester.pump(const Duration(milliseconds: 150));
      }
    }
    expect(sawPlaying, isTrue, reason: 'no template pick played');

    await settle(tester, const Duration(seconds: 5));
    expect(
      NativeVideoEngine.instance.isPlaying,
      isFalse,
      reason: 'preview kept playing',
    );

    // TP4: the same tile again replays it.
    await tester.tap(tiles.at(moving));
    var replayed = false;
    final again = DateTime.now().add(const Duration(milliseconds: 1500));
    while (DateTime.now().isBefore(again)) {
      await tester.pump(const Duration(milliseconds: 100));
      if (NativeVideoEngine.instance.isPlaying) {
        replayed = true;
        break;
      }
    }
    expect(
      replayed,
      isTrue,
      reason: 'tapping the same template did not replay',
    );
    await settle(tester, const Duration(seconds: 5));
    expect(NativeVideoEngine.instance.isPlaying, isFalse);
  });

  testWidgets('TP5 my words stay across templates', (tester) async {
    await ensureFirebase();
    final fixtures = await Fixtures.create();
    final tmp = await getTemporaryDirectory();
    final clip = p.join(tmp.path, 'tp5.mp4');
    await File(await fixtures.landscapeVideo()).copy(clip);
    final id = await openEditor(tester, [clip]);
    addTearDown(() async {
      AppNavigator.key.currentState?.popUntil((route) => route.isFirst);
      await Future<void>.delayed(const Duration(seconds: 2));
      await storage.delete(id);
    });
    await settle(tester, const Duration(seconds: 3));

    await panPlayheadTo(tester, 1500);
    await tester.tap(find.byTooltip(l10n(tester).addText).first);
    await settle(tester, const Duration(seconds: 3));
    await tester.tap(find.byType(VideoPreviewWithOverlays));
    await settle(tester, const Duration(seconds: 1));
    await tester.enterText(find.byType(EditableText).first, '내 글자');
    await settle(tester, const Duration(seconds: 1));
    final hide = find.byIcon(Icons.keyboard_hide_rounded).hitTestable();
    if (hide.evaluate().isNotEmpty) await tester.tap(hide.first);
    await settle(tester, const Duration(seconds: 1));
    await tester.tap(find.text(l10n(tester).textStudioTabTextTemplates).first);
    await settle(tester, const Duration(seconds: 3));

    final tiles = find.byType(EditorDockTile).hitTestable();
    final count = tiles.evaluate().length.clamp(0, 12);
    expect(count, greaterThan(1));
    for (var i = 0; i < count; i++) {
      await tester.tap(tiles.at(i));
      await settle(tester, const Duration(seconds: 3));
      final saved = await loadSaved(id);
      final overlay = saved.overlays.last;
      debugPrint(
        '[TP5] tile $i ${overlay.packItemId} → ${overlay.text.replaceAll('\n', ' / ')}',
      );
      expect(
        overlay.text.split('\n').first.trim(),
        '내 글자',
        reason: 'tile $i (${overlay.packItemId}) dropped my words',
      );
    }
  });

  VideoPreviewWithOverlays preview(WidgetTester tester) =>
      tester.widget(find.byType(VideoPreviewWithOverlays));

  // [short]: the whole text plays, up to the very end of the video.
  Future<void> openWithText(WidgetTester tester, {required bool short}) async {
    await ensureFirebase();
    final fixtures = await Fixtures.create();
    final id = await createProject(
      [await fixtures.landscapeVideo()],
      edit: (project) => project.overlays.add(
        TextOverlay(
          text: 'HELLO',
          start: short
              ? project.duration - const Duration(milliseconds: 1000)
              : Duration.zero,
          end: project.duration,
        ),
      ),
    );
    addTearDown(() async {
      AppNavigator.key.currentState?.popUntil((route) => route.isFirst);
      await Future<void>.delayed(const Duration(seconds: 2));
      await storage.delete(id);
    });
    await openSavedProject(tester, id);
  }

  testWidgets('TP6 the text is still there when its preview ends', (
    tester,
  ) async {
    await openWithText(tester, short: true);
    final overlay = preview(tester).overlays.single;
    await panPlayheadTo(tester, overlay.start.inMilliseconds + 300);
    preview(tester).onOverlayEdit!(overlay);
    await settle(tester, const Duration(seconds: 2));
    await tester.tap(find.text(l10n(tester).textStudioTabTextTemplates).first);
    await settle(tester, const Duration(seconds: 2));

    // The first tiles in the panel all have an outro, so pick by look: moving
    // templates that keep their text, then one whose outro removes it.
    final moving = TextTemplatePackService.instance.catalog.allItems.where(
      (item) => item.fx != null || !item.animation.isNone,
    );
    final staying = moving.where(
      (item) => item.fx?.outro == null && !item.animation.isContinuous,
    );
    final leaving = moving.where((item) => item.fx?.outro != null);
    expect(staying, isNotEmpty);
    for (final item in [
      ...staying.where((i) => i.fx == null).take(3),
      ...staying.where((i) => i.fx != null).take(2),
      ...leaving.take(1),
    ]) {
      final panel = tester.widget<TextStudioPanel>(
        find.byType(TextStudioPanel),
      );
      panel.onChanged(
        preview(tester).overlays.single.copyWith(packItemId: item.id),
      );
      await tester.pump();
      panel.onPackPicked!(overlay.id);
      var sawPlaying = false;
      // Slow phones start late; the app itself gives up after a while.
      final until = DateTime.now().add(const Duration(seconds: 8));
      while (DateTime.now().isBefore(until)) {
        await tester.pump(const Duration(milliseconds: 50));
        final playing = NativeVideoEngine.instance.isPlaying;
        if (sawPlaying && !playing) break;
        sawPlaying |= playing;
      }
      await settle(tester, const Duration(milliseconds: 500));
      final now = preview(tester);
      final text = now.overlays.single;
      final visible = text.isVisibleAt(now.position);
      debugPrint(
        '[TP6] ${text.packItemId} outro=${item.fx?.outro != null} '
        'played=$sawPlaying at=${now.position.inMilliseconds} '
        'text=${text.start.inMilliseconds}-${text.end.inMilliseconds} '
        'visible=$visible',
      );
      expect(text.packItemId, item.id);
      expect(sawPlaying, isTrue, reason: item.id);
      expect(now.isPlaying, isFalse, reason: '${item.id} kept playing');
      if (item.fx?.outro == null) {
        expect(visible, isTrue, reason: item.id);
      } else {
        // Its own outro takes the text away: stops where that is over, give
        // or take a frame.
        expect(
          now.position,
          greaterThan(text.end - const Duration(milliseconds: 34)),
          reason: item.id,
        );
      }
    }
    await screenshot(tester, 'TP6_after_preview');
  });

  testWidgets('TP7 dragging a text stops playback', (tester) async {
    await openWithText(tester, short: false);
    await NativeVideoEngine.instance.play();
    await pumpUntil(
      tester,
      () => preview(tester).isPlaying,
      reason: 'playback started',
    );
    await settle(tester, const Duration(milliseconds: 300));
    final before = preview(tester).overlays.single.offset;
    final gesture = await tester.startGesture(
      tester.getCenter(find.byType(VideoPreviewWithOverlays)),
    );
    for (var i = 0; i < 6; i++) {
      await gesture.moveBy(const Offset(0, 8));
      await tester.pump(const Duration(milliseconds: 30));
    }
    await settle(tester, const Duration(milliseconds: 500));
    expect(NativeVideoEngine.instance.isPlaying, isFalse);
    await gesture.up();
    await settle(tester, const Duration(milliseconds: 500));
    expect(NativeVideoEngine.instance.isPlaying, isFalse);
    expect(preview(tester).overlays.single.offset.dy, greaterThan(before.dy));
  });
}

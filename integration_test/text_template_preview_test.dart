import 'dart:io';

import 'package:aveditor/navigation/app_navigator.dart';
import 'package:aveditor/services/native_video_engine.dart';
import 'package:aveditor/widgets/editor_dock_chrome.dart';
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
}

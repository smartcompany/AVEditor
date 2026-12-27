import 'dart:convert';
import 'dart:io';

import 'package:aveditor/l10n/app_localizations.dart';
import 'package:aveditor/navigation/app_navigator.dart';
import 'package:aveditor/screens/editor_screen.dart';
import 'package:aveditor/services/auto_caption_pass.dart';
import 'package:aveditor/widgets/canvas_ratio_sheet.dart';
import 'package:aveditor/widgets/editor_dock_chrome.dart';
import 'package:aveditor/widgets/timeline_widget.dart';
import 'package:aveditor/widgets/video_preview.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:path/path.dart' as p;
import 'package:path_provider/path_provider.dart';

import 'support/fake_ai.dart';
import 'support/harness.dart';

/// Not a test: walks the real app through the screens used for the store
/// screenshots and writes raw PNGs to `SHOT_OUT` (a host folder).
///
///   flutter test integration_test/store_shots_test.dart -d SIM_ID \
///     --dart-define=SHOT_VIDEO=/abs/talking.mov \
///     --dart-define=SHOT_OUT=/abs/out \
///     --dart-define=SHOT_LOCALE=en-US \  # optional: UI language
///     --dart-define=SHOT_CUES=/abs/cues.json   # optional: captions to show
///
/// SHOT_CUES is `[{"start": 0.5, "end": 3, "text": "…"}]` (seconds). The real
/// AI is never called ([FakeAi]); without the file its made-up Korean
/// captions appear. Uses a saved free run, so there is no ad.
void main() {
  initBinding();
  const video = String.fromEnvironment('SHOT_VIDEO');
  const out = String.fromEnvironment('SHOT_OUT');
  const shotLocale = String.fromEnvironment('SHOT_LOCALE');
  const cuesFile = String.fromEnvironment('SHOT_CUES');

  Future<void> shot(WidgetTester tester, String name) async {
    await settle(tester, const Duration(milliseconds: 600));
    if (Platform.isMacOS) {
      // No in-app capture on macOS: the host script watches the log for this
      // line and captures the window (with screencapture) while we wait.
      debugPrint('[mac-shot] $name');
      await settle(tester, const Duration(seconds: 3));
      return;
    }
    final png = await screenshotBytes(tester, name);
    if (png == null) return;
    await Directory(out).create(recursive: true);
    await File(p.join(out, '$name.png')).writeAsBytes(png);
    debugPrint('[shot] $name');
  }

  /// Pops pushed pages until the editor's own route is on top again.
  Future<void> backToEditor(WidgetTester tester) async {
    for (var i = 0; i < 3; i++) {
      await settle(tester, const Duration(milliseconds: 500));
      final editor = find.byType(EditorScreen, skipOffstage: false);
      final route = ModalRoute.of(tester.element(editor.first));
      if (route?.isCurrent ?? true) return;
      AppNavigator.key.currentState!.pop();
    }
  }

  /// Picking a text look focuses the text again; tuck the keyboard away so
  /// the panel shows.
  Future<void> hideKeyboard(WidgetTester tester) async {
    for (var i = 0; i < 2; i++) {
      final hide = find.byIcon(Icons.keyboard_hide_rounded).hitTestable();
      if (hide.evaluate().isEmpty) return;
      await tester.tap(hide.first);
      await settle(tester, const Duration(seconds: 1));
    }
  }

  testWidgets('store screenshots', (tester) async {
    if (video.isEmpty || (out.isEmpty && !Platform.isMacOS)) {
      markTestSkipped('SHOT_VIDEO / SHOT_OUT not set');
      return;
    }
    if (cuesFile.isNotEmpty) {
      FakeAi.shared.cues = [
        for (final c in jsonDecode(await File(cuesFile).readAsString()) as List)
          (
            start: (c['start'] as num).toDouble(),
            end: (c['end'] as num).toDouble(),
            text: c['text'] as String,
          ),
      ];
    }
    await ensureFirebase();
    if (Platform.isMacOS) {
      await const MethodChannel(
        'aveditor/mac_files',
      ).invokeMethod('debugSetContentSize', {'width': 600.0, 'height': 820.0});
    }
    if (shotLocale.isNotEmpty) {
      final parts = shotLocale.split('-');
      final locale = Locale(parts[0], parts.length > 1 ? parts[1] : null);
      tester.platformDispatcher.localeTestValue = locale;
      tester.platformDispatcher.localesTestValue = [locale];
      addTearDown(tester.platformDispatcher.clearLocaleTestValue);
      addTearDown(tester.platformDispatcher.clearLocalesTestValue);
    }
    final tmp = await getTemporaryDirectory();
    final input = File(p.join(tmp.path, 'store_${p.basename(video)}'));
    if (video.startsWith('asset:')) {
      // macOS sandbox: host files are out of reach, use a bundled asset.
      final data = await rootBundle.load(video.substring('asset:'.length));
      await input.writeAsBytes(data.buffer.asUint8List());
    } else {
      await File(video).copy(input.path);
    }
    final id = await createProject([input.path]);
    await AutoCaptionPass.grant();
    await openSavedProject(tester, id);

    // Editor before captions: the auto captions chip by the clip.
    final chip = find.byKey(const Key('timeline-auto-captions'));
    await panPlayheadTo(tester, 0);
    await pumpUntil(tester, () => chip.evaluate().isNotEmpty, reason: 'chip');
    await shot(tester, 'editor_chip');
    await tester.tap(chip);
    final sheet = find.byKey(const Key('auto-captions-sheet'));
    await pumpUntil(tester, () => sheet.evaluate().isNotEmpty, reason: 'sheet');
    await settle(tester, const Duration(milliseconds: 600));

    await pickSpeechCaptions(tester);

    const styleIndex = int.fromEnvironment('SHOT_STYLE', defaultValue: 6);
    await tester.tap(find.byKey(const Key('auto-captions-setup')));
    final openStyle = find.byKey(const Key('caption-setup-style'));
    await pumpUntil(
      tester,
      () => openStyle.evaluate().isNotEmpty,
      reason: 'range and style screen',
    );
    await settle(tester, const Duration(milliseconds: 600));
    await tester.tap(openStyle);
    final picker = find.byKey(const Key('caption-style-panel'));
    await pumpUntil(
      tester,
      () => picker.evaluate().isNotEmpty,
      reason: 'picker',
    );
    final tiles = find.descendant(
      of: picker,
      matching: find.byType(EditorDockTile),
    );
    await pumpUntil(
      tester,
      () => tiles.evaluate().length > styleIndex,
      reason: 'style tiles',
      timeout: const Duration(seconds: 30),
    );
    await tester.tap(tiles.at(styleIndex));
    await settle(tester, const Duration(seconds: 3));
    await shot(tester, 'style_picker');
    await tester.tap(
      find.descendant(of: picker, matching: find.byIcon(Icons.close_rounded)),
    );
    await pumpUntil(tester, () => picker.evaluate().isEmpty, reason: 'closed');
    await tester.tap(find.byKey(const Key('caption-range-done')));
    await pumpUntil(tester, () => sheet.evaluate().isNotEmpty, reason: 'back');
    await settle(tester, const Duration(milliseconds: 600));
    await shot(tester, 'captions_sheet');

    await tester.tap(find.byKey(const Key('auto-captions-start-pass')));
    final progress = find.byKey(const Key('auto-captions-progress'));
    await pumpUntil(
      tester,
      () => progress.evaluate().isNotEmpty,
      reason: 'progress',
    );
    await shot(tester, 'captions_progress');
    await pumpUntil(
      tester,
      () => progress.evaluate().isEmpty,
      reason: 'captions done',
      timeout: const Duration(minutes: 2),
    );
    await settle(tester, const Duration(seconds: 2));
    await closeCaptionsSavePrompt(tester);
    const heroMs = int.fromEnvironment('SHOT_HERO_MS', defaultValue: 3000);
    await panPlayheadTo(tester, heroMs);
    await shot(tester, 'editor_captions');

    // Edit all texts on one page.
    await panPlayheadTo(tester, 0);
    final editAll = find.byKey(const Key('timeline-edit-all-texts'));
    if (editAll.evaluate().isNotEmpty) {
      await tester.tap(editAll);
      final page = find.byKey(const Key('text-batch-edit'));
      await pumpUntil(tester, () => page.evaluate().isNotEmpty, reason: 'page');
      await shot(tester, 'edit_all_texts');
      await backToEditor(tester);
      await settle(tester, const Duration(seconds: 1));
    }

    // Transition picker on a cut in the middle.
    final total = timelineSegments(
      tester,
    ).fold<int>(0, (sum, s) => sum + s.duration.inMilliseconds);
    await panPlayheadTo(tester, total ~/ 2);
    await splitAtPlayhead(tester);
    await settle(tester, const Duration(seconds: 1));
    final cutMs = timelineSegments(tester).first.duration.inMilliseconds;
    // The split selects the new clip; its trim handle would take the tap.
    final lanes = trackSurface(tester);
    await tapAt(tester, Offset(lanes.center.dx, lanes.bottom - 20));
    await panPlayheadTo(tester, 0);
    await panPlayheadTo(tester, cutMs);
    final surface = trackSurface(tester);
    await tapAt(tester, Offset(surface.center.dx, surface.top + 27));
    final transitionTiles = find.byWidgetPredicate(
      (w) => w.runtimeType.toString() == '_TransitionTile',
    );
    await pumpUntil(
      tester,
      () => transitionTiles.evaluate().length > 2,
      reason: 'transition tiles',
      timeout: const Duration(seconds: 60),
    );
    await tester.tap(transitionTiles.at(2));
    await settle(tester, const Duration(seconds: 2));
    await shot(tester, 'transitions');
    await tester.tap(find.byIcon(Icons.close).last);
    await pumpUntil(
      tester,
      () => find.byType(TimelineWidget).evaluate().isNotEmpty,
      reason: 'timeline back',
    );
    await settle(tester, const Duration(seconds: 1));

    // Music picker.
    await tester.tap(find.byTooltip(l10n(tester).addMusic).first);
    await settle(tester, const Duration(seconds: 4));
    await shot(tester, 'music');
    await backToEditor(tester);
    await settle(tester, const Duration(seconds: 1));

    // New text: type it, pick an effect, then a template.
    await panPlayheadTo(tester, 1500);
    await tester.tap(find.byTooltip(l10n(tester).addText).first);
    await settle(tester, const Duration(seconds: 2));
    const words = String.fromEnvironment('SHOT_TEXT', defaultValue: '나의 여행');
    final preview = find.byType(VideoPreviewWithOverlays);
    await tester.tap(preview);
    await settle(tester, const Duration(seconds: 1));
    final field = find.byType(EditableText);
    if (field.evaluate().isNotEmpty) {
      await tester.enterText(field.first, words);
      await settle(tester, const Duration(milliseconds: 600));
      await hideKeyboard(tester);
    }
    // The keyboard's format bar covers the panel until it slides away.
    final templatesTab = find
        .text(l10n(tester).textStudioTabTextTemplates)
        .hitTestable();
    await pumpUntil(
      tester,
      () => templatesTab.evaluate().isNotEmpty,
      reason: 'text panel tabs',
      timeout: const Duration(seconds: 15),
    );
    final dockTiles = find.byType(EditorDockTile).hitTestable();
    await pumpUntil(
      tester,
      () => dockTiles.evaluate().length > 3,
      reason: 'text effect tiles',
      timeout: const Duration(seconds: 30),
    );
    const effectIndex = int.fromEnvironment('SHOT_EFFECT', defaultValue: 1);
    await tester.tap(dockTiles.at(effectIndex));
    await settle(tester, const Duration(seconds: 3));
    await hideKeyboard(tester);
    await shot(tester, 'text_effects');
    await tester.tap(templatesTab);
    await settle(tester, const Duration(seconds: 2));
    await pumpUntil(
      tester,
      () => dockTiles.evaluate().length > 3,
      reason: 'template tiles',
      timeout: const Duration(seconds: 30),
    );
    const templateIndex = int.fromEnvironment('SHOT_TEMPLATE', defaultValue: 1);
    await tester.tap(dockTiles.at(templateIndex));
    await settle(tester, const Duration(seconds: 4));
    await hideKeyboard(tester);
    await shot(tester, 'text_templates');
    await tester.tap(find.byIcon(Icons.close_rounded).hitTestable().last);
    await pumpUntil(
      tester,
      () => find.byType(TimelineWidget).evaluate().isNotEmpty,
      reason: 'text panel closed',
    );
    await settle(tester, const Duration(seconds: 1));

    // Canvas ratio bar (opened from the ratio label over the preview).
    await panPlayheadTo(tester, 3000);
    await tester.tap(find.text(l10n(tester).canvasRatioOriginal).first);
    await settle(tester, const Duration(seconds: 2));
    await shot(tester, 'canvas_ratio');
    await tester.tap(
      find
          .descendant(
            of: find.byType(CanvasRatioBar),
            matching: find.text(l10n(tester).canvasRatioOriginal),
          )
          .first,
    );
    await settle(tester, const Duration(seconds: 1));

    // Export, then the share screen.
    await panPlayheadTo(tester, heroMs);
    await tester.tap(find.text(l10n(tester).export).first);
    await pumpUntil(
      tester,
      () => find.byKey(const Key('share-play-button')).evaluate().isNotEmpty,
      reason: 'share screen',
      timeout: const Duration(minutes: 3),
    );
    await settle(tester, const Duration(seconds: 2));
    // The rating prompt may cover the share screen.
    final shareContext = tester.element(
      find.byKey(const Key('share-play-button')),
    );
    final later = find.text(AppLocalizations.of(shareContext).reviewPromptNo);
    if (later.evaluate().isNotEmpty) {
      await tester.tap(later);
      await settle(tester, const Duration(seconds: 1));
    }
    await shot(tester, 'share');
  });
}

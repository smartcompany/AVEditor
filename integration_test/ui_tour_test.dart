import 'dart:async';
import 'dart:io';

import 'package:aveditor/main.dart';
import 'package:aveditor/models/text_overlay.dart';
import 'package:aveditor/navigation/app_navigator.dart';
import 'package:aveditor/screens/export_share_screen.dart';
import 'package:aveditor/screens/gallery_picker_screen.dart';
import 'package:aveditor/screens/home_screen.dart';
import 'package:aveditor/screens/paywall_screen.dart';
import 'package:aveditor/screens/settings_screen.dart';
import 'package:aveditor/screens/text_batch_edit_screen.dart';
import 'package:aveditor/screens/tiktok_upload_screen.dart';
import 'package:aveditor/screens/youtube_upload_screen.dart';
import 'package:aveditor/widgets/notification_preference_sheet.dart';
import 'package:aveditor/widgets/timeline_widget.dart';
import 'package:aveditor/widgets/video_preview.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:path/path.dart' as p;
import 'package:path_provider/path_provider.dart';

import 'support/harness.dart';

/// Not a test: opens every main screen and writes a PNG of each to
/// `TOUR_OUT` (a host folder), for checking the design by eye. Run like
/// store_shots_test.dart, with
///   --dart-define=TOUR_VIDEOS=/abs/a.mp4,/abs/b.mp4
///   --dart-define=TOUR_OUT=/abs/out
///   --dart-define=TOUR_LOCALE=en   # optional
///   --dart-define=TOUR_TEXT_SCALE=1.3   # optional
/// Never starts auto captions, so no ad, credit or server AI run is used.
void main() {
  initBinding();
  const videos = String.fromEnvironment('TOUR_VIDEOS');
  const out = String.fromEnvironment('TOUR_OUT');
  const locale = String.fromEnvironment('TOUR_LOCALE');
  const textScale = String.fromEnvironment('TOUR_TEXT_SCALE');

  Future<void> shot(WidgetTester tester, String name) async {
    final png = await screenshotBytes(tester, name);
    if (png == null) return;
    await Directory(out).create(recursive: true);
    await File(p.join(out, '$name.png')).writeAsBytes(png);
    debugPrint('[tour] $name');
  }

  testWidgets('ui tour', (tester) async {
    if (videos.isEmpty || out.isEmpty) {
      markTestSkipped('TOUR_VIDEOS / TOUR_OUT not set');
      return;
    }
    await ensureFirebase();
    final dispatcher = tester.platformDispatcher;
    if (locale.isNotEmpty) {
      dispatcher.localeTestValue = Locale(
        locale,
      ); // ignore: prefer_const_constructors
      dispatcher.localesTestValue = [
        Locale(locale),
      ]; // ignore: prefer_const_constructors
      addTearDown(dispatcher.clearLocaleTestValue);
      addTearDown(dispatcher.clearLocalesTestValue);
    }
    if (textScale.isNotEmpty) {
      dispatcher.textScaleFactorTestValue = double.parse(textScale);
      addTearDown(dispatcher.clearTextScaleFactorTestValue);
    }
    await skipCoachMarks();

    final tmp = await getTemporaryDirectory();
    final inputs = <String>[];
    for (final path in videos.split(',')) {
      final copy = p.join(tmp.path, 'tour_${p.basename(path)}');
      await File(path).copy(copy);
      inputs.add(copy);
    }
    final failures = <String>[];
    void drainErrors(String step) {
      for (
        Object? e = tester.takeException();
        e != null;
        e = tester.takeException()
      ) {
        failures.add('$step: ${'$e'.split('\n').first}');
      }
    }

    /// One broken step must not hide the screens after it.
    Future<void> step(String name, Future<void> Function() body) async {
      try {
        await body();
      } catch (e) {
        failures.add('$name: ${'$e'.split('\n').take(3).join(' ')}');
      }
      drainErrors(name);
    }

    final nav = AppNavigator.key;
    Future<void> page(
      String name,
      Widget screen, {
      int seconds = 3,
    }) => step(name, () async {
      unawaited(
        nav.currentState!.push(MaterialPageRoute<void>(builder: (_) => screen)),
      );
      await settle(tester, Duration(seconds: seconds));
      await shot(tester, name);
      final scroll = find.byType(Scrollable).hitTestable();
      if (scroll.evaluate().isNotEmpty) {
        final state = tester.state<ScrollableState>(scroll.first);
        final max = state.position.maxScrollExtent;
        if (state.position.axis == Axis.vertical && max > 60 && max < 5000) {
          state.position.jumpTo(max);
          await settle(tester, const Duration(seconds: 1));
          await shot(tester, '${name}_end');
        }
      }
      nav.currentState!.pop();
      await settle(tester, const Duration(seconds: 1));
    });

    final projectId = await openEditor(tester, inputs);
    addTearDown(() => storage.delete(projectId));
    final editorRoute = ModalRoute.of(
      tester.element(find.byType(TimelineWidget)),
    )!;
    Future<void> backToEditor() async {
      nav.currentState!.popUntil((r) => r == editorRoute);
      await settle(tester, const Duration(seconds: 1));
    }

    final l = l10n(tester);
    await step('editor', () async {
      await panPlayheadTo(tester, 1500);
      await shot(tester, 'editor');
    });
    await step('editor_clip', () async {
      await selectClipAt(tester, 2000);
      await settle(tester, const Duration(seconds: 1));
      await shot(tester, 'editor_clip_selected');
      final surface = trackSurface(tester);
      await tapAt(tester, Offset(surface.center.dx, surface.bottom - 10));
    });
    await step('captions_sheet', () async {
      await panPlayheadTo(tester, 0);
      await tester.tap(find.byKey(const Key('timeline-auto-captions')));
      await settle(tester, const Duration(seconds: 2));
      await shot(tester, 'captions_sheet');
      final scene = find.byIcon(Icons.landscape_outlined);
      if (scene.evaluate().isNotEmpty) {
        await tester.tap(scene.first);
        await settle(tester, const Duration(seconds: 1));
        await shot(tester, 'captions_sheet_scene');
      }
      await tester.tap(find.byKey(const Key('auto-captions-setup')));
      await settle(tester, const Duration(seconds: 2));
      await shot(tester, 'caption_setup');
      await tester.tap(find.byKey(const Key('caption-setup-style')));
      await settle(tester, const Duration(seconds: 4));
      await shot(tester, 'style_picker');
    });
    await backToEditor();
    for (final (name, tooltip) in [
      ('sticker', l.addSticker),
      ('music', l.addMusic),
    ]) {
      await step(name, () async {
        await tester.tap(find.byTooltip(tooltip).first);
        await settle(tester, const Duration(seconds: 5));
        await shot(tester, name);
        await backToEditor();
        final close = find.byIcon(Icons.close_rounded).hitTestable();
        if (close.evaluate().isNotEmpty) {
          await tester.tap(close.last);
          await settle(tester, const Duration(seconds: 1));
        }
      });
    }
    await step('ratio', () async {
      await tester.tap(find.text(l.canvasRatioOriginal).first);
      await settle(tester, const Duration(seconds: 1));
      await shot(tester, 'ratio');
      await tester.tap(find.byIcon(Icons.close).hitTestable().last);
      await settle(tester, const Duration(seconds: 1));
    });
    await step('transitions', () async {
      final cutMs = timelineSegments(tester).first.duration.inMilliseconds;
      await panPlayheadTo(tester, cutMs);
      final surface = trackSurface(tester);
      await tapAt(tester, Offset(surface.center.dx, surface.top + 27));
      await settle(tester, const Duration(seconds: 6));
      await shot(tester, 'transitions');
      await tester.tap(find.byIcon(Icons.close).hitTestable().last);
      await settle(tester, const Duration(seconds: 1));
    });
    await step('text', () async {
      await panPlayheadTo(tester, 1500);
      await tester.tap(find.byTooltip(l.addText).first);
      await settle(tester, const Duration(seconds: 3));
      await tester.tap(find.byType(VideoPreviewWithOverlays));
      await settle(tester, const Duration(seconds: 1));
      await tester.enterText(find.byType(EditableText).first, 'EasyCut');
      await settle(tester, const Duration(seconds: 1));
      await shot(tester, 'text_keyboard');
      final hide = find.byIcon(Icons.keyboard_hide_rounded).hitTestable();
      if (hide.evaluate().isNotEmpty) {
        await tester.tap(hide.first);
        await settle(tester, const Duration(seconds: 3));
      }
      await shot(tester, 'text_effects');
      final templates = find.text(l.textStudioTabTextTemplates).hitTestable();
      await tester.tap(templates.first);
      await settle(tester, const Duration(seconds: 3));
      await shot(tester, 'text_templates');
      await tester.tap(find.byIcon(Icons.close_rounded).hitTestable().last);
      await settle(tester, const Duration(seconds: 1));
      await shot(tester, 'editor_with_text');
    });
    final texts = find.byType(TimelineWidget).evaluate().isEmpty
        ? const <TextOverlay>[]
        : tester.widget<TimelineWidget>(find.byType(TimelineWidget)).overlays;
    if (texts.isNotEmpty) {
      await page(
        'text_batch',
        TextBatchEditScreen(overlays: texts, onNarration: null),
      );
    }

    await tester.pumpWidget(const AveditorApp());
    nav.currentState!.popUntil((r) => r.isFirst);
    await settle(tester, const Duration(seconds: 3));
    await step('home', () async {
      expect(find.byType(HomeScreen), findsOneWidget);
      await shot(tester, 'home');
    });
    final project = (await storage.load(
      (await storage.listSummaries()).first.id,
    ))!;
    await page('settings', const SettingsScreen());
    await page('paywall', const PaywallScreen(), seconds: 8);
    await page(
      'gallery',
      const GalleryPickerScreen(mode: GalleryPickerMode.editorImport),
    );
    await page(
      'backgrounds',
      const GalleryPickerScreen(mode: GalleryPickerMode.backgrounds),
      seconds: 6,
    );
    await page(
      'share',
      ExportShareScreen(project: project, preparedExportPath: inputs.first),
      seconds: 8,
    );
    await page(
      'youtube',
      YouTubeUploadScreen(
        project: project,
        preparedExportPath: inputs.first,
        videoDuration: const Duration(seconds: 5),
      ),
      seconds: 4,
    );
    await page(
      'tiktok',
      TikTokUploadScreen(
        videoPath: inputs.first,
        project: project,
        videoDuration: const Duration(seconds: 5),
      ),
      seconds: 4,
    );
    await step('notification', () async {
      unawaited(
        showDialog<void>(
          context: nav.currentContext!,
          builder: (_) => const Dialog(
            backgroundColor: Colors.transparent,
            insetPadding: EdgeInsets.symmetric(horizontal: 20, vertical: 24),
            child: NotificationPreferenceSheet(),
          ),
        ),
      );
      await settle(tester, const Duration(seconds: 2));
      await shot(tester, 'notification');
      nav.currentState!.pop();
      await settle(tester, const Duration(seconds: 1));
    });

    for (final f in failures) {
      debugPrint('[tour] FAIL $f');
    }
    expect(failures, isEmpty);
  }, timeout: const Timeout(Duration(minutes: 12)));
}

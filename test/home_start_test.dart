import 'dart:convert';
import 'dart:io';

import 'package:aveditor/l10n/app_localizations.dart';
import 'package:aveditor/screens/auto_cut_start_screen.dart';
import 'package:aveditor/screens/editor_screen.dart';
import 'package:aveditor/screens/home_screen.dart';
import 'package:aveditor/screens/video_cut_screen.dart';
import 'package:aveditor/services/auto_cut/auto_cut_theme_service.dart';
import 'package:aveditor/services/project_storage_service.dart';
import 'package:aveditor/theme/app_theme.dart';
import 'package:aveditor/widgets/home_banner.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'support/editor_channels.dart';

Future<void> _pumpHome(WidgetTester tester) async {
  await tester.pumpWidget(
    MaterialApp(
      theme: AppTheme.dark(),
      locale: const Locale('ko'),
      localizationsDelegates: AppLocalizations.localizationsDelegates,
      supportedLocales: AppLocalizations.supportedLocales,
      home: const HomeScreen(),
    ),
  );
  await tester.pump(const Duration(seconds: 1));
}

Future<void> _tapOnHome(WidgetTester tester, Finder button) async {
  await _pumpHome(tester);
  await tester.ensureVisible(button);
  await tester.tap(button);
  await tester.pump();
  await tester.pump(const Duration(seconds: 1));
}

/// Lets the pages' timers end.
Future<void> _leave(WidgetTester tester) async {
  await tester.pumpWidget(const SizedBox());
  await tester.pump(const Duration(seconds: 5));
}

void main() {
  testWidgets('cut video opens its page', (tester) async {
    SharedPreferences.setMockInitialValues({});
    await _tapOnHome(tester, find.byKey(const Key('home-cut-video')));
    expect(find.byType(VideoCutScreen), findsOneWidget);
    await _leave(tester);
  });

  testWidgets('two big ways to begin, the tools below', (tester) async {
    SharedPreferences.setMockInitialValues({});
    await _tapOnHome(tester, find.byKey(const Key('home-cut-video')));
    Rect place(String key) =>
        tester.getRect(find.byKey(Key(key), skipOffstage: false));
    final newVideo = place('home-new-video');
    final allInOne = place('home-all-in-one');
    expect(newVideo.top, greaterThan(place('home-banner').top));
    expect(allInOne.left, greaterThan(newVideo.right));
    expect(allInOne.size, newVideo.size);
    for (final tool in ['home-auto-cut', 'home-captions', 'home-cut-video']) {
      expect(place(tool).top, greaterThan(newVideo.bottom));
    }
    // Sharing the app stays beside the notices.
    expect(
      place('home-share-app').right,
      lessThanOrEqualTo(place('home-notices').left),
    );
    await _leave(tester);
  });

  testWidgets('no projects yet: a button to caption the first video', (
    tester,
  ) async {
    SharedPreferences.setMockInitialValues({});
    final docs = Directory.systemTemp.createTempSync('home_empty_captions');
    addTearDown(() => docs.deleteSync(recursive: true));
    mockEditorChannels(docs);
    // The tests run on a Mac, where the file panel stands in for the album.
    const panel = MethodChannel('plugins.flutter.io/file_selector');
    var opened = 0;
    final messenger = tester.binding.defaultBinaryMessenger;
    messenger.setMockMethodCallHandler(panel, (call) async {
      opened++;
      return null;
    });
    addTearDown(() => messenger.setMockMethodCallHandler(panel, null));
    final button = find.byKey(const Key('home-empty-captions'));
    await _pumpHome(tester);
    await settleWithFiles(tester);
    expect(button, findsOneWidget);
    // Nothing to list, so no heading for it.
    expect(find.text('프로젝트'), findsNothing);
    await tester.ensureVisible(button);
    await tester.pump();
    await tester.tap(button);
    await settleWithFiles(tester);
    expect(opened, 1);
    await _leave(tester);
  });

  testWidgets(
    'the banner scrolls out of sight and back, without projects',
    (tester) async {
      SharedPreferences.setMockInitialValues({});
      tester.view.physicalSize = const Size(390, 844);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.reset);
      final docs = Directory.systemTemp.createTempSync('home_banner_scroll');
      addTearDown(() => docs.deleteSync(recursive: true));
      mockEditorChannels(docs);
      await _pumpHome(tester);
      await settleWithFiles(tester);
      final newVideo = find.byKey(const Key('home-new-video'));
      final page = find.byType(CustomScrollView);
      Future<double> scroll(double by) async {
        await tester.drag(page, Offset(0, by), warnIfMissed: false);
        await tester.pump(const Duration(seconds: 1));
        await tester.pump(const Duration(seconds: 1));
        return tester.getTopLeft(newVideo).dy;
      }

      final shown = tester.getTopLeft(newVideo).dy;
      expect(shown, greaterThanOrEqualTo(HomeBanner.height));
      // Right under the title's row, and no further.
      expect(await scroll(-600), moreOrLessEquals(56, epsilon: 1));
      expect(await scroll(600), moreOrLessEquals(shown, epsilon: 1));
      // A little is enough, slowly or flicked, both ways.
      expect(await scroll(-40), moreOrLessEquals(56, epsilon: 1));
      expect(await scroll(40), moreOrLessEquals(shown, epsilon: 1));
      for (final (by, end) in [(-30.0, 56.0), (30.0, shown)]) {
        await tester.fling(page, Offset(0, by), 400, warnIfMissed: false);
        await tester.pump();
        await tester.pump(const Duration(milliseconds: 400));
        expect(
          tester.getTopLeft(newVideo).dy,
          moreOrLessEquals(end, epsilon: 2),
        );
      }
      expect(await scroll(-40), moreOrLessEquals(56, epsilon: 1));
      // The banner fades where it stands.
      final banner = find.byKey(const Key('home-banner'));
      double opacity() => tester
          .widget<Opacity>(
            find.ancestor(of: banner, matching: find.byType(Opacity)).first,
          )
          .opacity;
      expect(opacity(), 0);
      expect(await scroll(40), moreOrLessEquals(shown, epsilon: 1));
      expect(opacity(), 1);
      final half = await tester.startGesture(const Offset(195, 800));
      await half.moveBy(const Offset(0, -30));
      await half.moveBy(const Offset(0, -60));
      await tester.pump();
      expect(opacity(), inExclusiveRange(0, 1));
      expect(tester.getTopLeft(banner).dy, 0);
      await half.up();
      await tester.pump();
      await tester.pump(const Duration(seconds: 1));
      expect(opacity(), 0);
      // Pulled much further, and flung: the buttons never move from there.
      final tool = find.byKey(const Key('home-cut-video'));
      final toolTop = tester.getTopLeft(tool).dy;
      final finger = await tester.startGesture(const Offset(195, 800));
      for (var i = 0; i < 10; i++) {
        await finger.moveBy(const Offset(0, -60));
        await tester.pump(const Duration(milliseconds: 16));
        expect(
          tester.getTopLeft(newVideo).dy,
          moreOrLessEquals(56, epsilon: 1),
        );
        expect(
          tester.getTopLeft(tool).dy,
          moreOrLessEquals(toolTop, epsilon: 1),
        );
      }
      await finger.up();
      for (var i = 0; i < 20; i++) {
        await tester.pump(const Duration(milliseconds: 16));
        expect(
          tester.getTopLeft(tool).dy,
          moreOrLessEquals(toolTop, epsilon: 1),
        );
      }
      await _leave(tester);
    },
    variant: TargetPlatformVariant.mobile(),
  );

  testWidgets(
    'with many projects only the banner and the list move',
    (tester) async {
      SharedPreferences.setMockInitialValues({});
      tester.view.physicalSize = const Size(390, 844);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.reset);
      final docs = Directory.systemTemp.createTempSync('home_many_projects');
      addTearDown(() => docs.deleteSync(recursive: true));
      mockEditorChannels(docs);
      final storage = ProjectStorageService(
        rootOverride: Directory('${docs.path}/aveditor'),
      );
      await tester.runAsync(() async {
        for (var i = 0; i < 12; i++) {
          final project = (await storage.load(await storage.createBlank()))!;
          await storage.save(project..name = 'project $i');
        }
      });
      await _pumpHome(tester);
      final newest = find.text('project 11');
      await settleWithFiles(tester, until: newest);
      double top(Finder finder) => tester.getTopLeft(finder).dy;
      final start = [
        for (final key in [
          'home-new-video',
          'home-all-in-one',
          'home-cut-video',
        ])
          find.byKey(Key(key)),
        find.text('프로젝트'),
      ];
      final before = start.map(top).toList();
      // All the way to the last project.
      for (var i = 0; i < 3; i++) {
        await tester.drag(find.byType(CustomScrollView), const Offset(0, -700));
        await tester.pump(const Duration(seconds: 1));
        await tester.pump(const Duration(seconds: 1));
      }
      const gone = HomeBanner.height - 56;
      for (final (i, finder) in start.indexed) {
        expect(top(finder), moreOrLessEquals(before[i] - gone, epsilon: 1));
      }
      expect(newest.hitTestable(), findsNothing);
      expect(find.text('project 0').hitTestable(), findsOneWidget);
      await _leave(tester);
    },
    variant: TargetPlatformVariant.mobile(),
  );

  testWidgets('new video goes to the files, not to an empty project', (
    tester,
  ) async {
    SharedPreferences.setMockInitialValues({});
    final docs = Directory.systemTemp.createTempSync('home_new_video');
    addTearDown(() => docs.deleteSync(recursive: true));
    mockEditorChannels(docs);
    await _tapOnHome(tester, find.byKey(const Key('home-new-video')));
    await settleWithFiles(tester);
    expect(find.byType(EditorScreen, skipOffstage: false), findsNothing);
    await _leave(tester);
  });

  testWidgets('auto cut opens its page', (tester) async {
    SharedPreferences.setMockInitialValues({});
    AutoCutThemeService.shared.useForTest(
      jsonEncode({
        'version': 1,
        'items': [
          {
            'id': 'one',
            'titles': {'en': 'One'},
            'emoji': 'x',
            'colors': ['#000000', '#FFFFFF'],
            'musicGenre': 'happy',
            'clipMs': 2000,
            'transitionIds': <String>[],
            'transitionMs': 300,
            'transitionEvery': 1,
          },
        ],
      }),
    );
    expect(AutoCutThemeService.shared.themes, isNotEmpty);
    await _tapOnHome(tester, find.byKey(const Key('home-auto-cut')));
    expect(find.byType(AutoCutStartScreen), findsOneWidget);
    await _leave(tester);
  });
}

import 'dart:convert';
import 'dart:io';

import 'package:aveditor/l10n/app_localizations.dart';
import 'package:aveditor/l10n/app_localizations_ko.dart';
import 'package:aveditor/screens/auto_cut_start_screen.dart';
import 'package:aveditor/screens/editor_screen.dart';
import 'package:aveditor/screens/home_screen.dart';
import 'package:aveditor/screens/video_cut_screen.dart';
import 'package:aveditor/services/auto_cut/auto_cut_theme_service.dart';
import 'package:aveditor/theme/app_theme.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'support/editor_channels.dart';

Future<void> _tapOnHome(WidgetTester tester, Finder button) async {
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

  testWidgets('new video on top, what makes it for you below, then the tools', (
    tester,
  ) async {
    SharedPreferences.setMockInitialValues({});
    await _tapOnHome(tester, find.byKey(const Key('home-cut-video')));
    Rect place(String key) =>
        tester.getRect(find.byKey(Key(key), skipOffstage: false));
    final newVideo = place('home-new-video');
    final allInOne = place('home-all-in-one');
    final autoCut = place('home-auto-cut');
    expect(allInOne.top, greaterThan(newVideo.bottom));
    expect(allInOne.left, newVideo.left);
    expect(autoCut.right, newVideo.right);
    expect(autoCut.top, allInOne.top);
    expect(autoCut.size, allInOne.size);
    expect(place('home-cut-video').top, greaterThan(allInOne.bottom));
    await _leave(tester);
  });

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
    await _tapOnHome(tester, find.text(AppLocalizationsKo().autoCut));
    expect(find.byType(AutoCutStartScreen), findsOneWidget);
    await _leave(tester);
  });
}

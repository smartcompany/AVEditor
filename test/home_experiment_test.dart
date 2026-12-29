import 'dart:convert';
import 'dart:io';

import 'package:aveditor/l10n/app_localizations.dart';
import 'package:aveditor/l10n/app_localizations_ko.dart';
import 'package:aveditor/screens/auto_cut_start_screen.dart';
import 'package:aveditor/screens/editor_screen.dart';
import 'package:aveditor/screens/home_screen.dart';
import 'package:aveditor/screens/video_cut_screen.dart';
import 'package:aveditor/services/auto_cut/auto_cut_theme_service.dart';
import 'package:aveditor/services/experiment_service.dart';
import 'package:aveditor/theme/app_theme.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'support/editor_channels.dart';

Future<void> _tapOnHome(
  WidgetTester tester, {
  required String test,
  required String variant,
  required Finder button,
}) async {
  ExperimentService.shared.useForTest(
    jsonEncode({
      'items': [
        {'id': test, 'fixed': variant},
      ],
    }),
  );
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
  for (final (variant, menuFirst) in [('menu', true), ('album', false)]) {
    testWidgets('cut video, $variant', (tester) async {
      SharedPreferences.setMockInitialValues({});
      await _tapOnHome(
        tester,
        test: ExperimentService.videoCutIntro,
        variant: variant,
        button: find.byKey(const Key('home-cut-video')),
      );
      expect(
        find.byType(VideoCutScreen),
        menuFirst ? findsOneWidget : findsNothing,
      );
      await _leave(tester);
    });
  }

  for (final (variant, emptyFirst) in [('empty', true), ('album', false)]) {
    testWidgets('new video, $variant', (tester) async {
      SharedPreferences.setMockInitialValues({});
      final docs = Directory.systemTemp.createTempSync('home_new_video');
      addTearDown(() => docs.deleteSync(recursive: true));
      mockEditorChannels(docs);
      await _tapOnHome(
        tester,
        test: ExperimentService.newVideoIntro,
        variant: variant,
        button: find.byKey(const Key('home-new-video')),
      );
      final editor = find.byType(EditorScreen, skipOffstage: false);
      await settleWithFiles(tester, until: emptyFirst ? editor : null);
      expect(editor, emptyFirst ? findsOneWidget : findsNothing);
      await _leave(tester);
    });
  }

  for (final (variant, pageFirst) in [('menu', true), ('album', false)]) {
    testWidgets('auto cut, $variant', (tester) async {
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
      await _tapOnHome(
        tester,
        test: ExperimentService.autoCutIntro,
        variant: variant,
        button: find.text(AppLocalizationsKo().autoCut),
      );
      expect(
        find.byType(AutoCutStartScreen),
        pageFirst ? findsOneWidget : findsNothing,
      );
      await _leave(tester);
    });
  }
}

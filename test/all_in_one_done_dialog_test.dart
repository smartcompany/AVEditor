import 'dart:async';

import 'package:aveditor/l10n/app_localizations.dart';
import 'package:aveditor/theme/app_theme.dart';
import 'package:aveditor/widgets/all_in_one_done_dialog.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';

void main() {
  for (final locale in AppLocalizations.supportedLocales) {
    testWidgets('fits a small phone with large letters: $locale', (
      tester,
    ) async {
      tester.view.physicalSize = const Size(640, 1136);
      tester.view.devicePixelRatio = 2;
      tester.platformDispatcher.textScaleFactorTestValue = 1.5;
      addTearDown(tester.view.reset);
      addTearDown(tester.platformDispatcher.clearTextScaleFactorTestValue);
      final l10n = await AppLocalizations.delegate.load(locale);
      late BuildContext context;
      await tester.pumpWidget(
        MaterialApp(
          theme: AppTheme.dark(),
          locale: locale,
          localizationsDelegates: AppLocalizations.localizationsDelegates,
          supportedLocales: AppLocalizations.supportedLocales,
          home: Builder(
            builder: (c) {
              context = c;
              return const SizedBox();
            },
          ),
        ),
      );
      SharedPreferences.setMockInitialValues({});
      var closed = false;
      unawaited(
        tellAllInOneDone(
          context,
          missing: l10n.allInOneNoSpeech,
          tip: l10n.allInOneMoveCaptions(
            l10n.timelineEditAllTexts,
            l10n.textBatchMoveAll,
          ),
        ).then((_) => closed = true),
      );
      await tester.pumpAndSettle();
      expect(tester.takeException(), isNull);
      expect(closed, isFalse);
      final play = find.byKey(const Key('all-in-one-done-play'));
      await tester.ensureVisible(play);
      await tester.tap(play);
      await tester.pumpAndSettle();
      expect(closed, isTrue);
    });
  }

  testWidgets('not shown again once understood, but for what is missing', (
    tester,
  ) async {
    SharedPreferences.setMockInitialValues({});
    late BuildContext context;
    await tester.pumpWidget(
      MaterialApp(
        theme: AppTheme.dark(),
        locale: const Locale('ko'),
        localizationsDelegates: AppLocalizations.localizationsDelegates,
        supportedLocales: AppLocalizations.supportedLocales,
        home: Builder(
          builder: (c) {
            context = c;
            return const SizedBox();
          },
        ),
      ),
    );
    final button = find.byKey(const Key('all-in-one-done-play'));
    Future<void> tell({String? missing}) async {
      unawaited(tellAllInOneDone(context, missing: missing, tip: '방법'));
      await tester.pumpAndSettle();
    }

    // Closed beside it: comes again.
    await tell();
    expect(find.text('방법'), findsOneWidget);
    await tester.tapAt(const Offset(5, 5));
    await tester.pumpAndSettle();
    await tell();
    expect(find.text('이해했어요'), findsOneWidget);
    await tester.tap(button);
    await tester.pumpAndSettle();

    await tell();
    expect(button, findsNothing);
    await tell(missing: '음악 없음');
    expect(find.text('음악 없음'), findsOneWidget);
    expect(find.text('방법'), findsNothing);
    expect(find.text('영상 보기'), findsOneWidget);
  });
}

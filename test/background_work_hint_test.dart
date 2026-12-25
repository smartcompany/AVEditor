import 'package:aveditor/l10n/app_localizations.dart';
import 'package:aveditor/theme/app_theme.dart';
import 'package:aveditor/widgets/background_work_hint.dart';
import 'package:aveditor/widgets/export_progress_overlay.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

/// While a video exports, the user reads from the start what may stop it.
void main() {
  tearDown(() => BackgroundWorkHint.debugReach = null);

  test('what each system allows', () {
    BackgroundWorkReach ios(String version) =>
        BackgroundWorkReach.of(isIOS: true, osVersion: version);
    expect(ios('Version 26.3 (Build 23D5)'), BackgroundWorkReach.unlocked);
    expect(ios('Version 27.0 (Build 24A1)'), BackgroundWorkReach.unlocked);
    expect(ios('Version 18.6 (Build 22G86)'), BackgroundWorkReach.inApp);
    expect(ios(''), BackgroundWorkReach.inApp);
    expect(
      BackgroundWorkReach.of(isIOS: false, osVersion: '15'),
      BackgroundWorkReach.always,
    );
  });

  Future<void> pumpDock(
    WidgetTester tester, {
    required Locale locale,
    required Size size,
    double textScale = 1,
  }) async {
    final status = ValueNotifier(const ExportStatus(progress: 0));
    addTearDown(status.dispose);
    await tester.pumpWidget(
      MaterialApp(
        locale: locale,
        theme: AppTheme.dark(),
        localizationsDelegates: AppLocalizations.localizationsDelegates,
        supportedLocales: AppLocalizations.supportedLocales,
        home: MediaQuery(
          data: MediaQueryData(textScaler: TextScaler.linear(textScale)),
          child: Center(
            child: SizedBox.fromSize(
              size: size,
              child: ExportDockOverlay(status: status),
            ),
          ),
        ),
      ),
    );
    await tester.pump();
  }

  testWidgets('the export dock says it from the start', (tester) async {
    for (final (reach, text) in [
      (BackgroundWorkReach.always, '다른 앱을 써도 계속돼요.'),
      (BackgroundWorkReach.unlocked, '다른 앱을 써도 계속돼요.\n화면을 잠그면 멈출 수 있어요.'),
      (BackgroundWorkReach.inApp, '다른 앱을 쓰거나 화면을 잠그면 멈출 수 있어요.'),
    ]) {
      BackgroundWorkHint.debugReach = reach;
      await tester.pumpWidget(const SizedBox());
      await pumpDock(
        tester,
        locale: const Locale('ko'),
        size: const Size(375, 300),
      );
      expect(find.text(text), findsOneWidget, reason: reach.name);
    }
  });

  testWidgets('fits small docks and large text in every language', (
    tester,
  ) async {
    BackgroundWorkHint.debugReach = BackgroundWorkReach.unlocked;
    for (final locale in AppLocalizations.supportedLocales) {
      for (final height in [10.0, 60.0, 110.0, 170.0, 210.0, 320.0]) {
        for (final scale in [1.0, 2.0]) {
          await pumpDock(
            tester,
            locale: locale,
            size: Size(320, height),
            textScale: scale,
          );
          expect(tester.takeException(), isNull, reason: '$locale $height');
        }
      }
    }
  });
}

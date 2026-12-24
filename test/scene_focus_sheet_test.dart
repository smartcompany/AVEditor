import 'dart:io';

import 'package:aveditor/l10n/app_localizations.dart';
import 'package:aveditor/services/credit_service.dart';
import 'package:aveditor/theme/app_theme.dart';
import 'package:aveditor/utils/platform_helper.dart';
import 'package:aveditor/widgets/auto_captions_sheet.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';

// Android would open a Play Billing connection there is no plugin for.
final _ios = TargetPlatformVariant.only(TargetPlatform.iOS);

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  late Directory tmp;
  final messenger =
      TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger;

  setUp(() async {
    SharedPreferences.setMockInitialValues({
      'analytics_install_id': 'test-install-0001',
      // A free retry: the sheet then skips the ad preload (no ad plugins).
      'auto_captions_free_pass_tries': 1,
    });
    tmp = await Directory.systemTemp.createTemp('scene_focus_test');
    messenger.setMockMethodCallHandler(
      const MethodChannel('plugins.flutter.io/path_provider'),
      (call) async => tmp.path,
    );
    PlatformHelper.debugSupportsAds = true;
    CreditService.instance.debugSet(
      balance: 100,
      costs: {sceneCaptionsFeatureId: 10},
    );
  });

  tearDown(() async {
    PlatformHelper.debugSupportsAds = null;
    CreditService.instance.debugSet(balance: 0, costs: const {});
    await tmp.delete(recursive: true);
  });

  Future<AutoCaptionOptions?> run(
    WidgetTester tester,
    Future<void> Function() interact,
  ) async {
    AutoCaptionOptions? picked;
    var done = false;
    await tester.pumpWidget(
      MaterialApp(
        locale: const Locale('ko'),
        theme: AppTheme.dark(),
        localizationsDelegates: AppLocalizations.localizationsDelegates,
        supportedLocales: AppLocalizations.supportedLocales,
        home: Builder(
          builder: (context) => Scaffold(
            body: TextButton(
              onPressed: () async {
                picked = await showAutoCaptionsSheet(
                  context,
                  maxMinutes: 10,
                  scene: const SceneCaptionChoice(
                    canUseSpeech: false,
                    startWithScene: true,
                    firstMinutesOnly: null,
                  ),
                );
                done = true;
              },
              child: const Text('open'),
            ),
          ),
        ),
      ),
    );
    await tester.runAsync(() async {
      await tester.tap(find.text('open'));
      for (
        var i = 0;
        i < 40 && find.byKey(const Key('scene-focus')).evaluate().isEmpty;
        i++
      ) {
        await Future<void>.delayed(const Duration(milliseconds: 50));
        await tester.pump();
      }
    });
    await tester.pumpAndSettle();
    await interact();
    final start = find.byKey(const Key('auto-captions-start-pass'));
    await tester.ensureVisible(start);
    await tester.pumpAndSettle();
    await tester.tap(start);
    await tester.runAsync(() async {
      for (var i = 0; i < 40 && !done; i++) {
        await Future<void>.delayed(const Duration(milliseconds: 50));
        await tester.pump();
      }
    });
    await tester.pumpAndSettle();
    expect(done, isTrue);
    return picked;
  }

  testWidgets('the field shows an example as its hint', (tester) async {
    await run(tester, () async {
      expect(find.text('예) 사람들의 행동 위주로'), findsOneWidget);
      expect(find.byKey(const Key('scene-focus-example-0')), findsNothing);
    });
  }, variant: _ios);

  testWidgets('a typed request is trimmed; an empty one sends nothing', (
    tester,
  ) async {
    final typed = await run(tester, () async {
      await tester.enterText(
        find.byKey(const Key('scene-focus')),
        '  강아지 위주로  ',
      );
      await tester.pumpAndSettle();
    });
    expect(typed?.focus, '강아지 위주로');
  }, variant: _ios);

  testWidgets('no request leaves focus null', (tester) async {
    final empty = await run(tester, () async {});
    expect(empty?.focus, isNull);
  }, variant: _ios);
}

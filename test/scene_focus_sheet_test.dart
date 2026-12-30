import 'dart:io';

import 'package:aveditor/l10n/app_localizations.dart';
import 'package:aveditor/models/text_overlay.dart';
import 'package:aveditor/services/auto_caption_service.dart';
import 'package:aveditor/services/credit_service.dart';
import 'package:aveditor/theme/app_theme.dart';
import 'package:aveditor/utils/platform_helper.dart';
import 'package:aveditor/utils/caption_range.dart';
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

  CaptionRange? offered;
  CaptionRange? pickResult;
  final pickedSample = TextOverlay(
    text: 's',
    start: Duration.zero,
    end: const Duration(seconds: 6),
    offset: const Offset(0, -0.5),
  );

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
                picked = await showAutoCaptionOptions(
                  context,
                  range: CaptionRangeChoice(
                    total: const Duration(minutes: 5),
                    here: () => const Duration(minutes: 1),
                    maxMinutes: (_) => 3,
                    payLength: (_, r) => r.length,
                    fits: (_, r) => r.length <= const Duration(minutes: 3),
                    pick: (_, current, _, _) async {
                      offered = current;
                      return (range: pickResult!, sample: pickedSample);
                    },
                  ),
                  scene: const SceneCaptionChoice(canUseSpeech: false),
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

  testWidgets('a picked range is used and what was typed stays', (
    tester,
  ) async {
    const minute = Duration(minutes: 1);
    pickResult = CaptionRange(minute * 2, minute * 3);
    final picked = await run(tester, () async {
      expect(find.text('01:00 – 04:00'), findsOneWidget);
      expect(find.text('한 번에 최대 3분까지 만들 수 있어요.'), findsOneWidget);
      await tester.enterText(find.byKey(const Key('scene-focus')), '강아지');
      final row = find.byKey(const Key('auto-captions-setup'));
      await tester.ensureVisible(row);
      await tester.pumpAndSettle();
      await tester.tap(row);
      // The sheet was opened in real time, so its result arrives in it too.
      await tester.runAsync(() async {
        for (
          var i = 0;
          i < 40 && find.text('02:00 – 03:00').evaluate().isEmpty;
          i++
        ) {
          await Future<void>.delayed(const Duration(milliseconds: 50));
          await tester.pump(const Duration(milliseconds: 50));
        }
      });
      await tester.pumpAndSettle();
      expect(offered, CaptionRange(minute, minute * 4));
      expect(find.text('02:00 – 03:00'), findsOneWidget);
    });
    expect(picked?.range, pickResult);
    expect(picked?.sample, same(pickedSample));
    expect(picked?.focus, '강아지');
  }, variant: _ios);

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

  testWidgets('small phone: options scroll, start and back stay on screen', (
    tester,
  ) async {
    // iPhone 13 mini, with its notch and home indicator.
    tester.view.devicePixelRatio = 1;
    tester.view.physicalSize = const Size(375, 812);
    tester.view.padding = const FakeViewPadding(top: 50, bottom: 34);
    tester.view.viewPadding = const FakeViewPadding(top: 50, bottom: 34);
    addTearDown(tester.view.reset);
    // Larger text makes the scene captions taller than the screen.
    tester.platformDispatcher.textScaleFactorTestValue = 1.3;
    addTearDown(tester.platformDispatcher.clearTextScaleFactorTestValue);
    var closed = false;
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
                await showAutoCaptionOptions(
                  context,
                  range: CaptionRangeChoice(
                    total: const Duration(minutes: 5),
                    here: () => Duration.zero,
                    maxMinutes: (_) => 3,
                    payLength: (_, r) => r.length,
                    fits: (_, r) => r.length <= const Duration(minutes: 3),
                    pick: (_, _, _, _) async => null,
                  ),
                  scene: const SceneCaptionChoice(canUseSpeech: false),
                );
                closed = true;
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
    final start = find.byKey(const Key('auto-captions-start-pass'));
    final back = find.byType(BackButton);
    expect(tester.takeException(), isNull, reason: 'no overflow');
    await tester.drag(find.byType(ListView), const Offset(0, -600));
    await tester.pumpAndSettle();
    expect(start.hitTestable(), findsOneWidget);
    expect(back.hitTestable(), findsOneWidget);
    await tester.tap(back);
    await tester.pumpAndSettle();
    await tester.runAsync(() => Future<void>.delayed(Duration.zero));
    expect(closed, isTrue);
  }, variant: _ios);

  for (final (adMinutes, adPays) in [(3, true), (1, false)]) {
    testWidgets('3 minutes when an ad covers $adMinutes', (tester) async {
      tester.view.devicePixelRatio = 1;
      tester.view.physicalSize = const Size(430, 1400);
      addTearDown(tester.view.reset);
      // No free run left: the pay buttons show.
      SharedPreferences.setMockInitialValues({
        'analytics_install_id': 'test-install-0001',
        'auto_captions_first_free_tries': 0,
      });
      CreditService.instance.debugSet(
        balance: 100,
        costs: {sceneCaptionsFeatureId: 10},
        adLengths: {sceneCaptionsFeatureId: Duration(minutes: adMinutes)},
      );
      AutoCaptionOptions? picked;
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
                  picked = await showAutoCaptionOptions(
                    context,
                    range: CaptionRangeChoice(
                      total: const Duration(minutes: 3),
                      here: () => Duration.zero,
                      maxMinutes: (_) => 3,
                      payLength: (_, r) => r.length,
                      fits: (_, r) => r.length <= const Duration(minutes: 3),
                      pick: (_, _, _, _) async => null,
                    ),
                    scene: const SceneCaptionChoice(canUseSpeech: false),
                  );
                },
                child: const Text('open'),
              ),
            ),
          ),
        ),
      );
      final credits = find.byKey(const Key('auto-captions-start-credits'));
      await tester.runAsync(() async {
        await tester.tap(find.text('open'));
        for (var i = 0; i < 40 && credits.evaluate().isEmpty; i++) {
          await Future<void>.delayed(const Duration(milliseconds: 50));
          await tester.pump();
        }
      });
      await tester.pumpAndSettle();
      expect(
        find.byKey(const Key('auto-captions-start')),
        adPays ? findsOneWidget : findsNothing,
      );
      expect(
        find.text('광고로는 영상 1분까지 만들 수 있어요. 더 길면 크레딧으로 만들어요.'),
        adPays ? findsNothing : findsOneWidget,
      );
      expect(
        find.text('크레딧 ${adPays ? 10 : 30}으로 시작 (잔액 100)'),
        findsOneWidget,
      );
      await tester.tap(credits);
      await tester.runAsync(
        () => Future<void>.delayed(const Duration(milliseconds: 100)),
      );
      await tester.pumpAndSettle();
      expect(picked?.payLength, const Duration(minutes: 3));
    }, variant: _ios);
  }

  for (final (startMode, sound) in [
    (null, true),
    (CaptionMode.scene, true),
    (null, false),
  ]) {
    testWidgets('kinds first: start=$startMode sound=$sound', (tester) async {
      await tester.pumpWidget(
        MaterialApp(
          locale: const Locale('ko'),
          theme: AppTheme.dark(),
          localizationsDelegates: AppLocalizations.localizationsDelegates,
          supportedLocales: AppLocalizations.supportedLocales,
          home: Builder(
            builder: (context) => Scaffold(
              body: TextButton(
                onPressed: () => showAutoCaptionOptions(
                  context,
                  startMode: startMode,
                  range: CaptionRangeChoice(
                    total: const Duration(minutes: 1),
                    here: () => Duration.zero,
                    maxMinutes: (_) => 3,
                    payLength: (_, r) => r.length,
                    fits: (_, _) => true,
                    pick: (_, _, _, _) async => null,
                  ),
                  scene: SceneCaptionChoice(canUseSpeech: sound),
                ),
                child: const Text('open'),
              ),
            ),
          ),
        ),
      );
      final sheet = find.byKey(const Key('auto-captions-sheet'));
      final kinds = find.byKey(const Key('caption-kinds'));
      await tester.runAsync(() async {
        await tester.tap(find.text('open'));
        for (
          var i = 0;
          i < 40 && sheet.evaluate().isEmpty && kinds.evaluate().isEmpty;
          i++
        ) {
          await Future<void>.delayed(const Duration(milliseconds: 50));
          await tester.pump();
        }
      });
      await tester.pumpAndSettle();
      final question = find.text('어떤 자막을 만들까요?');
      final tone = find.byKey(const Key('scene-tone-info'));
      final language = find.byKey(const Key('auto-captions-language'));
      Future<void> tap(Finder finder) => tester.runAsync(() async {
        await tester.tap(finder);
        for (var i = 0; i < 12; i++) {
          await Future<void>.delayed(const Duration(milliseconds: 5));
          await tester.pump(const Duration(milliseconds: 100));
        }
      });
      final back = find.byType(BackButton);
      if (!sound || startMode != null) {
        expect(tone, findsOneWidget, reason: 'nothing to ask');
        await tap(back);
        expect(question, findsNothing);
        expect(sheet, findsNothing);
        return;
      }
      expect(question, findsOneWidget);
      expect(tone, findsNothing);
      await tap(find.text('말소리 받아 적기'));
      expect(question, findsNothing);
      expect(language, findsOneWidget);
      await tap(back);
      expect(question, findsOneWidget, reason: 'back leads to the choice');
      await tap(find.text('AI가 자막 써 주기'));
      expect(tone, findsOneWidget);
      expect(language, findsNothing);
    }, variant: _ios);
  }
}

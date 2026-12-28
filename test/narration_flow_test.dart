import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';

import 'package:aveditor/l10n/app_localizations.dart';
import 'package:aveditor/models/text_overlay.dart';
import 'package:aveditor/screens/text_batch_edit_screen.dart';
import 'package:aveditor/services/ai_run_payment.dart';
import 'package:aveditor/services/auto_caption_service.dart';
import 'package:aveditor/services/credit_service.dart';
import 'package:aveditor/services/narration_service.dart';
import 'package:aveditor/theme/app_theme.dart';
import 'package:aveditor/utils/platform_helper.dart';
import 'package:aveditor/widgets/narration_sheet.dart';
import 'package:aveditor/widgets/premium_export_sheet.dart' show AdUnlockResult;
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:shared_preferences/shared_preferences.dart';

/// One second of 16-bit mono silence at 22.05 kHz.
Uint8List _oneSecondWav() {
  const rate = 22050;
  const data = rate * 2;
  final b = ByteData(44 + data);
  void str(int at, String s) {
    for (var i = 0; i < 4; i++) {
      b.setUint8(at + i, s.codeUnitAt(i));
    }
  }

  str(0, 'RIFF');
  b.setUint32(4, 36 + data, Endian.little);
  str(8, 'WAVE');
  str(12, 'fmt ');
  b.setUint32(16, 16, Endian.little);
  b.setUint16(20, 1, Endian.little);
  b.setUint16(22, 1, Endian.little);
  b.setUint32(24, rate, Endian.little);
  b.setUint32(28, rate * 2, Endian.little);
  b.setUint16(32, 2, Endian.little);
  b.setUint16(34, 16, Endian.little);
  str(36, 'data');
  b.setUint32(40, data, Endian.little);
  return b.buffer.asUint8List();
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  late Directory tmp;
  final speechCalls = <MethodCall>[];
  final messenger =
      TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger;

  setUp(() async {
    SharedPreferences.setMockInitialValues({
      'analytics_install_id': 'test-install-0001',
    });
    tmp = await Directory.systemTemp.createTemp('narration_test');
    speechCalls.clear();
    messenger.setMockMethodCallHandler(
      const MethodChannel('plugins.flutter.io/path_provider'),
      (call) async => tmp.path,
    );
    messenger.setMockMethodCallHandler(
      const MethodChannel('aveditor/speech_synth'),
      (call) async {
        speechCalls.add(call);
        switch (call.method) {
          case 'voices':
            return [
              {
                'id': 'male-1',
                'name': 'Minsu',
                'language': 'ko-KR',
                'gender': 'male',
                'quality': 2,
              },
              {
                'id': 'female-1',
                'name': 'Yuna',
                'language': 'ko-KR',
                'gender': 'female',
                'quality': 1,
              },
            ];
          case 'synthesize':
            final path = (call.arguments as Map)['path'] as String;
            File(path).writeAsBytesSync(_oneSecondWav());
            return true;
        }
        return null;
      },
    );
  });

  tearDown(() async {
    PlatformHelper.debugSupportsAds = null;
    await tmp.delete(recursive: true);
  });

  final a = TextOverlay(
    text: '첫 번째 자막',
    start: const Duration(seconds: 2),
    end: const Duration(seconds: 4),
  );
  final b = TextOverlay(
    text: '두 번째 자막',
    start: const Duration(seconds: 5),
    end: const Duration(seconds: 7),
  );
  final sticker = TextOverlay(
    text: 'sticker',
    kind: OverlayKind.sticker,
    start: Duration.zero,
    end: const Duration(seconds: 1),
  );

  Future<void> open(
    WidgetTester tester,
    List<TextOverlay> overlays,
    Future<int> Function(List<NarrationAudio>) onNarration,
  ) async {
    tester.view.physicalSize = const Size(1170, 2532);
    tester.view.devicePixelRatio = 3;
    addTearDown(tester.view.reset);
    await tester.pumpWidget(
      MaterialApp(
        locale: const Locale('ko'),
        theme: AppTheme.dark(),
        localizationsDelegates: AppLocalizations.localizationsDelegates,
        supportedLocales: AppLocalizations.supportedLocales,
        home: TextBatchEditScreen(overlays: overlays, onNarration: onNarration),
      ),
    );
    await tester.pump();
  }

  Future<void> settle(WidgetTester tester) async {
    for (var i = 0; i < 10; i++) {
      await tester.pump(const Duration(milliseconds: 100));
    }
  }

  testWidgets('device voice speaks each text and hands the clips over', (
    tester,
  ) async {
    List<NarrationAudio>? got;
    await open(tester, [a, b, sticker], (audios) async {
      got = audios;
      return audios.length;
    });
    // Unsaved edits are read as typed.
    await tester.enterText(
      find.byKey(Key('text-batch-field-${b.id}')),
      '고친 자막',
    );
    await tester.tap(find.byKey(const Key('text-batch-narration')));
    await settle(tester);
    expect(find.byKey(const Key('narration-sheet')), findsOneWidget);
    await tester.tap(find.byKey(const Key('narration-gender-male')));
    await tester.pump();

    await tester.runAsync(() async {
      await tester.tap(find.byKey(const Key('narration-start-device')));
      for (var i = 0; i < 40 && got == null; i++) {
        await tester.pump(const Duration(milliseconds: 50));
        await Future<void>.delayed(const Duration(milliseconds: 20));
      }
    });
    await settle(tester);

    expect(got, isNotNull);
    expect(got!.map((x) => x.line.text), ['첫 번째 자막', '고친 자막']);
    expect(got!.map((x) => x.line.start), [a.start, b.start]);
    expect(got!.every((x) => x.duration == const Duration(seconds: 1)), true);
    expect(got!.every((x) => File(x.path).existsSync()), true);
    final synth = speechCalls.where((c) => c.method == 'synthesize').toList();
    expect(synth, hasLength(2));
    expect((synth.first.arguments as Map)['voiceId'], 'male-1');
    expect((synth.first.arguments as Map)['lang'], 'ko');
    expect(find.byKey(const Key('narration-progress')), findsNothing);
    expect(find.text('자막 음성 2개를 오디오 트랙에 넣었어요'), findsOneWidget);
    // The choice is remembered.
    final prefs = await SharedPreferences.getInstance();
    expect(prefs.getString('narration_gender'), 'male');
  });

  for (final (answer, expected) in [('예', true), ('아니요', false)]) {
    testWidgets('after AI captions: voice too? $answer', (tester) async {
      await tester.pumpWidget(
        MaterialApp(
          locale: const Locale('ko'),
          theme: AppTheme.dark(),
          localizationsDelegates: AppLocalizations.localizationsDelegates,
          supportedLocales: AppLocalizations.supportedLocales,
          home: const Scaffold(),
        ),
      );
      final context = tester.element(find.byType(Scaffold));
      final asked = askForNarration(context, '자막 2개를 추가했어요').then((yes) async {
        if (yes) {
          await narrateOverlays(context, [
            a,
            b,
            sticker,
          ], place: (_) async => 0);
        }
        return yes;
      });
      await settle(tester);
      expect(find.text('완성된 자막을 음성으로도 만들까요?'), findsOneWidget);
      expect(find.textContaining('텍스트 목록 편집'), findsOneWidget);
      await tester.tap(find.text(answer));
      await settle(tester);
      expect(find.byKey(const Key('narration-offer')), findsNothing);
      final sheet = find.byKey(const Key('narration-sheet'));
      expect(sheet, expected ? findsOneWidget : findsNothing);
      if (expected) Navigator.of(tester.element(sheet)).pop();
      await settle(tester);
      expect(await asked, expected);
    });
  }

  testWidgets('AI voice offers the ad, or the limit when texts are long', (
    tester,
  ) async {
    PlatformHelper.debugSupportsAds = true;
    await open(tester, [a, b], (_) async => 0);
    await tester.tap(find.byKey(const Key('text-batch-narration')));
    await settle(tester);
    await tester.tap(find.text('AI 음성'));
    await settle(tester);
    expect(find.byKey(const Key('narration-start')), findsOneWidget);
    expect(find.byKey(const Key('narration-start-device')), findsNothing);

    // A text over the AI limit: the limit note instead of the buttons.
    Navigator.of(
      tester.element(find.byKey(const Key('narration-sheet'))),
    ).pop();
    await settle(tester);
    await tester.enterText(
      find.byKey(Key('text-batch-field-${a.id}')),
      'x' * (NarrationService.maxTextChars + 1),
    );
    await tester.tap(find.byKey(const Key('text-batch-narration')));
    await settle(tester);
    await tester.tap(find.text('AI 음성'));
    await settle(tester);
    expect(find.byKey(const Key('narration-cloud-limit')), findsOneWidget);
    expect(find.byKey(const Key('narration-start')), findsNothing);
  });

  test('no voice of that gender: the best voice, pitched for it', () async {
    final calls = <Map<Object?, Object?>>[];
    messenger.setMockMethodCallHandler(
      const MethodChannel('aveditor/speech_synth'),
      (call) async {
        if (call.method == 'voices') {
          return [
            {
              'id': 'unknown-1',
              'name': 'ko-kr-x-ism-local',
              'language': 'ko-KR',
              'gender': '',
              'quality': 400,
            },
          ];
        }
        if (call.method == 'synthesize') {
          final args = call.arguments as Map<Object?, Object?>;
          calls.add(args);
          File(args['path'] as String).writeAsBytesSync(_oneSecondWav());
        }
        return true;
      },
    );
    for (final gender in NarrationGender.values) {
      await NarrationService.instance.previewOnDevice(
        voice: NarrationVoice(gender, NarrationTone.warm),
        text: '안녕하세요',
        outDir: tmp,
      );
    }
    expect(calls.map((c) => c['voiceId']), ['unknown-1', 'unknown-1']);
    expect(calls.map((c) => c['pitch']), [1.0, 0.78]);
    expect(calls.map((c) => c['rate']), [0.95, 0.95]);
  });

  testWidgets('past one ad block only credits pay, times the blocks', (
    tester,
  ) async {
    PlatformHelper.debugSupportsAds = true;
    CreditService.instance.debugSet(
      balance: 100,
      costs: {'ai_narration': 20},
      adLengths: {'ai_narration': const Duration(seconds: 90)},
    );
    addTearDown(
      () => CreditService.instance.debugSet(balance: 0, costs: const {}),
    );
    // About 3 blocks of 90 s: 6 texts of 190 Hangul letters (≈ 30 s each).
    final long = [
      for (var i = 0; i < 6; i++)
        TextOverlay(
          text: '가' * 190,
          start: Duration(seconds: i * 30),
          end: Duration(seconds: i * 30 + 29),
        ),
    ];
    await open(tester, long, (_) async => 0);
    await tester.tap(find.byKey(const Key('text-batch-narration')));
    await settle(tester);
    await tester.tap(find.text('AI 음성'));
    await settle(tester);
    expect(find.byKey(const Key('narration-start')), findsNothing);
    expect(find.text('크레딧 60으로 시작 (잔액 100)'), findsOneWidget);
    expect(
      find.text('광고로는 음성 약 1분 30초까지 만들 수 있어요. 더 길면 크레딧으로 만들어요.'),
      findsOneWidget,
    );
    expect(find.textContaining('예상 길이 약 3분'), findsOneWidget);
  });

  testWidgets('within one ad block the ad and one block of credits', (
    tester,
  ) async {
    PlatformHelper.debugSupportsAds = true;
    CreditService.instance.debugSet(
      balance: 100,
      costs: {'ai_narration': 20},
      adLengths: {'ai_narration': const Duration(seconds: 90)},
    );
    addTearDown(
      () => CreditService.instance.debugSet(balance: 0, costs: const {}),
    );
    await open(tester, [a, b], (_) async => 0);
    await tester.tap(find.byKey(const Key('text-batch-narration')));
    await settle(tester);
    await tester.tap(find.text('AI 음성'));
    await settle(tester);
    expect(find.byKey(const Key('narration-start')), findsOneWidget);
    expect(find.text('크레딧 20으로 시작 (잔액 100)'), findsOneWidget);
    expect(find.text('AI 음성은 음성 1분 30초마다 20 크레딧이에요.'), findsOneWidget);
  });

  for (final watched in [true, false]) {
    testWidgets('AI voice is made while the ad plays (watched: $watched)', (
      tester,
    ) async {
      PlatformHelper.debugSupportsAds = true;
      final ad = AiRunAd.manual();
      debugNarrationAd = () => ad;
      var calls = 0;
      AutoCaptionService.debugClient = () => MockClient((request) async {
        calls++;
        return http.Response(
          jsonEncode({
            'token': 't',
            'clips': [
              for (var i = 0; i < 2; i++) base64Encode(_oneSecondWav()),
            ],
          }),
          200,
        );
      });
      addTearDown(() {
        debugNarrationAd = null;
        AutoCaptionService.debugClient = null;
      });
      var placed = 0;
      await open(tester, [a, b], (audios) async => placed = audios.length);
      await tester.tap(find.byKey(const Key('text-batch-narration')));
      await settle(tester);
      await tester.tap(find.text('AI 음성'));
      await settle(tester);
      await tester.tap(find.byKey(const Key('narration-start')));
      final madeAll = find.textContaining('2 / 2');
      for (var i = 0; i < 150 && madeAll.evaluate().isEmpty; i++) {
        await tester.runAsync(
          () => Future<void>.delayed(const Duration(milliseconds: 20)),
        );
        await tester.pump(const Duration(milliseconds: 100));
      }
      // Made already, but held back until the ad is over.
      expect(calls, 1);
      expect(placed, 0);
      expect(find.byKey(const Key('narration-progress')), findsOneWidget);

      ad.debugClose(
        watched ? AdUnlockResult.unlocked : AdUnlockResult.notFinished,
      );
      await settle(tester);
      expect(placed, watched ? 2 : 0);
      expect(find.byKey(const Key('narration-progress')), findsNothing);
      expect(
        find.text('광고를 끝까지 보면 음성을 만들 수 있어요.'),
        watched ? findsNothing : findsOneWidget,
      );
      await tester.pump(const Duration(seconds: 5));
    });
  }

  testWidgets('no button without a narration handler', (tester) async {
    tester.view.physicalSize = const Size(1170, 2532);
    tester.view.devicePixelRatio = 3;
    addTearDown(tester.view.reset);
    await tester.pumpWidget(
      MaterialApp(
        localizationsDelegates: AppLocalizations.localizationsDelegates,
        supportedLocales: AppLocalizations.supportedLocales,
        home: TextBatchEditScreen(overlays: [a], onNarration: null),
      ),
    );
    expect(find.byKey(const Key('text-batch-narration')), findsNothing);
  });
}

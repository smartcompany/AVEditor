import 'dart:async';
import 'dart:convert';

import 'package:aveditor/l10n/app_localizations.dart';
import 'package:aveditor/l10n/app_localizations_ko.dart';
import 'package:aveditor/models/canvas_ratio.dart';
import 'package:aveditor/models/auto_cut_theme.dart';
import 'package:aveditor/models/clip_segment.dart';
import 'package:aveditor/models/media_asset.dart';
import 'package:aveditor/models/video_project.dart';
import 'package:aveditor/screens/all_in_one_screen.dart';
import 'package:aveditor/screens/home_screen.dart';
import 'package:aveditor/services/ai_retry_pass.dart';
import 'package:aveditor/services/ai_run_payment.dart';
import 'package:aveditor/services/all_in_one/all_in_one_options.dart';
import 'package:aveditor/services/all_in_one/all_in_one_service.dart';
import 'package:aveditor/services/auto_caption_service.dart';
import 'package:aveditor/services/auto_cut/auto_cut_theme_service.dart';
import 'package:aveditor/services/credit_service.dart';
import 'package:aveditor/services/first_free_run.dart';
import 'package:aveditor/theme/app_theme.dart';
import 'package:aveditor/utils/platform_helper.dart';
import 'package:aveditor/widgets/premium_export_sheet.dart' show AdUnlockResult;
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';

/// Stands in for the whole run.
class _FakeService implements AllInOneService {
  _FakeService(this.answer, {this.planned = false, this.asked = false});

  final Future<AllInOneEdit> Function() answer;
  AllInOneOptions? options;
  String? paidWith;
  double? frameHeight;
  var cancelled = false;

  /// The part that costs was begun.
  var reachedPaid = false;

  @override
  final bool planned;
  @override
  final bool asked;

  @override
  void cancel() => cancelled = true;

  @override
  Future<AllInOneEdit> make(
    VideoProject project, {
    required AllInOneOptions options,
    required List<AutoCutTheme> themes,
    required Locale locale,
    required String paidWith,
    required Future<void> paid,
    required double frameHeight,
    required void Function(AllInOnePhase phase, double? progress) onProgress,
  }) async {
    this.options = options;
    this.paidWith = paidWith;
    this.frameHeight = frameHeight;
    onProgress(AllInOnePhase.speaking, 0.5);
    await paid;
    if (cancelled) throw const AutoCaptionCancelled();
    reachedPaid = true;
    return answer();
  }
}

const _edit = AllInOneEdit(
  themeId: 'one',
  assets: [],
  segments: [],
  overlays: [],
  audio: [],
  look: null,
  madeIds: {},
  captionCount: 0,
  hasCaptionList: false,
  missesMusic: false,
  missesVoice: false,
  missesSpeech: false,
);

VideoProject _project(Duration length) => VideoProject(
  id: 'x',
  sourcePath: '/tmp/x/media/v.mp4',
  duration: length,
  mediaAssets: [
    MediaAsset(
      id: 'v',
      fileName: 'media/v.mp4',
      kind: MediaAssetKind.video,
      duration: length,
    ),
  ],
  segments: [ClipSegment(mediaId: 'v', start: Duration.zero, end: length)],
);

void _themes() => AutoCutThemeService.shared.useForTest(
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

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  setUp(() {
    SharedPreferences.setMockInitialValues({
      'analytics_install_id': 'test-install-0001',
    });
    PlatformHelper.debugSupportsAds = true;
    // No store here; it is never heard of again.
    TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
        .setMockMessageHandler(
          'dev.flutter.pigeon.in_app_purchase_android.InAppPurchaseApi'
          '.startConnection',
          (_) => Completer<ByteData?>().future,
        );
    CreditService.instance.debugSet(balance: 30, costs: {'all_in_one': 10});
    _themes();
  });
  tearDown(() {
    PlatformHelper.debugSupportsAds = null;
    debugAllInOneAd = null;
  });

  Future<List<Object?>> open(
    WidgetTester tester,
    AllInOneService service, {
    Locale locale = const Locale('ko'),
    Duration length = const Duration(minutes: 2),
    Size size = const Size(320, 568),
    bool edited = false,
    CanvasRatio canvas = CanvasRatio.original,
    double frameHeight = 1920,
  }) async {
    tester.view
      ..physicalSize = size
      ..devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    final results = <Object?>[];
    await tester.pumpWidget(
      MaterialApp(
        theme: AppTheme.dark(),
        locale: locale,
        localizationsDelegates: AppLocalizations.localizationsDelegates,
        supportedLocales: AppLocalizations.supportedLocales,
        home: Builder(
          builder: (context) => Scaffold(
            body: TextButton(
              onPressed: () async => results.add(
                await Navigator.of(context).push(
                  MaterialPageRoute<AllInOneEdit>(
                    builder: (_) => AllInOneScreen(
                      project: _project(length)..canvas = canvas,
                      frameHeight: frameHeight,
                      edited: edited,
                      service: service,
                    ),
                  ),
                ),
              ),
              child: const Text('open'),
            ),
          ),
        ),
      ),
    );
    await tester.tap(find.text('open'));
    // The balance is asked for on the way in; the real clock lets that fail.
    await tester.runAsync(() async {
      for (var i = 0; i < 40; i++) {
        await Future<void>.delayed(const Duration(milliseconds: 25));
        await tester.pump();
        if (!CreditService.instance.isRefreshing && i > 4) break;
      }
    });
    await tester.pumpAndSettle();
    return results;
  }

  Future<void> openDetails(WidgetTester tester) async {
    await tester.ensureVisible(find.byKey(const Key('all-in-one-details')));
    await tester.pump();
    await tester.tap(find.byKey(const Key('all-in-one-details')));
    await tester.pumpAndSettle();
  }

  for (final locale in AppLocalizations.supportedLocales) {
    testWidgets('every option fits a small phone ($locale)', (tester) async {
      await open(tester, _FakeService(() async => _edit), locale: locale);
      expect(tester.takeException(), isNull);
      await tester.dragUntilVisible(
        find.byKey(const Key('all-in-one-wish')),
        find.byType(ListView),
        const Offset(0, -150),
      );
      await openDetails(tester);
      await tester.dragUntilVisible(
        find.byKey(const Key('all-in-one-captions-at-2')),
        find.byType(ListView),
        const Offset(0, -150),
      );
      expect(tester.takeException(), isNull);
      expect(find.byKey(const Key('all-in-one-start-free')), findsOneWidget);
    });
  }

  testWidgets(
    'choices reach the service, are kept, and the result comes back',
    (tester) async {
      final service = _FakeService(() async => _edit);
      final results = await open(tester, service, size: const Size(400, 1600));
      expect(find.byKey(const Key('all-in-one-title-1')), findsNothing);
      await openDetails(tester);
      await tester.tap(find.byKey(const Key('all-in-one-ratio-1')));
      await tester.tap(find.byKey(const Key('all-in-one-title-1')));
      await tester.tap(find.byKey(const Key('all-in-one-captions-at-0')));
      await tester.tap(find.byKey(const Key('all-in-one-music')));
      await tester.tap(find.byKey(const Key('all-in-one-closing')));
      await tester.tap(find.byKey(const Key('all-in-one-voice-1')));
      await tester.enterText(find.byKey(const Key('all-in-one-wish')), '강아지 ');
      await tester.pumpAndSettle();
      await tester.tap(find.byKey(const Key('all-in-one-start-free')));
      await tester.pumpAndSettle();
      expect(results, [_edit]);
      final options = service.options!;
      expect(options.vertical, isFalse);
      expect(options.titleStays, isFalse);
      expect(options.captionsAt.name, 'top');
      expect(options.music, isFalse);
      expect(options.closing, isFalse);
      expect(options.voice.gender.name, 'male');
      expect(options.wish, '강아지');
      expect(service.paidWith, 'free');
      expect(await FirstFreeRun.allInOne.has(), isFalse);
      final kept = await AllInOneOptions.load();
      expect(
        (kept.vertical, kept.music, kept.closing, kept.wish),
        (false, false, false, ''),
      );
    },
  );

  testWidgets('without its captions there is nothing to read aloud', (
    tester,
  ) async {
    await open(
      tester,
      _FakeService(() async => _edit),
      size: const Size(400, 1600),
    );
    bool reads() => tester
        .widget<Switch>(find.byKey(const Key('all-in-one-narration')))
        .value;
    expect(reads(), isTrue);
    await openDetails(tester);
    final captions = find.byKey(const Key('all-in-one-captions'));
    await tester.tap(captions);
    await tester.pumpAndSettle();
    expect(reads(), isFalse);
    expect(find.byKey(const Key('all-in-one-voice-0')), findsNothing);
    // Wanting it brings its captions back.
    await tester.tap(find.byKey(const Key('all-in-one-narration')));
    await tester.pumpAndSettle();
    expect(reads(), isTrue);
    expect(tester.widget<Switch>(captions).value, isTrue);
  });

  testWidgets('more than an hour can not be started', (tester) async {
    await open(
      tester,
      _FakeService(() async => _edit),
      length: const Duration(minutes: 61),
    );
    expect(find.byKey(const Key('all-in-one-too-long')), findsOneWidget);
    expect(find.byKey(const Key('all-in-one-start-free')), findsNothing);
  });

  testWidgets('credits after the free run; failing before the answer costs '
      'nothing, after it the next is free', (tester) async {
    await FirstFreeRun.allInOne.use();
    final service = _FakeService(
      () async => throw const AutoCaptionException('network'),
    );
    await open(tester, service);
    await tester.tap(find.byKey(const Key('all-in-one-start-credits')));
    await tester.pumpAndSettle();
    expect(service.paidWith, 'credits');
    expect(find.text(AppLocalizationsKo().allInOneOffline), findsOneWidget);
    expect(await AiRetryPass.allInOne.has(), isFalse);
    // Still there, to try again.
    expect(find.byKey(const Key('all-in-one-start-credits')), findsOneWidget);
    await tester.pumpWidget(const SizedBox());

    await open(
      tester,
      _FakeService(() async => throw StateError('disk full'), planned: true),
    );
    await tester.tap(find.byKey(const Key('all-in-one-start-credits')));
    await tester.pumpAndSettle();
    expect(find.text(AppLocalizationsKo().allInOneFailedSaved), findsOneWidget);
    expect(find.byKey(const Key('all-in-one-start-pass')), findsOneWidget);
  });

  /// The free run is used; an ad can pay ([left] times today).
  Future<AiRunAd> withAd({
    int left = 1,
    int perDay = 1,
    int balance = 0,
  }) async {
    await FirstFreeRun.allInOne.use();
    CreditService.instance.debugSet(
      balance: balance,
      costs: {'all_in_one': 5},
      adRuns: {'all_in_one': (perDay: perDay, left: left)},
    );
    final ad = AiRunAd.manual();
    debugAllInOneAd = () => ad;
    return ad;
  }

  const adButton = Key('all-in-one-start');
  final ko = AppLocalizationsKo();

  testWidgets('without credits: the plans lead, the ad below, once a day', (
    tester,
  ) async {
    await withAd();
    await open(tester, _FakeService(() async => _edit));
    final plans = find.byKey(const Key('all-in-one-subscribe'));
    expect(tester.widget(plans), isA<FilledButton>());
    expect(tester.widget(find.byKey(adButton)), isA<OutlinedButton>());
    expect(
      tester.getTopLeft(plans).dy,
      lessThan(tester.getTopLeft(find.byKey(adButton)).dy),
    );
    expect(find.text(ko.allInOneAdNote(1)), findsOneWidget);

    // Today's is used up.
    await withAd(left: 0);
    await tester.pump();
    expect(find.byKey(adButton), findsNothing);
    expect(plans, findsOneWidget);
    expect(find.text(ko.allInOneAdUsed), findsOneWidget);

    // Turned off on the dashboard.
    await withAd(left: 0, perDay: 0);
    await tester.pump();
    expect(find.byKey(const Key('all-in-one-ad-note')), findsNothing);

    // With enough credits they lead.
    await withAd(balance: 5);
    await tester.pump();
    expect(plans, findsNothing);
    expect(
      tester.widget(find.byKey(const Key('all-in-one-start-credits'))),
      isA<FilledButton>(),
    );
    expect(find.byKey(adButton), findsOneWidget);
    // Side by side, each with what it takes.
    expect(
      tester.getCenter(find.byKey(adButton)).dy,
      tester.getCenter(find.byKey(const Key('all-in-one-start-credits'))).dy,
    );
    expect(find.text(ko.allInOneCreditsLeft(5)), findsOneWidget);
    expect(find.text(ko.allInOneAdPerDay(1)), findsOneWidget);
    expect(find.byKey(const Key('all-in-one-ad-note')), findsNothing);
  });

  testWidgets('without a voice its step is left out', (tester) async {
    final going = Completer<AllInOneEdit>();
    await open(tester, _FakeService(() => going.future));
    await tester.tap(find.byKey(const Key('all-in-one-narration')));
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const Key('all-in-one-start-free')));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 400));
    expect(find.byKey(const Key('all-in-one-step-planning')), findsOneWidget);
    expect(find.byKey(const Key('all-in-one-step-speaking')), findsNothing);
    going.complete(_edit);
    await tester.pumpAndSettle();
  });

  for (final locale in AppLocalizations.supportedLocales) {
    testWidgets('at work, and two ways to pay, on a small phone ($locale)', (
      tester,
    ) async {
      tester.platformDispatcher.textScaleFactorTestValue = 1.3;
      addTearDown(tester.platformDispatcher.clearTextScaleFactorTestValue);
      await withAd(balance: 15);
      final going = Completer<AllInOneEdit>();
      await open(tester, _FakeService(() => going.future), locale: locale);
      expect(find.byKey(adButton).hitTestable(), findsOneWidget);
      await tester.tap(find.byKey(const Key('all-in-one-start-credits')));
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 400));
      expect(tester.takeException(), isNull);
      expect(
        find.byKey(const Key('all-in-one-cancel')).hitTestable(),
        findsOneWidget,
      );
      going.complete(_edit);
      await tester.pumpAndSettle();
    });
  }

  testWidgets('the frame of the video to come follows the choice', (
    tester,
  ) async {
    await open(
      tester,
      _FakeService(() async => _edit),
      size: const Size(400, 1000),
      canvas: CanvasRatio.square,
      frameHeight: 1080,
    );
    Size frame() =>
        tester.getSize(find.byKey(const Key('all-in-one-result-frame')));
    final before = frame();
    await tester.tap(find.byKey(const Key('all-in-one-ratio-0')));
    await tester.pumpAndSettle();
    expect(frame().aspectRatio, closeTo(9 / 16, 0.01));
    expect(frame(), isNot(before));
  });

  for (final locale in AppLocalizations.supportedLocales) {
    testWidgets('the ad and its note fit a small phone ($locale)', (
      tester,
    ) async {
      await withAd();
      await open(tester, _FakeService(() async => _edit), locale: locale);
      expect(tester.takeException(), isNull);
      expect(find.byKey(adButton).hitTestable(), findsOneWidget);
    });
  }

  testWidgets('nothing that costs starts before the ad has paid', (
    tester,
  ) async {
    final ad = await withAd();
    final service = _FakeService(() async => _edit);
    final results = await open(tester, service);
    await tester.tap(find.byKey(adButton));
    await tester.pump();
    await tester.pump(const Duration(seconds: 1));
    expect(service.paidWith, 'ad');
    expect(service.reachedPaid, isFalse);
    ad.debugClose(AdUnlockResult.unlocked);
    await tester.pumpAndSettle();
    expect(service.reachedPaid, isTrue);
    expect(results, [_edit]);
    expect(await AiRetryPass.allInOne.has(), isFalse);
  });

  testWidgets('an ad left early costs nothing and gives nothing', (
    tester,
  ) async {
    final ad = await withAd();
    final service = _FakeService(() async => _edit);
    final results = await open(tester, service);
    await tester.tap(find.byKey(adButton));
    await tester.pump();
    ad.debugClose(AdUnlockResult.notFinished);
    await tester.pumpAndSettle();
    expect(service.reachedPaid, isFalse);
    expect(service.cancelled, isTrue);
    expect(results, isEmpty);
    expect(find.text(ko.allInOneAdNotFinished), findsOneWidget);
    expect(await AiRetryPass.allInOne.has(), isFalse);
    expect(find.byKey(adButton), findsOneWidget);
    await tester.pump(const Duration(seconds: 6));
  });

  testWidgets('an ad watched for nothing makes the next one free', (
    tester,
  ) async {
    final ad = await withAd();
    await open(
      tester,
      _FakeService(() async => throw const AutoCaptionException('network')),
    );
    await tester.tap(find.byKey(adButton));
    await tester.pump();
    ad.debugClose(AdUnlockResult.unlocked);
    await tester.pumpAndSettle();
    expect(find.text(ko.allInOneFailedSaved), findsOneWidget);
    expect(find.byKey(const Key('all-in-one-start-pass')), findsOneWidget);
    await tester.pump(const Duration(seconds: 6));
  });

  testWidgets('it can be stopped while the ad is not there yet', (
    tester,
  ) async {
    await withAd();
    final service = _FakeService(() async => _edit);
    await open(tester, service);
    await tester.tap(find.byKey(adButton));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 400));
    await tester.tap(find.byKey(const Key('all-in-one-cancel')));
    await tester.pumpAndSettle();
    expect(service.reachedPaid, isFalse);
    expect(find.byKey(adButton), findsOneWidget);
    expect(find.byType(SnackBar), findsNothing);
  });

  testWidgets('it can be stopped, and not left by accident', (tester) async {
    final going = Completer<AllInOneEdit>();
    final service = _FakeService(() => going.future);
    final results = await open(tester, service);
    await tester.tap(find.byKey(const Key('all-in-one-start-free')));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 400));
    expect(find.byKey(const Key('all-in-one-progress')), findsOneWidget);
    expect(
      find.descendant(
        of: find.byKey(const Key('all-in-one-step-speaking')),
        matching: find.byType(CircularProgressIndicator),
      ),
      findsOneWidget,
    );
    expect(find.byIcon(Icons.check_circle_rounded), findsNWidgets(3));
    await tester.binding.handlePopRoute();
    await tester.pump();
    expect(results, isEmpty);
    await tester.tap(find.byKey(const Key('all-in-one-cancel')));
    expect(service.cancelled, isTrue);
    going.completeError(const AutoCaptionCancelled());
    await tester.pumpAndSettle();
    expect(find.byKey(const Key('all-in-one-start-free')), findsOneWidget);
    expect(find.byType(SnackBar), findsNothing);
  });

  testWidgets('home has its button from the first frame, without credits', (
    tester,
  ) async {
    // Nothing from the server yet, and no credits.
    CreditService.instance.debugSet(balance: 0, costs: const {});
    AutoCutThemeService.shared.useForTest('{"version": 0, "items": []}');
    await tester.pumpWidget(
      MaterialApp(
        theme: AppTheme.dark(),
        locale: const Locale('ko'),
        localizationsDelegates: AppLocalizations.localizationsDelegates,
        supportedLocales: AppLocalizations.supportedLocales,
        home: const HomeScreen(),
      ),
    );
    final button = find.byKey(const Key('home-all-in-one'));
    expect(button, findsOneWidget);
    // Whatever the prices say.
    CreditService.instance.debugSet(balance: 0, costs: {'auto_captions': 2});
    await tester.pump(const Duration(seconds: 1));
    expect(button, findsOneWidget);
    await tester.pumpWidget(const SizedBox());
    await tester.pump(const Duration(seconds: 5));
  });

  testWidgets('offline: says so instead of a way to pay without a price', (
    tester,
  ) async {
    await FirstFreeRun.allInOne.use();
    CreditService.instance.debugSet(balance: 0, costs: const {});
    await open(tester, _FakeService(() async => _edit));
    expect(find.byKey(const Key('all-in-one-retry')), findsOneWidget);
    expect(find.byKey(const Key('all-in-one-start')), findsNothing);
    CreditService.instance.debugSet(balance: 30, costs: {'all_in_one': 10});
    await tester.pump();
    expect(find.byKey(const Key('all-in-one-start-credits')), findsOneWidget);
  });

  testWidgets('offline without themes: does not start or use the free run', (
    tester,
  ) async {
    AutoCutThemeService.shared.useForTest('{"version": 0, "items": []}');
    final service = _FakeService(() async => _edit);
    await open(tester, service);
    await tester.tap(find.byKey(const Key('all-in-one-start-free')));
    await tester.runAsync(
      () => Future<void>.delayed(const Duration(milliseconds: 500)),
    );
    await tester.pumpAndSettle();
    expect(service.paidWith, isNull);
    expect(find.text(AppLocalizationsKo().allInOneOffline), findsOneWidget);
    expect(find.byKey(const Key('all-in-one-start-free')), findsOneWidget);
    await tester.pump(const Duration(seconds: 6));
  });

  testWidgets('upright unless the project has a frame of its own', (
    tester,
  ) async {
    Future<AllInOneOptions> made(CanvasRatio canvas) async {
      await AiRetryPass.allInOne.grant();
      final service = _FakeService(() async => _edit);
      await open(tester, service, edited: true, canvas: canvas);
      expect(
        find.byKey(const Key('all-in-one-ratio-0')),
        canvas == CanvasRatio.vertical ? findsNothing : findsOneWidget,
      );
      await tester.tap(find.byKey(const Key('all-in-one-start-pass')));
      await tester.pumpAndSettle();
      expect(service.frameHeight, 1920);
      return service.options!;
    }

    expect((await made(CanvasRatio.original)).vertical, isTrue);
    expect((await made(CanvasRatio.square)).vertical, isFalse);
    // That was no choice to remember.
    expect((await made(CanvasRatio.original)).vertical, isTrue);
    await made(CanvasRatio.vertical);
  });

  testWidgets('asks for no length, only says how long it gets', (tester) async {
    await open(tester, _FakeService(() async => _edit));
    expect(find.text(ko.allInOneLengthNote), findsOneWidget);
    expect(find.byKey(const Key('all-in-one-length-0')), findsNothing);
    await tester.pumpWidget(const SizedBox());
    await tester.pump(const Duration(seconds: 5));
  });

  testWidgets('opens over a screen that shows the credits', (tester) async {
    await tester.pumpWidget(
      MaterialApp(
        localizationsDelegates: AppLocalizations.localizationsDelegates,
        supportedLocales: AppLocalizations.supportedLocales,
        home: const _CreditsBelow(),
      ),
    );
    await tester.tap(find.byType(TextButton));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 500));
    expect(tester.takeException(), isNull);
    expect(find.byType(AllInOneScreen), findsOneWidget);
    await tester.pumpWidget(const SizedBox());
    await tester.pump(const Duration(seconds: 5));
  });
}

/// Like Home: rebuilds with every change of the credits.
class _CreditsBelow extends StatefulWidget {
  const _CreditsBelow();

  @override
  State<_CreditsBelow> createState() => _CreditsBelowState();
}

class _CreditsBelowState extends State<_CreditsBelow> {
  void _onChanged() => setState(() {});

  @override
  void initState() {
    super.initState();
    CreditService.instance.addListener(_onChanged);
  }

  @override
  void dispose() {
    CreditService.instance.removeListener(_onChanged);
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => TextButton(
    onPressed: () => Navigator.of(context).push(
      MaterialPageRoute<void>(
        builder: (_) => AllInOneScreen(
          project: _project(const Duration(minutes: 2)),
          frameHeight: 640,
          edited: false,
          service: _FakeService(() async => _edit),
        ),
      ),
    ),
    child: const Text('open'),
  );
}

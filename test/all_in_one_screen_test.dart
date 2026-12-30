import 'dart:async';
import 'dart:convert';

import 'package:aveditor/l10n/app_localizations.dart';
import 'package:aveditor/l10n/app_localizations_ko.dart';
import 'package:aveditor/models/auto_cut_theme.dart';
import 'package:aveditor/models/clip_segment.dart';
import 'package:aveditor/models/media_asset.dart';
import 'package:aveditor/models/video_project.dart';
import 'package:aveditor/screens/all_in_one_screen.dart';
import 'package:aveditor/screens/home_screen.dart';
import 'package:aveditor/services/ai_retry_pass.dart';
import 'package:aveditor/services/all_in_one/all_in_one_options.dart';
import 'package:aveditor/services/all_in_one/all_in_one_service.dart';
import 'package:aveditor/services/auto_caption_service.dart';
import 'package:aveditor/services/auto_cut/auto_cut_theme_service.dart';
import 'package:aveditor/services/credit_service.dart';
import 'package:aveditor/services/first_free_run.dart';
import 'package:aveditor/theme/app_theme.dart';
import 'package:aveditor/utils/platform_helper.dart';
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
  var cancelled = false;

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
    required double frameHeight,
    required void Function(AllInOnePhase phase, double? progress) onProgress,
  }) {
    this.options = options;
    this.paidWith = paidWith;
    onProgress(AllInOnePhase.speaking, 0.5);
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
  tearDown(() => PlatformHelper.debugSupportsAds = null);

  Future<List<Object?>> open(
    WidgetTester tester,
    AllInOneService service, {
    Locale locale = const Locale('ko'),
    Duration length = const Duration(minutes: 2),
    Size size = const Size(320, 568),
    bool edited = false,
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
                      project: _project(length),
                      frameHeight: 1920,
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

  for (final locale in AppLocalizations.supportedLocales) {
    testWidgets('every option fits a small phone ($locale)', (tester) async {
      await open(tester, _FakeService(() async => _edit), locale: locale);
      expect(tester.takeException(), isNull);
      await tester.dragUntilVisible(
        find.byKey(const Key('all-in-one-wish')),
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
      await tester.tap(find.byKey(const Key('all-in-one-length-2')));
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
      expect(options.length, AllInOneLength.long);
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
        (kept.length, kept.music, kept.closing, kept.wish),
        (AllInOneLength.long, false, false, ''),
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
    expect(find.byKey(const Key('all-in-one-narration')), findsOneWidget);
    await tester.tap(find.byKey(const Key('all-in-one-captions')));
    await tester.pumpAndSettle();
    expect(find.byKey(const Key('all-in-one-narration')), findsNothing);
    expect(find.byKey(const Key('all-in-one-voice-0')), findsNothing);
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

  testWidgets('it can be stopped, and not left by accident', (tester) async {
    final going = Completer<AllInOneEdit>();
    final service = _FakeService(() => going.future);
    final results = await open(tester, service);
    await tester.tap(find.byKey(const Key('all-in-one-start-free')));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 400));
    expect(find.byKey(const Key('all-in-one-progress')), findsOneWidget);
    expect(find.text('50%'), findsOneWidget);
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

  testWidgets('home has its button once the server sells it', (tester) async {
    CreditService.instance.debugSet(balance: 0, costs: const {});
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
    final button = find.text(AppLocalizationsKo().allInOne);
    expect(button, findsNothing);
    CreditService.instance.debugSet(balance: 0, costs: {'all_in_one': 10});
    await tester.pump();
    expect(button, findsOneWidget);
    await tester.pumpWidget(const SizedBox());
    await tester.pump(const Duration(seconds: 5));
  });

  testWidgets('tells when the clips are shorter than the length', (
    tester,
  ) async {
    await open(
      tester,
      _FakeService(() async => _edit),
      length: const Duration(seconds: 45),
    );
    final note = find.byKey(const Key('all-in-one-short-note'));
    expect(note, findsOneWidget);
    await tester.tap(find.byKey(const Key('all-in-one-length-0')));
    await tester.pump(const Duration(milliseconds: 300));
    expect(note, findsNothing);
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

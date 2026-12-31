import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:aveditor/l10n/app_localizations.dart';
import 'package:aveditor/l10n/app_localizations_ko.dart';
import 'package:aveditor/screens/auto_cut_start_screen.dart';
import 'package:aveditor/screens/home_screen.dart';
import 'package:aveditor/services/auto_cut/auto_cut_theme_service.dart';
import 'package:aveditor/services/credit_service.dart';
import 'package:aveditor/services/experiment_service.dart';
import 'package:aveditor/services/startup_service.dart';
import 'package:aveditor/theme/app_theme.dart';
import 'package:aveditor/widgets/loading_bar.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:share_lib/share_lib.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'support/editor_channels.dart';

final _themes = jsonEncode({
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
});

void main() {
  group('app start', () {
    setUp(() {
      TestWidgetsFlutterBinding.ensureInitialized();
      SharedPreferences.setMockInitialValues({
        'analytics_install_id': 'test-install-0001',
      });
    });

    final paths = <String>[];

    /// Starts anew; [answer] completes the server's answers, null = offline.
    Future<StartupService> start(
      Future<String?> answer, {
      required bool hasTests,
    }) async {
      paths.clear();
      final client = MockClient((request) async {
        paths.add(request.url.path);
        final link = await answer;
        if (link == null) throw const SocketException('offline');
        return http.Response(
          request.url.path == '/api/settings'
              ? jsonEncode({'down_load_url': link})
              : '{"items":[]}',
          200,
        );
      });
      final service = StartupService(
        experiments: ExperimentService(httpClient: client),
        hasTests: hasTests,
      );
      http.runWithClient(() => unawaited(service.ready), () => client);
      await Future<void>.delayed(const Duration(milliseconds: 50));
      return service;
    }

    test('no A/B test: nothing is waited for, only settings asked', () async {
      final first = Completer<String?>();
      final service = await start(first.future, hasTests: false);
      expect(service.isReady, isTrue);
      expect(paths, ['/api/settings']);
      first.complete('https://one');
      await service.hasAds;
      expect(AdService.shared.downloadUrl, 'https://one');
    });

    test('an A/B test: only the first start waits for its screens', () async {
      final first = Completer<String?>();
      final service = await start(first.future, hasTests: true);
      expect(service.isReady, isFalse);
      first.complete('https://one');
      await service.ready;
      await Future<void>.delayed(const Duration(milliseconds: 50));

      final next = await start(Completer<String?>().future, hasTests: true);
      expect(next.isReady, isTrue);
      expect(paths, contains('/api/experiments'));
    });

    test('offline the first time: it opens all the same', () async {
      final service = await start(Future.value(), hasTests: true);
      expect(service.isReady, isTrue);
    });

    test('kept ones that are broken do not keep it from opening', () async {
      SharedPreferences.setMockInitialValues({'experiments': 7});
      final service = await start(Future.value(), hasTests: true);
      expect(service.isReady, isTrue);
    });
  });

  testWidgets('a bar keeps taps away while something loads', (tester) async {
    var taps = 0;
    late BuildContext page;
    await tester.pumpWidget(
      MaterialApp(
        home: Builder(
          builder: (context) {
            page = context;
            return TextButton(
              onPressed: () => taps++,
              child: const Text('tap'),
            );
          },
        ),
      ),
    );
    final work = Completer<int>();
    final result = whileLoading(page, work.future);
    await tester.pump(const Duration(milliseconds: 200));
    await tester.pump(const Duration(milliseconds: 300));
    expect(find.byType(LoadingBar), findsOneWidget);
    await tester.tap(find.text('tap'), warnIfMissed: false);
    expect(taps, 0);
    work.complete(7);
    expect(await result, 7);
    await tester.pumpAndSettle();
    expect(find.byType(LoadingBar), findsNothing);

    // Here already: nothing flashes up.
    final quick = whileLoading(page, Future.value(1));
    await tester.pump();
    expect(await quick, 1);
    await tester.pump(const Duration(seconds: 1));
    expect(find.byType(LoadingBar), findsNothing);
  });

  testWidgets('auto cut is on home from the start, its themes come on a tap', (
    tester,
  ) async {
    SharedPreferences.setMockInitialValues({});
    final docs = Directory.systemTemp.createTempSync('startup_loading');
    addTearDown(() => docs.deleteSync(recursive: true));
    mockEditorChannels(docs);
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
    await tester.pump(const Duration(seconds: 1));
    final l10n = AppLocalizationsKo();
    final button = find.text(l10n.autoCut);
    await tester.tap(button);
    await tester.runAsync(
      () => Future<void>.delayed(const Duration(milliseconds: 300)),
    );
    await tester.pump(const Duration(seconds: 1));
    await tester.pump(const Duration(seconds: 1));
    expect(find.byType(AutoCutStartScreen), findsNothing);
    expect(find.text(l10n.loadFailedOffline), findsOneWidget);

    // Back online: the next tap asks again.
    AutoCutThemeService.shared.useForTest(_themes);
    await tester.tap(button);
    await tester.pump();
    await tester.pump(const Duration(seconds: 1));
    expect(find.byType(AutoCutStartScreen), findsOneWidget);
    await tester.pumpWidget(const SizedBox());
    await tester.pump(const Duration(seconds: 6));
  });

  test(
    'themes: one request for all who ask, none once they are here',
    () async {
      TestWidgetsFlutterBinding.ensureInitialized();
      SharedPreferences.setMockInitialValues({});
      var requests = 0;
      var online = false;
      final service = AutoCutThemeService(
        httpClient: MockClient((_) async {
          requests++;
          return online
              ? http.Response(_themes, 200)
              : http.Response('down', 503);
        }),
      );
      await service.ensureLoaded();
      expect(service.themes, isEmpty);
      online = true;
      await Future.wait([service.ensureLoaded(), service.ensureLoaded()]);
      await service.ensureLoaded();
      expect(service.themes, hasLength(1));
      expect(requests, 2);
    },
  );

  test('credits: asked for when needed, once for all who ask', () async {
    TestWidgetsFlutterBinding.ensureInitialized();
    SharedPreferences.setMockInitialValues({
      'analytics_install_id': 'test-install-0001',
    });
    final paths = <String>[];
    await http.runWithClient(
      () => Future.wait([
        CreditService.instance.refresh(),
        CreditService.instance.ensureInitialized(),
        CreditService.instance.refresh(),
      ]),
      () => MockClient((request) async {
        paths.add(request.url.path);
        return http.Response('down', 503);
      }),
    );
    expect(paths, ['/api/credits/bootstrap']);
  });
}

import 'package:aveditor/l10n/app_localizations.dart';
import 'package:aveditor/theme/app_theme.dart';
import 'package:aveditor/widgets/home_banner.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  Future<List<HomeBannerPage>> pumpBanner(
    WidgetTester tester, {
    Locale locale = const Locale('ko'),
    bool still = false,
  }) async {
    final opened = <HomeBannerPage>[];
    await tester.pumpWidget(
      MaterialApp(
        theme: AppTheme.dark(),
        locale: locale,
        localizationsDelegates: AppLocalizations.localizationsDelegates,
        supportedLocales: AppLocalizations.supportedLocales,
        builder: (context, child) => MediaQuery(
          data: MediaQuery.of(context).copyWith(disableAnimations: still),
          child: child!,
        ),
        home: Scaffold(
          body: Align(
            alignment: Alignment.topCenter,
            child: SizedBox(
              height: HomeBanner.height + 20,
              child: HomeBanner(onOpen: opened.add),
            ),
          ),
        ),
      ),
    );
    await tester.pump();
    return opened;
  }

  Finder on(HomeBannerPage page) =>
      find.byKey(ValueKey('home-banner-${page.name}'));

  /// The stories never stop playing, so wait out a page turn instead.
  Future<void> settle(WidgetTester tester) async {
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 600));
  }

  Future<void> wait(WidgetTester tester) async {
    await tester.pump(HomeBanner.pageTime);
    await settle(tester);
  }

  testWidgets('turns by itself, round and round, and opens what it shows', (
    tester,
  ) async {
    final opened = await pumpBanner(tester);
    for (final page in [...HomeBannerPage.values, HomeBannerPage.allInOne]) {
      expect(on(page), findsOneWidget);
      await wait(tester);
    }
    await tester.tap(on(HomeBannerPage.captions));
    expect(opened, [HomeBannerPage.captions]);
  });

  testWidgets('a touch stops it for good, a swipe still turns it', (
    tester,
  ) async {
    await pumpBanner(tester);
    await tester.drag(
      find.byKey(const Key('home-banner')),
      const Offset(600, 0),
    );
    await settle(tester);
    expect(on(HomeBannerPage.autoCut), findsOneWidget);
    await wait(tester);
    await wait(tester);
    expect(on(HomeBannerPage.autoCut), findsOneWidget);
  });

  testWidgets('stands still for people who turned motion off', (tester) async {
    await pumpBanner(tester, still: true);
    await wait(tester);
    expect(on(HomeBannerPage.allInOne), findsOneWidget);
  });

  /// Whether what [finder] shows can be seen now.
  bool seen(WidgetTester tester, Finder finder) => tester
      .widgetList<Opacity>(
        find.ancestor(of: finder, matching: find.byType(Opacity)),
      )
      .every((o) => o.opacity == 1);

  testWidgets('photos, arrow and result come one after the other', (
    tester,
  ) async {
    await pumpBanner(tester);
    final steps = [
      find.byType(Image).at(0),
      find.byType(Image).at(1),
      find.byType(Image).at(2),
      find.byIcon(Icons.arrow_forward_rounded),
      find.byType(Image).at(3),
      find.text('첫눈 오는 날'),
      find.text('목도리 꽁꽁'),
    ];
    final order = <int>[];
    for (var i = 0; i < 45; i++) {
      for (final (n, step) in steps.indexed) {
        if (!order.contains(n) && seen(tester, step)) order.add(n);
      }
      await tester.pump(const Duration(milliseconds: 100));
    }
    expect(order, [0, 1, 2, 3, 4, 5, 6]);
  });

  testWidgets('captions are written line by line', (tester) async {
    await pumpBanner(tester);
    await wait(tester);
    final first = find.text('안녕하세요!');
    final second = find.text('오늘 진짜 신나요');
    await tester.pump(const Duration(milliseconds: 1000));
    expect(seen(tester, first), isTrue);
    expect(seen(tester, second), isFalse);
    await tester.pump(const Duration(milliseconds: 1500));
    expect(seen(tester, second), isTrue);
  });

  testWidgets('with motion off everything is there at once', (tester) async {
    await pumpBanner(tester, still: true);
    expect(seen(tester, find.text('목도리 꽁꽁')), isTrue);
    expect(tester.hasRunningAnimations, isFalse);
  });

  testWidgets('waits while another page is open', (tester) async {
    await pumpBanner(tester);
    final nav = tester.state<NavigatorState>(find.byType(Navigator));
    nav.push(MaterialPageRoute<void>(builder: (_) => const Scaffold()));
    await settle(tester);
    await wait(tester);
    expect(tester.hasRunningAnimations, isFalse);
    nav.pop();
    await settle(tester);
    expect(on(HomeBannerPage.allInOne), findsOneWidget);
  });

  for (final locale in AppLocalizations.supportedLocales) {
    testWidgets('fits a narrow phone with large text ($locale)', (
      tester,
    ) async {
      tester.view.physicalSize = const Size(320, 568);
      tester.view.devicePixelRatio = 1;
      tester.platformDispatcher.textScaleFactorTestValue = 2;
      addTearDown(tester.view.reset);
      addTearDown(tester.platformDispatcher.clearTextScaleFactorTestValue);
      await pumpBanner(tester, locale: locale);
      for (final _ in HomeBannerPage.values) {
        await wait(tester);
        expect(tester.takeException(), isNull);
      }
    });
  }
}

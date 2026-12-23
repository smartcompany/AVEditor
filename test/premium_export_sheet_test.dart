import 'package:aveditor/l10n/app_localizations.dart';
import 'package:aveditor/models/effect_access_tier.dart';
import 'package:aveditor/services/effect_ad_unlock_service.dart';
import 'package:aveditor/services/premium_usage.dart';
import 'package:aveditor/theme/app_theme.dart';
import 'package:aveditor/utils/platform_helper.dart';
import 'package:aveditor/widgets/premium_export_sheet.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

List<PremiumUse> _uses(int n) => [
  for (var i = 0; i < n; i++)
    PremiumUse(
      kind: PremiumUseKind.text,
      itemId: 'fx$i',
      title: 'Effect $i',
      accessTier: EffectAccessTier.plus,
    ),
];

void main() {
  final unlocks = EffectAdUnlockService.instance;
  setUp(() {
    unlocks.clear();
    // Phone UI (ads) unless a test checks the Mac sheet.
    PlatformHelper.debugSupportsAds = true;
  });
  tearDown(() => PlatformHelper.debugSupportsAds = null);

  Future<List<PremiumExportChoice?>> open(
    WidgetTester tester,
    List<PremiumUse> uses, {
    AdUnlockResult result = AdUnlockResult.unlocked,
    String locale = 'en',
    Size size = const Size(390, 1200),
    bool freeToday = false,
  }) async {
    tester.view.devicePixelRatio = 1;
    tester.view.physicalSize = size;
    addTearDown(tester.view.reset);
    final out = <PremiumExportChoice?>[];
    await tester.pumpWidget(
      MaterialApp(
        theme: AppTheme.dark(),
        locale: Locale(locale),
        localizationsDelegates: AppLocalizations.localizationsDelegates,
        supportedLocales: AppLocalizations.supportedLocales,
        home: Scaffold(
          body: Builder(
            builder: (context) => TextButton(
              onPressed: () async => out.add(
                await showPremiumExportSheet(
                  context,
                  uses: uses,
                  watchAd: () async => result,
                  freeTodayAvailable: freeToday,
                ),
              ),
              child: const Text('open'),
            ),
          ),
        ),
      ),
    );
    await tester.tap(find.text('open'));
    await tester.pumpAndSettle();
    return out;
  }

  testWidgets('5 effects: 3 ads, the other 2 are ready from the start', (
    tester,
  ) async {
    final uses = _uses(5);
    final out = await open(tester, uses);
    expect(find.text('Watch ad to use'), findsNWidgets(3));
    expect(find.text('Ready'), findsNWidgets(2));

    for (var left = 3; left > 0; left--) {
      expect(out, isEmpty);
      expect(find.text('Watch ad to use'), findsNWidgets(left));
      await tester.tap(find.text('Watch ad to use').first);
      await tester.pumpAndSettle();
    }
    expect(out, [PremiumExportChoice.continueWithUnlocks]);
    expect(uses.every(unlocks.isUnlocked), isTrue);
  });

  testWidgets('3 or fewer effects: one ad each, as before', (tester) async {
    final out = await open(tester, _uses(2));
    expect(find.text('Watch ad to use'), findsNWidgets(2));
    expect(find.text('Ready'), findsNothing);
    await tester.tap(find.text('Watch ad to use').first);
    await tester.pumpAndSettle();
    expect(out, isEmpty);
    await tester.tap(find.text('Watch ad to use'));
    await tester.pumpAndSettle();
    expect(out, [PremiumExportChoice.continueWithUnlocks]);
  });

  testWidgets('saving without locked effects does not keep the free ones', (
    tester,
  ) async {
    final uses = _uses(5);
    final out = await open(tester, uses);
    await tester.tap(find.text('Watch ad to use').first);
    await tester.pumpAndSettle();
    await tester.tap(
      find.text("Save without effects you haven't unlocked with an ad"),
    );
    await tester.pumpAndSettle();
    expect(out, [PremiumExportChoice.strip]);
    expect(uses.map(unlocks.isUnlocked), [true, false, false, false, false]);
  });

  testWidgets('an unfinished ad unlocks nothing', (tester) async {
    final uses = _uses(5);
    final out = await open(tester, uses, result: AdUnlockResult.notFinished);
    await tester.tap(find.text('Watch ad to use').first);
    await tester.pumpAndSettle();
    expect(out, isEmpty);
    expect(uses.any(unlocks.isUnlocked), isFalse);
    expect(find.text('Watch ad to use'), findsNWidgets(3));
  });

  testWidgets('Mac (no ads): subscribe or save without, no ad buttons', (
    tester,
  ) async {
    PlatformHelper.debugSupportsAds = false;
    final uses = _uses(5);
    final out = await open(tester, uses);
    expect(find.text('Watch ad to use'), findsNothing);
    expect(find.text('Ready'), findsNothing);
    // Today's free save already used: the sheet says so, no free button.
    expect(
      find.textContaining('Subscribe to save with these effects.'),
      findsOneWidget,
    );
    expect(find.textContaining("today's free save"), findsOneWidget);
    expect(find.byKey(const Key('premium-export-free-today')), findsNothing);
    expect(find.text('Effect 4'), findsOneWidget);
    await tester.tap(find.text('Save without paid effects'));
    await tester.pumpAndSettle();
    expect(out, [PremiumExportChoice.strip]);
    expect(uses.any(unlocks.isUnlocked), isFalse);
  });

  testWidgets('Mac (no ads): free once a day keeps the effects', (
    tester,
  ) async {
    PlatformHelper.debugSupportsAds = false;
    final out = await open(tester, _uses(5), freeToday: true);
    expect(find.text('Watch ad to use'), findsNothing);
    expect(find.text('Subscribe and save'), findsOneWidget);
    await tester.tap(find.byKey(const Key('premium-export-free-today')));
    await tester.pumpAndSettle();
    expect(out, [PremiumExportChoice.freeToday]);
  });

  testWidgets('phone (ads): no daily free button', (tester) async {
    await open(tester, _uses(5), freeToday: true);
    expect(find.byKey(const Key('premium-export-free-today')), findsNothing);
  });

  for (final locale in ['ko', 'en', 'ja', 'zh']) {
    testWidgets('fits a small phone: $locale', (tester) async {
      // The test font draws every glyph a full em wide, about twice the real
      // one; scale it down to compare like with like.
      tester.platformDispatcher.textScaleFactorTestValue = 0.7;
      addTearDown(tester.platformDispatcher.clearTextScaleFactorTestValue);
      await open(tester, _uses(5), locale: locale, size: const Size(375, 667));
      expect(tester.takeException(), isNull);
    });
  }
}

import 'dart:async';
import 'dart:convert';

import 'package:aveditor/l10n/app_localizations.dart';
import 'package:aveditor/services/analytics_service.dart';
import 'package:aveditor/services/credit_service.dart';
import 'package:aveditor/services/pro_service.dart';
import 'package:aveditor/theme/app_theme.dart';
import 'package:aveditor/utils/platform_helper.dart';
import 'package:aveditor/widgets/auto_captions_sheet.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:shared_preferences/shared_preferences.dart';

void main() {
  final credits = CreditService.instance;

  setUp(() async {
    SharedPreferences.setMockInitialValues({
      'analytics_install_id': 'test-install-0001',
    });
    // Real async: the fake clock of testWidgets would never finish it.
    await AnalyticsService.instance.init();
    credits.debugSet(balance: 0, costs: const {'scene_captions': 30});
  });

  test('a store answer updates the balance only when it carries one', () {
    ProService.applyBalanceOf({'planTier': 'plus', 'balance': 100});
    expect(credits.balance, 100);
    ProService.applyBalanceOf({'planTier': 'plus'});
    expect(credits.balance, 100);
  });

  testWidgets('pay buttons wait for the balance, then credits lead', (
    tester,
  ) async {
    await tester.pumpWidget(
      MaterialApp(
        locale: const Locale('ko'),
        theme: AppTheme.dark(),
        localizationsDelegates: AppLocalizations.localizationsDelegates,
        supportedLocales: AppLocalizations.supportedLocales,
        home: Scaffold(
          body: ListenableBuilder(
            listenable: credits,
            builder: (context, _) => Column(
              children: aiPayButtons(
                context,
                context,
                keyPrefix: 'x',
                labels: const AiPayLabels(
                  watchAd: 'ad',
                  subscribeToUse: 'subscribe',
                  subscribersOnly: 'only',
                ),
                featureId: sceneCaptionsFeatureId,
                units: 1,
                adAllowed: true,
                onStart: (_) {},
                hasPass: false,
                onCreditsChanged: () {},
              ),
            ),
          ),
        ),
      ),
    );
    final loading = find.byKey(const Key('x-pay-loading'));
    final payButton = find.byKey(const Key('x-start-credits'));
    final adButton = find.byKey(const Key('x-start'));
    expect(loading, findsNothing);

    final reply = Completer<http.Response>();
    late Future<void> refresh;
    http.runWithClient(
      () => refresh = credits.refresh(),
      () => MockClient((_) => reply.future),
    );
    await tester.pump();
    expect(loading, findsOneWidget);
    expect(payButton, findsNothing);
    expect(adButton, findsNothing);

    reply.complete(http.Response(jsonEncode({'balance': 100}), 200));
    await tester.pump();
    await refresh;
    await tester.pump();
    expect(loading, findsNothing);
    expect(credits.balance, 100);
    if (PlatformHelper.supportsAds) {
      expect(
        tester.getTopLeft(payButton).dy,
        lessThan(tester.getTopLeft(adButton).dy),
      );
    }

    // No answer: the buttons come back with the last known balance.
    http.runWithClient(
      () => refresh = credits.refresh(),
      () => MockClient((_) => Completer<http.Response>().future),
    );
    await tester.pump();
    expect(loading, findsOneWidget);
    await tester.pump(const Duration(seconds: 5));
    await tester.pump();
    expect(loading, findsNothing);
    expect(credits.balance, 100);
  });
}

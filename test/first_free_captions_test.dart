import 'package:aveditor/l10n/app_localizations.dart';
import 'package:aveditor/services/auto_caption_pass.dart';
import 'package:aveditor/services/first_free_captions.dart';
import 'package:aveditor/theme/app_theme.dart';
import 'package:aveditor/utils/platform_helper.dart';
import 'package:aveditor/widgets/auto_captions_sheet.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';

void main() {
  final first = FirstFreeCaptions.shared;

  setUp(() {
    SharedPreferences.setMockInitialValues({});
    PlatformHelper.debugSupportsAds = true;
  });
  tearDown(() => PlatformHelper.debugSupportsAds = null);

  test('free until captions were made', () async {
    expect(await FreeCaptionsRun.next(), FreeCaptionsRun.first);
    await first.use();
    expect(await FreeCaptionsRun.next(), isNull);
  });

  test('a run without captions can be tried again, but not forever', () async {
    await first.failed();
    await first.failed();
    expect(await first.has(), isTrue);
    await first.failed();
    expect(await first.has(), isFalse);
    await first.failed();
    expect(await first.has(), isFalse);
  });

  test('a retry owed for an ad goes first', () async {
    await AutoCaptionPass.grant();
    expect(await FreeCaptionsRun.next(), FreeCaptionsRun.retry);
  });

  test('not on the Mac, where AI is for subscribers', () async {
    PlatformHelper.debugSupportsAds = false;
    expect(await FreeCaptionsRun.next(), isNull);
  });

  for (final locale in AppLocalizations.supportedLocales) {
    testWidgets('only the free button is offered ($locale)', (tester) async {
      final l10n = await AppLocalizations.delegate.load(locale);
      AutoCaptionPayment? paid;
      await tester.pumpWidget(
        MaterialApp(
          locale: locale,
          theme: AppTheme.dark(),
          localizationsDelegates: AppLocalizations.localizationsDelegates,
          supportedLocales: AppLocalizations.supportedLocales,
          home: Scaffold(
            body: Builder(
              builder: (context) => Column(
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
                  onStart: (payment) => paid = payment,
                  freeRun: FreeCaptionsRun.first,
                  onCreditsChanged: () {},
                ),
              ),
            ),
          ),
        ),
      );
      expect(find.byKey(const Key('x-start')), findsNothing);
      expect(find.byKey(const Key('x-start-credits')), findsNothing);
      expect(find.text(l10n.autoCaptionsFirstFreeNote), findsOneWidget);
      await tester.tap(find.byKey(const Key('x-start-free')));
      expect(paid, AutoCaptionPayment.free);
    });
  }
}

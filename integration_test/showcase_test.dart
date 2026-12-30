import 'dart:io';

import 'package:aveditor/l10n/app_localizations.dart';
import 'package:aveditor/main.dart';
import 'package:aveditor/models/showcase_clip.dart';
import 'package:aveditor/navigation/app_navigator.dart';
import 'package:aveditor/screens/editor_screen.dart';
import 'package:aveditor/screens/gallery_picker_screen.dart';
import 'package:aveditor/services/app_settings_service.dart';
import 'package:aveditor/theme/app_theme.dart';
import 'package:aveditor/widgets/editor_onboarding_overlay.dart';
import 'package:aveditor/widgets/home_showcase.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

import 'support/harness.dart';

const _captionMine = Key('home-showcase-caption-mine');
const _sheet = Key('auto-captions-sheet');

/// First-run home showcase (S1) and "caption my video" from it (S2).
/// S2 needs an app without projects, Photos access and a video in the library.
void main() {
  initBinding();

  setUpAll(ensureFirebase);

  for (final locale in AppLocalizations.supportedLocales) {
    testWidgets('S1 showcase card plays with captions ($locale)', (
      tester,
    ) async {
      final l10n = await AppLocalizations.delegate.load(locale);
      final texts = [
        l10n.showcaseCaption1,
        l10n.showcaseCaption2,
        l10n.showcaseCaption3,
      ];
      var tapped = false;
      await tester.pumpWidget(
        MaterialApp(
          theme: AppTheme.dark(),
          locale: locale,
          localizationsDelegates: AppLocalizations.localizationsDelegates,
          supportedLocales: AppLocalizations.supportedLocales,
          home: Scaffold(
            body: Padding(
              padding: const EdgeInsets.all(20),
              child: Center(
                child: HomeShowcase(
                  key: ValueKey(locale),
                  title: l10n.homeShowcaseTitle,
                  body: l10n.homeShowcaseBody,
                  buttonLabel: l10n.homeShowcaseCaptionMine,
                  badge: l10n.homeShowcaseBadge,
                  cues: ShowcaseClip.cues(texts),
                  onCaptionMine: () => tapped = true,
                ),
              ),
            ),
          ),
        ),
      );
      await pumpUntil(
        tester,
        () => find.text(texts.first).evaluate().isNotEmpty,
        reason: 'first caption while the clip plays',
      );
      await screenshot(tester, 'S1_showcase_$locale');
      await pumpUntil(
        tester,
        () => find.text(texts[1]).evaluate().isNotEmpty,
        reason: 'caption follows the clip',
        timeout: const Duration(seconds: 8),
      );
      await tester.tap(find.byKey(_captionMine));
      expect(tapped, isTrue);
    });
  }

  testWidgets('S2 card, own gallery, editor with the captions sheet open', (
    tester,
  ) async {
    if (Platform.isAndroid) {
      markTestSkipped('Android picks in the system photo picker');
      return;
    }
    expect(
      await storage.listSummaries(),
      isEmpty,
      reason: 'the card shows only without projects',
    );
    // A real first run: the editor tour has not been seen yet.
    await const AppSettingsService().setSeenEditorOnboarding(false);
    await const AppSettingsService().setSeenNotificationPrefPrompt();
    await tester.pumpWidget(const AveditorApp());
    await pumpUntil(
      tester,
      () => find.byKey(_captionMine).evaluate().isNotEmpty,
      reason: 'showcase card on home',
    );
    await settle(tester, const Duration(seconds: 1));
    await screenshot(tester, 'S2_home');
    await tester.tap(find.byKey(_captionMine));

    final preview0 = find.byKey(const ValueKey('gallery-preview-0'));
    await pumpUntil(
      tester,
      () => preview0.evaluate().isNotEmpty,
      reason: 'own gallery',
    );
    // Leaving without a pick returns to the card, no project.
    AppNavigator.key.currentState!.pop();
    await settle(tester, const Duration(seconds: 1));
    expect(find.byKey(_captionMine), findsOneWidget);
    expect(await storage.listSummaries(), isEmpty);

    await tester.tap(find.byKey(_captionMine));
    await pumpUntil(
      tester,
      () => preview0.evaluate().isNotEmpty,
      reason: 'own gallery again',
    );
    await settle(tester, const Duration(seconds: 1));
    final side = tester.getSize(find.byType(GridView)).width / 3;
    final corner = tester.getRect(preview0);
    await tester.tapAt(
      Offset(corner.right - side / 2, corner.top + side / 2),
    );
    await settle(tester, const Duration(milliseconds: 400));
    await tester.tap(
      find.descendant(
        of: find.byType(GalleryPickerScreen),
        matching: find.byType(FilledButton),
      ).last,
    );

    await pumpUntil(
      tester,
      () => find.byKey(_sheet).evaluate().isNotEmpty,
      reason: 'captions sheet opens by itself',
      timeout: const Duration(seconds: 40),
    );
    await settle(tester, const Duration(seconds: 2));
    // Scene captions first, the tour not on top, nothing started.
    expect(find.byKey(const Key('scene-tone-info')), findsOneWidget);
    expect(find.byType(EditorOnboardingOverlay), findsNothing);
    final saved = await storage.listSummaries();
    expect(saved, hasLength(1));
    expect((await loadSaved(saved.first.id)).overlays, isEmpty);
    await screenshot(tester, 'S2_captions_sheet');

    // Closing the sheet: the first-run tour takes its turn.
    Navigator.of(tester.element(find.byKey(_sheet))).pop();
    await pumpUntil(
      tester,
      () => find.byType(EditorOnboardingOverlay).evaluate().isNotEmpty,
      reason: 'editor tour after the sheet',
    );
    expect(find.byKey(_sheet), findsNothing);
    await screenshot(tester, 'S2_tour_after');

    // Opened the normal way, the sheet stays closed.
    await pushEditor(tester, saved.first.id);
    await settle(tester, const Duration(seconds: 1));
    expect(find.byType(EditorScreen), findsOneWidget);
    expect(find.byKey(_sheet), findsNothing);
  });
}

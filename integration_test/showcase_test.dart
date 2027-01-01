import 'dart:io';

import 'package:aveditor/main.dart';
import 'package:aveditor/navigation/app_navigator.dart';
import 'package:aveditor/screens/editor_screen.dart';
import 'package:aveditor/screens/gallery_picker_screen.dart';
import 'package:aveditor/services/app_settings_service.dart';
import 'package:aveditor/widgets/editor_onboarding_overlay.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

import 'support/harness.dart';

const _captions = Key('home-captions');
const _sheet = Key('auto-captions-sheet');

/// "AI captions" on Home (S2). It needs an app without projects, Photos access and a video in the library.
void main() {
  initBinding();

  setUpAll(ensureFirebase);

  testWidgets(
    'S2 AI captions on home, own gallery, editor with the captions sheet open',
    (tester) async {
      if (Platform.isAndroid) {
        markTestSkipped('Android picks in the system photo picker');
        return;
      }
      expect(await storage.listSummaries(), isEmpty, reason: 'a first run');
      // A real first run: the editor tour has not been seen yet.
      await const AppSettingsService().setSeenEditorOnboarding(false);
      await const AppSettingsService().setSeenNotificationPrefPrompt();
      await tester.pumpWidget(const AveditorApp());
      await pumpUntil(
        tester,
        () => find.byKey(_captions).evaluate().isNotEmpty,
        reason: 'AI captions on home',
      );
      await settle(tester, const Duration(seconds: 1));
      await screenshot(tester, 'S2_home');
      await tester.tap(find.byKey(_captions));

      final preview0 = find.byKey(const ValueKey('gallery-preview-0'));
      await pumpUntil(
        tester,
        () => preview0.evaluate().isNotEmpty,
        reason: 'own gallery',
      );
      // Leaving without a pick returns to home, no project.
      AppNavigator.key.currentState!.pop();
      await settle(tester, const Duration(seconds: 1));
      expect(find.byKey(_captions), findsOneWidget);
      expect(await storage.listSummaries(), isEmpty);

      await tester.tap(find.byKey(_captions));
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
        find
            .descendant(
              of: find.byType(GalleryPickerScreen),
              matching: find.byType(FilledButton),
            )
            .last,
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
    },
  );
}

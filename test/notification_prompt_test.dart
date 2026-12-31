import 'dart:async';

import 'package:aveditor/l10n/app_localizations.dart';
import 'package:aveditor/services/app_settings_service.dart';
import 'package:aveditor/theme/app_theme.dart';
import 'package:aveditor/widgets/notification_prompt.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';

void main() {
  for (final answer in ['allow', 'later']) {
    testWidgets('asked after the first export only, and once: $answer', (
      tester,
    ) async {
      SharedPreferences.setMockInitialValues({});
      const settings = AppSettingsService();
      late BuildContext home;
      await tester.pumpWidget(
        MaterialApp(
          theme: AppTheme.dark(),
          localizationsDelegates: AppLocalizations.localizationsDelegates,
          supportedLocales: AppLocalizations.supportedLocales,
          home: Builder(
            builder: (context) {
              home = context;
              return const Scaffold();
            },
          ),
        ),
      );
      final question = find.byKey(const Key('notification-prompt'));
      Future<void> comeBack() async {
        unawaited(NotificationPrompt.ensurePrompted(home));
        for (var i = 0; i < 5; i++) {
          await tester.pump(const Duration(milliseconds: 100));
        }
      }

      await comeBack();
      expect(question, findsNothing);
      // Not counted as asked.
      expect(await settings.hasSeenNotificationPrefPrompt(), isFalse);

      await settings.markVideoExported();
      await comeBack();
      expect(question, findsOneWidget);
      // Small: the kinds are chosen in Settings.
      final popup = find
          .descendant(of: question, matching: find.byType(Material))
          .first;
      expect(find.byType(Switch), findsNothing);
      expect(tester.getSize(popup).height, lessThan(320));
      await tester.tap(find.byKey(Key('notification-prompt-$answer')));
      await tester.pumpAndSettle();
      expect(await settings.hasSeenNotificationPrefPrompt(), isTrue);
      expect(await settings.getNotificationMasterEnabled(), answer == 'allow');
      expect(await settings.getNotificationDraftEnabled(), isTrue);

      await comeBack();
      expect(question, findsNothing);
    });
  }
}

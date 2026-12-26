import 'package:aveditor/services/notification_access.dart';
import 'package:aveditor/services/retention_notification_service.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';

void main() {
  DraftReminderStep step({
    bool wanted = true,
    bool promptSeen = false,
    NotificationAccess? access = NotificationAccess.undecided,
    bool isIOS = true,
    bool away = false,
  }) => RetentionNotificationService.draftReminderStep(
    wanted: wanted,
    promptSeen: promptSeen,
    access: access,
    isIOS: isIOS,
    away: away,
  );

  test('iPhone, never asked: quiet delivery, also when the app is left', () {
    expect(step(away: true), DraftReminderStep.askQuietly);
    expect(step(), DraftReminderStep.askQuietly);
  });

  test('turned off or refused: no reminder', () {
    for (final away in [true, false]) {
      expect(step(wanted: false, away: away), DraftReminderStep.none);
      expect(
        step(
          wanted: false,
          access: NotificationAccess.allowed,
          away: away,
        ),
        DraftReminderStep.none,
      );
      expect(
        step(access: NotificationAccess.denied, away: away),
        DraftReminderStep.none,
      );
    }
  });

  test('already allowed: scheduled on both ways out', () {
    for (final access in [
      NotificationAccess.allowed,
      NotificationAccess.quiet,
    ]) {
      expect(step(access: access, away: true), DraftReminderStep.schedule);
      expect(step(access: access), DraftReminderStep.schedule);
    }
  });

  test('Android never shows a dialog while the app is being left', () {
    expect(step(isIOS: false, away: true), DraftReminderStep.none);
    expect(
      step(isIOS: false, away: true, promptSeen: true),
      DraftReminderStep.none,
    );
    expect(step(isIOS: false), DraftReminderStep.afterPrompt);
    expect(step(isIOS: false, promptSeen: true), DraftReminderStep.ask);
  });

  test('the permission is logged only when it changes', () async {
    SharedPreferences.setMockInitialValues({});
    final logged = <String>[];
    final print = debugPrint;
    debugPrint = (message, {wrapWidth}) {
      if (message!.contains('notification_permission')) logged.add(message);
    };
    addTearDown(() => debugPrint = print);
    final access = NotificationAccessService.shared;
    await access.reportState(NotificationAccess.undecided, 'app_open');
    await access.reportState(NotificationAccess.undecided, 'app_open');
    await access.reportState(NotificationAccess.quiet, 'quiet');
    debugPrint = print;
    expect(logged, hasLength(2));
    expect(logged.first, contains('state: undecided'));
    expect(logged.last, contains('state: quiet, before: undecided'));
  });
}

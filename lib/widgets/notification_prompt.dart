import 'package:aveditor/l10n/l10n_extensions.dart';
import 'package:aveditor/models/push_notification_category.dart';
import 'package:aveditor/services/analytics_service.dart';
import 'package:aveditor/services/app_settings_service.dart';
import 'package:aveditor/services/fcm_push_service.dart';
import 'package:aveditor/services/retention_notification_service.dart';
import 'package:flutter/material.dart';

/// Soft pre-permission: a small popup on Home; only a yes brings up the
/// question of the phone itself. Which kinds to get is chosen in Settings.
abstract final class NotificationPrompt {
  /// Shows once when returning from the editor to Home, not before the first
  /// video has been exported: people who only look around all refuse. No-ops if
  /// already seen (also marked when the user changes Settings → Notifications).
  static Future<void> ensurePrompted(BuildContext context) async {
    const settings = AppSettingsService();
    if (await settings.hasSeenNotificationPrefPrompt()) return;
    if (!await settings.hasExportedVideo()) return;
    if (!context.mounted) return;

    // Wait one frame so the editor route is fully gone before presenting.
    await Future<void>.delayed(const Duration(milliseconds: 50));
    if (!context.mounted) return;
    await WidgetsBinding.instance.endOfFrame;
    if (!context.mounted) return;

    AnalyticsService.instance.log('notification_prompt_shown');
    final allowed = await ask(context);
    AnalyticsService.instance.log('notification_prompt_answer', {
      'answer': switch (allowed) {
        true => 'allow',
        false => 'later',
        null => 'dismiss',
      },
    });
    await settings.setNotificationMasterEnabled(allowed ?? false);
    await settings.setSeenNotificationPrefPrompt();
    final reminders = RetentionNotificationService.instance;
    if (allowed ?? false) {
      await reminders.requestPermissionIfNeeded();
    } else {
      // Defer: no OS dialog, muted until Settings.
      await reminders.applyPreferenceChange();
    }
    await FcmPushService.instance.syncRegistration();
  }

  /// Null when closed without an answer.
  @visibleForTesting
  static Future<bool?> ask(BuildContext context) => showDialog<bool>(
    context: context,
    builder: (dialogContext) {
      final l10n = dialogContext.l10n;
      return AlertDialog(
        key: const Key('notification-prompt'),
        title: Text(l10n.notificationPrefSheetTitle),
        content: Text(l10n.notificationPrefSheetBody),
        actions: [
          TextButton(
            key: const Key('notification-prompt-later'),
            onPressed: () => Navigator.of(dialogContext).pop(false),
            child: Text(l10n.notificationPrefSheetLater),
          ),
          FilledButton(
            key: const Key('notification-prompt-allow'),
            onPressed: () => Navigator.of(dialogContext).pop(true),
            child: Text(l10n.notificationPrefSheetAllow),
          ),
        ],
      );
    },
  );
}

/// Marks the soft prompt as done so Settings edits don't re-trigger it.
Future<void> markNotificationPrefPromptSeen() {
  return const AppSettingsService().setSeenNotificationPrefPrompt(true);
}

/// Used by Settings when the user changes a notification toggle.
Future<void> syncNotificationPreferenceFromSettings({
  PushNotificationCategory? cancelledCategory,
  required bool requestOsIfEnabling,
  required bool enabling,
}) async {
  await markNotificationPrefPromptSeen();
  if (!enabling) {
    await RetentionNotificationService.instance.applyPreferenceChange(
      category: cancelledCategory,
    );
    return;
  }
  if (requestOsIfEnabling) {
    await RetentionNotificationService.instance.requestPermissionIfNeeded();
  }
  await FcmPushService.instance.syncRegistration();
}

import 'dart:io';

import 'package:aveditor/services/analytics_service.dart';
import 'package:firebase_messaging/firebase_messaging.dart';
import 'package:flutter/foundation.dart';
import 'package:shared_preferences/shared_preferences.dart';

/// What the phone lets the app do with notifications.
enum NotificationAccess {
  allowed,

  /// iPhone: straight to Notification Center, no banner or sound. Given
  /// without asking the user.
  quiet,
  denied,

  /// The system question has not been answered yet.
  undecided,
}

/// Reads [NotificationAccess] and logs it as `notification_permission`.
class NotificationAccessService {
  NotificationAccessService._();

  static final NotificationAccessService shared = NotificationAccessService._();

  static const _loggedKey = 'notification_permission_logged';

  /// Null where there are no phone notifications, or when reading failed.
  Future<NotificationAccess?> read() async {
    if (kIsWeb || !(Platform.isIOS || Platform.isAndroid)) return null;
    try {
      final settings = await FirebaseMessaging.instance
          .getNotificationSettings();
      return switch (settings.authorizationStatus) {
        AuthorizationStatus.authorized => NotificationAccess.allowed,
        AuthorizationStatus.provisional => NotificationAccess.quiet,
        AuthorizationStatus.denied ||
        AuthorizationStatus.deniedPermanently => NotificationAccess.denied,
        AuthorizationStatus.notDetermined => NotificationAccess.undecided,
      };
    } catch (error) {
      debugPrint('[NotificationAccess] read failed: $error');
      return null;
    }
  }

  /// Logs the state when it differs from the one logged last. [from]: what
  /// just happened (`app_open`, `prompt`, `quiet`).
  Future<void> report(String from) async {
    final access = await read();
    if (access != null) await reportState(access, from);
  }

  @visibleForTesting
  Future<void> reportState(NotificationAccess access, String from) async {
    final prefs = await SharedPreferences.getInstance();
    final before = prefs.getString(_loggedKey);
    if (before == access.name) return;
    await prefs.setString(_loggedKey, access.name);
    AnalyticsService.instance.log('notification_permission', {
      'state': access.name,
      'before': ?before,
      'from': from,
    });
  }
}

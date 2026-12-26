import 'package:aveditor/navigation/editor_route.dart';
import 'package:aveditor/screens/editor_screen.dart';
import 'package:aveditor/screens/notices_screen.dart';
import 'package:aveditor/services/fcm_push_service.dart';
import 'package:aveditor/services/retention_notification_service.dart';
import 'package:flutter/material.dart';

/// Root navigator + retention-push deep links.
class AppNavigator {
  AppNavigator._();

  static final key = GlobalKey<NavigatorState>();

  /// Lets a screen know when another route covers it (e.g. home's looping
  /// sample clip pauses under the editor).
  static final routeObserver = RouteObserver<ModalRoute<void>>();

  static NavigatorState? get state => key.currentState;

  /// Opens editor for a draft/share payload, or stays on home for catalog.
  static Future<void> handleRetentionPayload(String? payload) async {
    if (payload == null || payload.isEmpty) return;
    final nav = state;
    if (nav == null) return;

    if (FcmPushService.noticeFromPayload(payload) case (:final id)) {
      await NoticesScreen.open(nav, from: 'push', noticeId: id);
      return;
    }

    if (payload == 'catalog') {
      // Home is enough — user can open gallery / transitions from there.
      nav.popUntil((route) => route.isFirst);
      return;
    }

    final projectId = RetentionNotificationService.projectIdFromPayload(
      payload,
    );
    if (projectId == null || projectId.isEmpty) return;
    // Already in front of the user, maybe with an export or a sheet open.
    if (EditorScreen.openProjectId == projectId) return;

    nav.popUntil((route) => route.isFirst);
    await nav.push(editorRoute(projectId)); // deep link — no home progress tile
  }
}

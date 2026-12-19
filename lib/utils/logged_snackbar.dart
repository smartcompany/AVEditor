import 'package:aveditor/services/analytics_service.dart';
import 'package:aveditor/utils/error_props.dart';
import 'package:aveditor/utils/av_editor_log.dart';
import 'package:firebase_core/firebase_core.dart';
import 'package:firebase_crashlytics/firebase_crashlytics.dart';
import 'package:flutter/material.dart';

/// Shows a brand-styled [SnackBar] and mirrors the text to the debug console
/// so failures are easy to copy from Xcode / `flutter run` logs.
void showLoggedSnackBar(
  BuildContext context,
  String message, {
  Object? error,
  StackTrace? stackTrace,
  Duration duration = const Duration(seconds: 4),
  AppSnackAction? action,
}) {
  final buf = StringBuffer('SNACK $message');
  if (error != null) {
    buf.write(' | $error');
  }
  avEditorLog(buf.toString());
  if (stackTrace != null) {
    debugPrint(stackTrace.toString());
  }
  // Errors shown to the user (export / import / upload failures) are
  // non-fatal reports, so failures in the field are visible.
  // The error kind (not the text: it can carry file paths) for drop-off
  // analysis; the screen comes with every event.
  if (error != null) {
    AnalyticsService.instance.log('error_shown', {
      ...errorProps(error),
    });
  }
  if (error != null && Firebase.apps.isNotEmpty) {
    FirebaseCrashlytics.instance.recordError(
      error,
      stackTrace,
      reason: message,
    );
  }

  final messenger = ScaffoldMessenger.of(context);
  messenger.hideCurrentSnackBar();
  messenger.showSnackBar(
    buildAppSnackBar(
      message,
      duration: duration,
      action: action == null
          ? null
          : (
              label: action.label,
              onPressed: () {
                messenger.hideCurrentSnackBar();
                action.onPressed();
              },
            ),
    ),
  );
}

/// A button under the toast's message.
typedef AppSnackAction = ({String label, VoidCallback onPressed});

/// Floating toast: message and, when there is one, its action on one line.
SnackBar buildAppSnackBar(
  String message, {
  Duration duration = const Duration(seconds: 4),
  AppSnackAction? action,
}) {
  return SnackBar(
    duration: duration,
    margin: const EdgeInsets.fromLTRB(16, 0, 16, 16),
    padding: EdgeInsets.fromLTRB(
      16,
      action == null ? 14 : 4,
      8,
      action == null ? 14 : 4,
    ),
    content: Row(
      children: [
        Expanded(child: Text(message)),
        if (action != null)
          TextButton(
            key: const Key('app-snack-action'),
            onPressed: action.onPressed,
            child: Text(action.label),
          ),
      ],
    ),
  );
}

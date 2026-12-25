import 'dart:async';
import 'dart:io';

import 'package:aveditor/l10n/app_localizations.dart';
import 'package:aveditor/navigation/app_navigator.dart';
import 'package:aveditor/services/background_task_service.dart';
import 'package:aveditor/services/retention_notification_service.dart';
import 'package:aveditor/utils/export_eta.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';
import 'package:flutter/widgets.dart';

/// Lets exports and uploads go on after the user leaves the app, and tells
/// them with a notification when one ends while the app is away. Until it
/// ends the display stays on in the app, whether its own screen or the ring
/// shows it: a locked iPhone pauses the work.
///
/// iOS: a continued-processing task (system progress UI), else a short
/// background grace period (ios/Runner/BackgroundWorkChannel.swift).
/// Android: a foreground service with a progress notification
/// (BackgroundWorkChannel.kt). The Mac app keeps running anyway: nothing to do.
class BackgroundWorkBridge implements BackgroundTaskHost {
  BackgroundWorkBridge._();

  static final BackgroundWorkBridge instance = BackgroundWorkBridge._();

  /// Payload of the "task ended" notification.
  static const notificationPayload = 'bgtask';

  static const _channel = MethodChannel('aveditor/background_work');

  /// Hooks into [BackgroundTaskService]; call once at startup.
  void install() {
    if (kIsWeb || !(Platform.isIOS || Platform.isAndroid)) return;
    BackgroundTaskService.instance.host = this;
  }

  AppLocalizations _l10n() {
    final context = AppNavigator.key.currentContext;
    if (context != null) {
      return lookupAppLocalizations(Localizations.localeOf(context));
    }
    return lookupAppLocalizations(const Locale('en'));
  }

  String _title(AppLocalizations l10n, BackgroundTaskKind kind) =>
      switch (kind) {
        BackgroundTaskKind.export => l10n.backgroundWorkExportTitle,
        BackgroundTaskKind.youtube => l10n.backgroundWorkYouTubeTitle,
        BackgroundTaskKind.tiktok => l10n.backgroundWorkTikTokTitle,
      };

  static String endText(AppLocalizations l10n, BackgroundTask task) {
    if (task.state == BackgroundTaskState.failed) {
      return switch (task.kind) {
        BackgroundTaskKind.export => l10n.backgroundExportFailed,
        BackgroundTaskKind.youtube ||
        BackgroundTaskKind.tiktok => l10n.backgroundUploadFailed,
      };
    }
    return switch (task.kind) {
      BackgroundTaskKind.export => l10n.backgroundExportDone,
      BackgroundTaskKind.youtube => l10n.backgroundYouTubeDone,
      BackgroundTaskKind.tiktok => l10n.backgroundTikTokDone,
    };
  }

  Future<void> _invoke(String method, Map<String, Object?> args) async {
    try {
      await _channel.invokeMethod<void>(method, args);
    } catch (e) {
      debugPrint('[BackgroundWork] $method failed: $e');
    }
  }

  @override
  void started(BackgroundTask task) {
    final l10n = _l10n();
    unawaited(
      _invoke('begin', {
        'title': _title(l10n, task.kind),
        'subtitle': l10n.backgroundWorkSubtitle,
        // iOS: shown when the system pauses the work.
        'pausedTitle': l10n.backgroundWorkPausedTitle,
        'pausedSubtitle': l10n.backgroundWorkPausedSubtitle,
        // Android declares uploads and exports as different kinds of work.
        'upload': switch (task.kind) {
          BackgroundTaskKind.export => false,
          BackgroundTaskKind.youtube || BackgroundTaskKind.tiktok => true,
        },
      }),
    );
    _keepScreenOn(true);
  }

  void _keepScreenOn(bool on) =>
      unawaited(_invoke('keepScreenOn', {'on': on}));

  @override
  void progressed(BackgroundTask task) {
    final minutes = task.minutesLeft;
    unawaited(
      _invoke('update', {
        'fraction': task.progress,
        if (minutes != null) 'subtitle': exportTimeLeft(_l10n(), minutes),
      }),
    );
  }

  @override
  void ended(BackgroundTask task) {
    final success = task.state == BackgroundTaskState.done;
    unawaited(_invoke('end', {'success': success}));
    _keepScreenOn(false);
    // On screen the app says it itself (screen, ring, snack bar).
    if (WidgetsBinding.instance.lifecycleState == AppLifecycleState.resumed) {
      return;
    }
    final l10n = _l10n();
    unawaited(
      RetentionNotificationService.instance.showTaskResult(
        title: l10n.appTitle,
        body: endText(l10n, task),
        payload: notificationPayload,
      ),
    );
  }

  /// The "task ended" notification was tapped: show the result if the ring
  /// still holds it. Otherwise the screen that ran it is open already.
  void openFromNotification() {
    final tasks = BackgroundTaskService.instance;
    final task = tasks.ringTask;
    if (task == null || task.state != BackgroundTaskState.done) return;
    final open = task.onOpen;
    tasks.dismiss(task.id);
    open?.call();
  }
}

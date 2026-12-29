import 'dart:async';
import 'dart:io';

import 'package:aveditor/models/push_notification_category.dart';
import 'package:aveditor/services/analytics_service.dart';
import 'package:aveditor/services/app_settings_service.dart';
import 'package:aveditor/services/notification_access.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter_local_notifications/flutter_local_notifications.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:timezone/data/latest_all.dart' as tz_data;
import 'package:timezone/timezone.dart' as tz;

/// What to do about the reminder for an unfinished video.
enum DraftReminderStep {
  /// Turned off by the user, or the phone would not show it.
  none,

  /// Home asks about notifications first, then schedules it.
  afterPrompt,

  /// iPhone: get quiet delivery (no question to the user), then schedule.
  askQuietly,

  /// Ask with the system dialog, then schedule.
  ask,
  schedule,
}

/// Local retention pushes for CapCut-style loops (no FCM server required):
/// 1. Draft abandon (24h / 72h)
/// 2. Post-export share nudge (~4h)
/// 3. Catalog drop when transition/text pack version increases
class RetentionNotificationService {
  RetentionNotificationService._();

  static final RetentionNotificationService instance =
      RetentionNotificationService._();

  static const _channelId = 'easyclip_retention';
  static const _channelName = 'EasyCut reminders';

  static const idDraft24 = 1001;
  static const idDraft72 = 1002;
  static const idShareNudge = 2001;
  static const idCatalogDrop = 3001;
  static const idTaskResult = 4001;

  static const _taskChannelId = 'easycut_task_result';
  static const _taskChannelName = 'Export & upload results';

  static const _prefsDraftProject = 'retention_draft_project_id';
  static const _prefsPendingDraft = 'retention_pending_draft_project_id';
  static const _prefsShareProject = 'retention_share_project_id';
  static const _prefsTransitionVer = 'retention_notified_transition_ver';
  static const _prefsTextVer = 'retention_notified_text_ver';
  static const _prefsCatalogSeeded = 'retention_catalog_seeded';

  /// Delay before the first draft reminder.
  static const draftDelay = Duration(hours: 24);

  /// Second draft reminder if still unfinished.
  static const draftFollowUpDelay = Duration(hours: 72);

  /// Share nudge after a successful export with no share tap.
  static const shareNudgeDelay = Duration(hours: 4);

  final _plugin = FlutterLocalNotificationsPlugin();
  final _settings = const AppSettingsService();
  final _access = NotificationAccessService.shared;
  var _ready = false;
  void Function(String payload)? onNotificationTap;

  /// Payload waiting when the app was cold-started from a notification.
  String? launchPayload;

  Future<void> ensureInitialized() async {
    if (_ready || kIsWeb) return;
    if (!(Platform.isIOS || Platform.isAndroid)) {
      _ready = true;
      return;
    }

    tz_data.initializeTimeZones();
    try {
      tz.setLocalLocation(tz.local);
    } catch (_) {
      // Device timezone name may be missing in some sandboxes.
    }

    const androidInit = AndroidInitializationSettings('@mipmap/ic_launcher');
    const iosInit = DarwinInitializationSettings(
      requestAlertPermission: false,
      requestBadgePermission: false,
      requestSoundPermission: false,
    );
    await _plugin.initialize(
      settings: const InitializationSettings(
        android: androidInit,
        iOS: iosInit,
      ),
      onDidReceiveNotificationResponse: _onResponse,
    );

    final launch = await _plugin.getNotificationAppLaunchDetails();
    if (launch?.didNotificationLaunchApp ?? false) {
      launchPayload = launch!.notificationResponse?.payload;
      if (launchPayload case final payload?) _logTap(payload, coldStart: true);
    }

    _ready = true;
  }

  void _onResponse(NotificationResponse response) {
    final payload = response.payload;
    if (payload == null || payload.isEmpty) return;
    _logTap(payload, coldStart: false);
    onNotificationTap?.call(payload);
  }

  void _logTap(String payload, {required bool coldStart}) {
    AnalyticsService.instance.log('retention_push_tap', {
      'payload': payload,
      'cold': coldStart,
    });
  }

  Future<bool> _softPromptSeen() => _settings.hasSeenNotificationPrefPrompt();

  Future<bool> requestPermissionIfNeeded() async {
    // Soft pref popup on Home must run before the OS dialog.
    if (!await _softPromptSeen()) return false;
    final granted = await _requestPermission();
    await _access.report('prompt');
    return granted;
  }

  Future<bool> _requestPermission({bool quiet = false}) async {
    if (!_ready) await ensureInitialized();
    if (kIsWeb) return false;
    if (Platform.isAndroid) {
      final android = _plugin
          .resolvePlatformSpecificImplementation<
            AndroidFlutterLocalNotificationsPlugin
          >();
      final granted = await android?.requestNotificationsPermission();
      return granted ?? false;
    }
    if (Platform.isIOS) {
      final ios = _plugin
          .resolvePlatformSpecificImplementation<
            IOSFlutterLocalNotificationsPlugin
          >();
      final granted = await ios?.requestPermissions(
        alert: true,
        badge: true,
        sound: true,
        provisional: quiet,
      );
      return granted ?? false;
    }
    return false;
  }

  NotificationDetails get _details => const NotificationDetails(
    android: AndroidNotificationDetails(
      _channelId,
      _channelName,
      channelDescription: 'Reminders to finish and share clips',
      importance: Importance.defaultImportance,
      priority: Priority.defaultPriority,
    ),
    iOS: DarwinNotificationDetails(
      presentAlert: true,
      presentBadge: true,
      presentSound: true,
    ),
  );

  /// Whether the phone took it.
  Future<bool> _schedule({
    required int id,
    required Duration delay,
    required String title,
    required String body,
    required String payload,
  }) async {
    if (!_ready) await ensureInitialized();
    if (kIsWeb || !(Platform.isIOS || Platform.isAndroid)) return false;
    final when = tz.TZDateTime.now(tz.local).add(delay);
    try {
      await _plugin.zonedSchedule(
        id: id,
        scheduledDate: when,
        notificationDetails: _details,
        title: title,
        body: body,
        payload: payload,
        androidScheduleMode: AndroidScheduleMode.inexactAllowWhileIdle,
      );
      return true;
    } catch (e, st) {
      debugPrint('[RetentionPush] schedule $id failed: $e\n$st');
      return false;
    }
  }

  Future<void> cancel(int id) => _plugin.cancel(id: id);

  /// An export or upload ended while the app was in the background. Shown
  /// at once; not a reminder, so the reminder categories do not apply.
  Future<void> showTaskResult({
    required String title,
    required String body,
    required String payload,
  }) async {
    if (!_ready) await ensureInitialized();
    if (kIsWeb || !(Platform.isIOS || Platform.isAndroid)) return;
    try {
      await _plugin.show(
        id: idTaskResult,
        title: title,
        body: body,
        notificationDetails: const NotificationDetails(
          android: AndroidNotificationDetails(
            _taskChannelId,
            _taskChannelName,
            importance: Importance.high,
            priority: Priority.high,
          ),
          iOS: DarwinNotificationDetails(
            presentAlert: true,
            presentSound: true,
          ),
        ),
        payload: payload,
      );
    } catch (e, st) {
      debugPrint('[RetentionPush] task result failed: $e\n$st');
    }
  }

  Future<bool> _categoryAllowed(PushNotificationCategory category) {
    return _settings.isNotificationCategoryEnabled(category);
  }

  /// Share and new-content notices need the user's own yes. Quiet delivery is
  /// taken without asking, for the unfinished video only.
  Future<bool> _mayInterrupt() async {
    await requestPermissionIfNeeded();
    return await _access.read() == NotificationAccess.allowed;
  }

  /// Cancel pending notifications after a Settings preference change.
  ///
  /// Pass [category] to cancel one kind, or omit to cancel everything
  /// (master off).
  Future<void> applyPreferenceChange({
    PushNotificationCategory? category,
  }) async {
    if (!_ready) await ensureInitialized();
    if (category == null) {
      await cancelDraftAbandon();
      await cancelShareNudge();
      await cancel(idCatalogDrop);
      return;
    }
    switch (category) {
      case PushNotificationCategory.draft:
        await cancelDraftAbandon();
      case PushNotificationCategory.share:
        await cancelShareNudge();
      case PushNotificationCategory.catalog:
        await cancel(idCatalogDrop);
      case PushNotificationCategory.notice:
        // Sent by the server, which is told about the switch.
        break;
    }
  }

  /// The next step for the reminder of an unfinished video. [away]: the app
  /// itself is being left, so no dialog can be shown.
  @visibleForTesting
  static DraftReminderStep draftReminderStep({
    required bool wanted,
    required bool promptSeen,
    required NotificationAccess? access,
    required bool isIOS,
    required bool away,
  }) {
    if (!wanted) return DraftReminderStep.none;
    return switch (access) {
      NotificationAccess.allowed ||
      NotificationAccess.quiet => DraftReminderStep.schedule,
      NotificationAccess.denied => DraftReminderStep.none,
      NotificationAccess.undecided || null =>
        isIOS
            ? DraftReminderStep.askQuietly
            : away
            ? DraftReminderStep.none
            : promptSeen
            ? DraftReminderStep.ask
            : DraftReminderStep.afterPrompt,
    };
  }

  /// Leaving the app and coming straight back schedules and cancels at almost
  /// the same time: one after the other, so the last one counts.
  Future<void> _draftWork = Future<void>.value();

  Future<void> _inDraftOrder(Future<void> Function() work) =>
      _draftWork = _draftWork.then((_) => work()).catchError((Object e) {
        debugPrint('[RetentionPush] draft reminder failed: $e');
      });

  /// Priority 1 — leaving an unfinished video: back to Home, or ([away]) the
  /// whole app while the editor is open.
  Future<void> scheduleDraftAbandon({
    required String projectId,
    required String title,
    required String body24,
    required String body72,
    bool away = false,
  }) => _inDraftOrder(() async {
    if (!_ready) await ensureInitialized();
    final prefs = await SharedPreferences.getInstance();
    final step = draftReminderStep(
      wanted: await _categoryAllowed(PushNotificationCategory.draft),
      promptSeen: await _softPromptSeen(),
      access: await _access.read(),
      isIOS: !kIsWeb && Platform.isIOS,
      away: away,
    );
    switch (step) {
      case DraftReminderStep.none:
        await _cancelDraft();
        return;
      case DraftReminderStep.afterPrompt:
        await prefs.setString(_prefsPendingDraft, projectId);
        return;
      case DraftReminderStep.askQuietly:
        final granted = await _requestPermission(quiet: true);
        await _access.report('quiet');
        if (!granted) return;
      case DraftReminderStep.ask:
        if (!await requestPermissionIfNeeded()) return;
      case DraftReminderStep.schedule:
        break;
    }
    await prefs.setString(_prefsDraftProject, projectId);
    await cancel(idDraft24);
    await cancel(idDraft72);
    final payload = 'draft:$projectId';
    final first = await _schedule(
      id: idDraft24,
      delay: draftDelay,
      title: title,
      body: body24,
      payload: payload,
    );
    final second = await _schedule(
      id: idDraft72,
      delay: draftFollowUpDelay,
      title: title,
      body: body72,
      payload: payload,
    );
    if (!first && !second) return;
    AnalyticsService.instance.log('retention_draft_scheduled', {
      'from': away ? 'app_left' : 'editor_exit',
      'access': ?(await _access.read())?.name,
    });
  });

  /// After the Home soft-pref popup, schedule any draft left while prompting.
  Future<void> flushPendingDraftAbandon({
    required String title,
    required String body24,
    required String body72,
  }) async {
    // The editor's exit may still be putting its project aside.
    await _draftWork;
    final prefs = await SharedPreferences.getInstance();
    final projectId = prefs.getString(_prefsPendingDraft);
    if (projectId == null || projectId.isEmpty) return;
    await prefs.remove(_prefsPendingDraft);
    await scheduleDraftAbandon(
      projectId: projectId,
      title: title,
      body24: body24,
      body72: body72,
    );
  }

  Future<void> cancelDraftAbandon() => _inDraftOrder(_cancelDraft);

  Future<void> _cancelDraft() async {
    await cancel(idDraft24);
    await cancel(idDraft72);
    final prefs = await SharedPreferences.getInstance();
    await prefs.remove(_prefsDraftProject);
    await prefs.remove(_prefsPendingDraft);
  }

  /// Priority 2 — export finished but user has not shared yet.
  Future<void> scheduleShareNudge({
    required String projectId,
    required String title,
    required String body,
  }) async {
    if (!await _categoryAllowed(PushNotificationCategory.share)) {
      await cancelShareNudge();
      return;
    }
    if (!await _mayInterrupt()) return;
    final prefs = await SharedPreferences.getInstance();
    await prefs.setString(_prefsShareProject, projectId);
    await cancel(idShareNudge);
    final scheduled = await _schedule(
      id: idShareNudge,
      delay: shareNudgeDelay,
      title: title,
      body: body,
      payload: 'share:$projectId',
    );
    if (scheduled) AnalyticsService.instance.log('retention_share_scheduled');
  }

  Future<void> cancelShareNudge() async {
    await cancel(idShareNudge);
    final prefs = await SharedPreferences.getInstance();
    await prefs.remove(_prefsShareProject);
  }

  /// [projectId] is gone: a reminder must not open it.
  Future<void> cancelShareNudgeOf(String projectId) async {
    final prefs = await SharedPreferences.getInstance();
    if (prefs.getString(_prefsShareProject) != projectId) return;
    await cancelShareNudge();
  }

  /// Priority 3 — new catalog assets after first seed.
  Future<void> onCatalogVersions({
    required int transitionVersion,
    required int textPackVersion,
    required String title,
    required String body,
  }) async {
    final prefs = await SharedPreferences.getInstance();
    final seeded = prefs.getBool(_prefsCatalogSeeded) ?? false;
    if (!seeded) {
      await prefs.setBool(_prefsCatalogSeeded, true);
      await prefs.setInt(_prefsTransitionVer, transitionVersion);
      await prefs.setInt(_prefsTextVer, textPackVersion);
      return;
    }

    final lastT = prefs.getInt(_prefsTransitionVer) ?? 0;
    final lastP = prefs.getInt(_prefsTextVer) ?? 0;
    final newer = transitionVersion > lastT || textPackVersion > lastP;
    if (!newer) return;

    await prefs.setInt(_prefsTransitionVer, transitionVersion);
    await prefs.setInt(_prefsTextVer, textPackVersion);

    if (!await _categoryAllowed(PushNotificationCategory.catalog)) {
      await cancel(idCatalogDrop);
      return;
    }

    if (!await _mayInterrupt()) return;
    await cancel(idCatalogDrop);
    // Slight delay so the user is not interrupted mid-session on cold start.
    final scheduled = await _schedule(
      id: idCatalogDrop,
      delay: const Duration(minutes: 30),
      title: title,
      body: body,
      payload: 'catalog',
    );
    if (!scheduled) return;
    AnalyticsService.instance.log('retention_catalog_scheduled', {
      'transition': transitionVersion,
      'text': textPackVersion,
    });
  }

  static String? projectIdFromPayload(String payload) {
    if (payload.startsWith('draft:')) {
      return payload.substring('draft:'.length);
    }
    if (payload.startsWith('share:')) {
      return payload.substring('share:'.length);
    }
    return null;
  }
}

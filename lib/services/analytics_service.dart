import 'dart:async';
import 'dart:convert';
import 'dart:io' show Platform;

import 'package:aveditor/services/device_store.dart';
import 'package:aveditor/utils/error_props.dart';
import 'package:firebase_analytics/firebase_analytics.dart';
import 'package:firebase_core/firebase_core.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/widgets.dart';
import 'package:http/http.dart' as http;
import 'package:package_info_plus/package_info_plus.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:uuid/uuid.dart';

/// Anonymous usage events for the dashboard (install → editing → export →
/// Pro / ads). Identifies a device only by an install id (see [DeviceStore]); no account,
/// file names or text content are sent.
///
/// Events are queued, persisted, and posted in batches to `/api/events`, so
/// offline sessions are delivered later and tracking never blocks the UI.
/// The same events also go to Google Analytics for Firebase (no ad
/// personalization; see Info.plist / AndroidManifest).
class AnalyticsService {
  AnalyticsService._();

  static final AnalyticsService instance = AnalyticsService._();

  static const endpoint = 'https://aveditorserver.vercel.app/api/events';
  static const _installIdKey = 'analytics_install_id';
  static const _installedAtKey = 'analytics_installed_at';
  static const _sessionCountKey = 'analytics_session_count';

  /// Back after this long in the background counts as a new session.
  static const sessionGap = Duration(minutes: 30);
  static const _queueKey = 'analytics_queue';
  static const _lastKey = 'analytics_last';
  static const _maxQueued = 500;
  static const _batchSize = 50;
  static const _flushDelay = Duration(seconds: 8);

  /// Tests and debug sessions can turn sending off.
  bool enabled = !kDebugMode || const bool.fromEnvironment('ANALYTICS_DEBUG');

  String? _installId;
  String _platform = 'unknown';
  String _appVersion = '';
  String _installer = 'unknown';

  /// Install id / platform / version (null until [init]); also sent
  /// with server calls whose cost the dashboard tracks (auto captions).
  String? get installId => _installId;
  String get platform => _platform;
  String get appVersion => _appVersion;

  /// Where this copy came from: `app_store`, `play`, `testflight` (also
  /// Xcode-installed builds), `simulator`, `sideload` (no store, e.g. adb or
  /// Play's pre-launch test devices) or `other:<package>`.
  String get installer => _installer;

  static String _installerChannel(String? store) {
    switch (store) {
      case 'com.apple':
        return 'app_store';
      case 'com.apple.testflight':
        return 'testflight';
      case 'com.apple.simulator':
        return 'simulator';
      case 'com.android.vending':
        return 'play';
      case null:
      case '':
        return 'sideload';
      default:
        return 'other:$store';
    }
  }

  /// Current session (new on cold start and after [sessionGap] away); sent
  /// as `sid` with every event so the dashboard can rebuild visits.
  String _sessionId = const Uuid().v4();
  DateTime _sessionStartedAt = DateTime.now();
  DateTime? _hiddenAt;
  DateTime _shownAt = DateTime.now();
  int _sessionCount = 0;
  DateTime? _installedAt;

  /// First start of this install; null before the first [init] is through.
  static Future<DateTime?> installedAt() async {
    final prefs = await SharedPreferences.getInstance();
    final ms = prefs.getInt(_installedAtKey);
    return ms == null ? null : DateTime.fromMillisecondsSinceEpoch(ms);
  }

  /// Screens on top of each other (see [AnalyticsScreen]); the top one is
  /// sent as `scr` so every event says where it happened.
  final List<String> _screens = [];
  String? get currentScreen => _screens.isEmpty ? null : _screens.last;

  final List<Map<String, Object?>> _queue = [];
  Timer? _flushTimer;
  bool _flushing = false;
  Future<void>? _loading;
  bool _loaded = false;

  /// Firebase events GA4 collects by itself; logging them is rejected.
  static const _firebaseReserved = {'first_open', 'app_open'};

  FirebaseAnalytics? get _firebase =>
      Firebase.apps.isEmpty ? null : FirebaseAnalytics.instance;

  /// Loads the install id and queued events, then logs app start.
  ///
  /// Everyone who asks while it runs waits for the same run: the install id
  /// is there once this is through. A failed run is tried again next time.
  Future<void> init() async {
    if (_loaded) return;
    try {
      await (_loading ??= _load());
      _loaded = true;
    } finally {
      _loading = null;
    }
  }

  Future<void> _load() async {
    // Same switch as the dashboard stream: debug builds stay out of GA.
    try {
      await _firebase?.setAnalyticsCollectionEnabled(enabled);
    } catch (e) {
      debugPrint('[analytics] firebase collection toggle failed: $e');
    }
    final prefs = await SharedPreferences.getInstance();
    var id = prefs.getString(_installIdKey);
    final firstRun = id == null;
    // Kept by the iPhone when the app was deleted: credits hang on this id.
    final kept = await DeviceStore.shared.read(DeviceStore.installId);
    final reinstalled = firstRun && kept != null;
    if (id == null) {
      id = kept ?? await DeviceStore.shared.phoneId() ?? const Uuid().v4();
      await prefs.setString(_installIdKey, id);
    }
    if (id != kept) await DeviceStore.shared.write(DeviceStore.installId, id);
    _installId = id;
    if (!kIsWeb) {
      _platform = Platform.isIOS
          ? 'ios'
          : Platform.isAndroid
          ? 'android'
          : Platform.operatingSystem;
    }
    try {
      final info = await PackageInfo.fromPlatform();
      _appVersion = '${info.version}+${info.buildNumber}';
      _installer = _installerChannel(info.installerStore);
    } catch (_) {}
    // GA4 can split users by install source too (store vs test installs).
    try {
      await _firebase?.setUserProperty(name: 'installer', value: _installer);
    } catch (e) {
      debugPrint('[analytics] firebase installer property failed: $e');
    }
    final installedMs = prefs.getInt(_installedAtKey);
    if (installedMs == null) {
      _installedAt = DateTime.now();
      await prefs.setInt(_installedAtKey, _installedAt!.millisecondsSinceEpoch);
    } else {
      _installedAt = DateTime.fromMillisecondsSinceEpoch(installedMs);
    }
    _sessionCount = prefs.getInt(_sessionCountKey) ?? 0;
    final stored = prefs.getString(_queueKey);
    if (stored != null) {
      try {
        final decoded = jsonDecode(stored) as List<dynamic>;
        _queue.insertAll(0, decoded.cast<Map<String, dynamic>>());
      } catch (_) {}
    }
    final last = prefs.getString(_lastKey);
    if (last != null) {
      try {
        _lastRun = jsonDecode(last) as Map<String, dynamic>;
      } catch (_) {}
    }
    _queueLoaded = true;
    // The dashboard counts real store installs by this.
    final source = {'installer': _installer};
    if (firstRun) {
      log('first_open', {
        ...source,
        ..._deviceProps(),
        if (reinstalled) 'reinstall': true,
      });
    }
    // Cold start keeps the id events before init already carry.
    await _startSession(prefs, keepId: true);
    log('app_open', {...source, ..._sessionProps()});
    AppLifecycleListener(onHide: _onHide, onShow: _onShow);
  }

  Map<String, Object?> _deviceProps() {
    final locale = WidgetsBinding.instance.platformDispatcher.locale;
    return {
      'os': kIsWeb ? 'web' : Platform.operatingSystemVersion,
      'lang': locale.languageCode,
      if (locale.countryCode != null) 'country': locale.countryCode,
    };
  }

  Map<String, Object?> _sessionProps() => {
    'n': _sessionCount,
    'days': _installedAt == null
        ? 0
        : DateTime.now().difference(_installedAt!).inDays,
  };

  Future<void> _startSession(
    SharedPreferences? prefs, {
    bool keepId = false,
  }) async {
    if (!keepId) _sessionId = const Uuid().v4();
    _sessionStartedAt = DateTime.now();
    _sessionCount++;
    try {
      prefs ??= await SharedPreferences.getInstance();
      await prefs.setInt(_sessionCountKey, _sessionCount);
    } catch (_) {}
  }

  /// App left the screen: how long this visit lasted, then send the queue.
  void _onHide() {
    final now = DateTime.now();
    _hiddenAt = now;
    log('app_background', {
      'fg_s': now.difference(_shownAt).inSeconds,
      'session_s': now.difference(_sessionStartedAt).inSeconds,
    });
    unawaited(flush());
  }

  /// Back on screen: a new session after [sessionGap], else a short return
  /// (e.g. after a share sheet or picking files).
  void _onShow() {
    final now = DateTime.now();
    _shownAt = now;
    final hiddenAt = _hiddenAt;
    if (hiddenAt == null) return;
    final away = now.difference(hiddenAt);
    if (away >= sessionGap) {
      unawaited(
        _startSession(null).then((_) {
          log('session_start', {'away_s': away.inSeconds, ..._sessionProps()});
        }),
      );
    } else {
      log('app_foreground', {'away_s': away.inSeconds});
    }
  }

  /// A screen came on top ([AnalyticsScreen] calls this).
  void enterScreen(String screen) {
    _screens.add(screen);
    log('screen_view', {'screen': screen});
  }

  /// A screen closed after [shown] time on it.
  void leaveScreen(String screen, Duration shown) {
    final i = _screens.lastIndexOf(screen);
    if (i >= 0) _screens.removeAt(i);
    log('screen_exit', {'screen': screen, 'dur_s': shown.inSeconds});
  }

  /// The last event of the run before this one ([_saveLast]).
  Map<String, dynamic>? _lastRun;
  bool _runHadError = false;
  final _uncaught = <String>{};

  /// An error nobody caught. The app stays open, but what the user was doing
  /// broke. Crashlytics has the details; this puts it in the user's own
  /// events, so the dashboard shows whom it hit and where.
  /// Once per kind and run: a broken widget fails again on every frame.
  void logUncaught(Object error) {
    _runHadError = true;
    final props = errorProps(error);
    if (!_uncaught.add('$props')) return;
    log('app_crash', {'kind': 'error', ...props, 'after': ?_lastEvent});
  }

  /// The run before this one ended in a crash that closed the app: logged at
  /// that run's last event, as part of its visit. Crashlytics counts an
  /// uncaught error as a crash too; that one is logged already.
  Future<void> logLastRunCrashed() async {
    await init();
    final last = _lastRun;
    if (last == null || last['error'] == true) return;
    log('app_crash', {
      'kind': 'closed',
      'after': last['event'],
      'version': last['version'],
    }, last);
  }

  String? _lastEvent;

  /// Remembers [entry] in case it is this run's last one.
  Future<void> _saveLast(Map<String, Object?> entry) async {
    if (!_queueLoaded) return;
    try {
      final prefs = await SharedPreferences.getInstance();
      await prefs.setString(
        _lastKey,
        jsonEncode({
          for (final key in ['event', 'ts', 'sid', 'scr']) key: ?entry[key],
          'version': _appVersion,
          'error': _runHadError,
        }),
      );
    } catch (_) {}
  }

  /// Queues [event] with small, non-personal [props]. [at]: a moment of an
  /// earlier run (`ts`, `sid`, `scr`) it belongs to instead of now.
  void log(
    String event, [
    Map<String, Object?> props = const {},
    Map<String, dynamic>? at,
  ]) {
    // Off in debug builds and tests unless --dart-define=ANALYTICS_DEBUG=true,
    // so development sessions do not pollute the dashboard.
    if (kDebugMode) {
      debugPrint(
        '[analytics] $event ${props.isEmpty ? '' : props}'
        ' scr=${currentScreen ?? '-'}${enabled ? '' : ' (not sent)'}',
      );
    }
    if (!enabled) return;
    _logFirebase(event, props);
    final screen = currentScreen;
    final entry = {
      'event': event,
      if (props.isNotEmpty) 'props': props,
      if (at != null) ...{
        // Right after that run's last event.
        'ts': (at['ts'] as int) + 1,
        'sid': at['sid'],
        'scr': ?at['scr'],
      } else ...{
        'ts': DateTime.now().millisecondsSinceEpoch,
        'sid': _sessionId,
        'scr': ?screen,
      },
    };
    _queue.add(entry);
    if (at == null) {
      _lastEvent = event;
      unawaited(_saveLast(entry));
    }
    if (_queue.length > _maxQueued) {
      _queue.removeRange(0, _queue.length - _maxQueued);
    }
    unawaited(_persist());
    _flushTimer ??= Timer(_flushDelay, () {
      _flushTimer = null;
      unawaited(flush());
    });
  }

  /// GA4 takes String / num parameters only (bools become 0/1, others text).
  void _logFirebase(String event, Map<String, Object?> props) {
    final firebase = _firebase;
    if (firebase == null || _firebaseReserved.contains(event)) return;
    final params = <String, Object>{};
    for (final e in props.entries) {
      final v = e.value;
      if (v == null) continue;
      if (v is num) {
        params[e.key] = v;
      } else if (v is bool) {
        params[e.key] = v ? 1 : 0;
      } else {
        final text = v.toString();
        params[e.key] = text.length > 100 ? text.substring(0, 100) : text;
      }
    }
    unawaited(
      firebase
          .logEvent(name: event, parameters: params.isEmpty ? null : params)
          .catchError((Object e) {
            debugPrint('[analytics] firebase logEvent failed: $e');
          }),
    );
  }

  /// Sends queued events now (also called when the app goes to background).
  Future<void> flush() async {
    if (!enabled || _flushing || _queue.isEmpty || _installId == null) return;
    _flushing = true;
    try {
      while (_queue.isNotEmpty) {
        final batch = _queue.take(_batchSize).toList();
        final response = await http
            .post(
              Uri.parse(endpoint),
              headers: {'Content-Type': 'application/json'},
              body: jsonEncode({
                'install_id': _installId,
                'platform': _platform,
                'app_version': _appVersion,
                'events': batch,
              }),
            )
            .timeout(const Duration(seconds: 10));
        // 4xx means the batch itself is bad; drop it rather than retry forever.
        if (response.statusCode >= 500) break;
        _queue.removeRange(0, batch.length);
        await _persist();
      }
    } catch (e) {
      debugPrint('[analytics] flush failed, will retry: $e');
    } finally {
      _flushing = false;
    }
  }

  /// Whether [_queue] holds what the last run could not send. The first screen
  /// logs before that: saving then would wipe those events.
  bool _queueLoaded = false;

  Future<void> _persist() async {
    if (!_queueLoaded) return;
    try {
      final prefs = await SharedPreferences.getInstance();
      await prefs.setString(_queueKey, jsonEncode(_queue));
    } catch (_) {}
  }
}

/// Logs `screen_view` when the screen opens and `screen_exit` (with time on
/// screen) when it closes, and tags events in between with the screen name.
mixin AnalyticsScreen<T extends StatefulWidget> on State<T> {
  /// Short stable name, e.g. `home`, `editor`, `share`.
  String get analyticsScreen;

  final DateTime _analyticsShownAt = DateTime.now();

  @override
  void initState() {
    super.initState();
    AnalyticsService.instance.enterScreen(analyticsScreen);
  }

  @override
  void dispose() {
    AnalyticsService.instance.leaveScreen(
      analyticsScreen,
      DateTime.now().difference(_analyticsShownAt),
    );
    super.dispose();
  }
}

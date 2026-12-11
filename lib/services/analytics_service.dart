import 'dart:async';
import 'dart:convert';
import 'dart:io' show Platform;

import 'package:firebase_analytics/firebase_analytics.dart';
import 'package:firebase_core/firebase_core.dart';
import 'package:flutter/foundation.dart';
import 'package:http/http.dart' as http;
import 'package:package_info_plus/package_info_plus.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:uuid/uuid.dart';

/// Anonymous usage events for the dashboard (install → editing → export →
/// Pro / ads). Identifies a device only by a random install id; no account,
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
  static const _queueKey = 'analytics_queue';
  static const _maxQueued = 500;
  static const _batchSize = 50;
  static const _flushDelay = Duration(seconds: 8);

  /// Tests and debug sessions can turn sending off.
  bool enabled = !kDebugMode || const bool.fromEnvironment('ANALYTICS_DEBUG');

  String? _installId;
  String _platform = 'unknown';
  String _appVersion = '';
  String _installer = 'unknown';

  /// Random install id / platform / version (null until [init]); also sent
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

  final List<Map<String, Object?>> _queue = [];
  Timer? _flushTimer;
  bool _flushing = false;
  bool _initialized = false;

  /// Firebase events GA4 collects by itself; logging them is rejected.
  static const _firebaseReserved = {'first_open', 'app_open'};

  FirebaseAnalytics? get _firebase =>
      Firebase.apps.isEmpty ? null : FirebaseAnalytics.instance;

  /// Loads the install id and queued events, then logs app start.
  Future<void> init() async {
    if (_initialized) return;
    _initialized = true;
    // Same switch as the dashboard stream: debug builds stay out of GA.
    try {
      await _firebase?.setAnalyticsCollectionEnabled(enabled);
    } catch (e) {
      debugPrint('[analytics] firebase collection toggle failed: $e');
    }
    final prefs = await SharedPreferences.getInstance();
    var id = prefs.getString(_installIdKey);
    final firstRun = id == null;
    if (id == null) {
      id = const Uuid().v4();
      await prefs.setString(_installIdKey, id);
    }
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
    final stored = prefs.getString(_queueKey);
    if (stored != null) {
      try {
        final decoded = jsonDecode(stored) as List<dynamic>;
        _queue.addAll(decoded.cast<Map<String, dynamic>>());
      } catch (_) {}
    }
    // The dashboard counts real store installs by this.
    final source = {'installer': _installer};
    if (firstRun) log('first_open', source);
    log('app_open', source);
  }

  /// Queues [event] with small, non-personal [props].
  void log(String event, [Map<String, Object?> props = const {}]) {
    // Off in debug builds and tests unless --dart-define=ANALYTICS_DEBUG=true,
    // so development sessions do not pollute the dashboard.
    if (!enabled) return;
    _logFirebase(event, props);
    _queue.add({
      'event': event,
      if (props.isNotEmpty) 'props': props,
      'ts': DateTime.now().millisecondsSinceEpoch,
    });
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

  Future<void> _persist() async {
    try {
      final prefs = await SharedPreferences.getInstance();
      await prefs.setString(_queueKey, jsonEncode(_queue));
    } catch (_) {}
  }
}

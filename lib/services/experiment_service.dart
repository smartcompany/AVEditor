import 'dart:async';
import 'dart:convert';

import 'package:aveditor/services/analytics_service.dart';
import 'package:aveditor/services/credit_service.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/widgets.dart';
import 'package:http/http.dart' as http;
import 'package:shared_preferences/shared_preferences.dart';

/// Which of two screens to show, as the dashboard's A/B tab says: one of them
/// to everyone, or each to a part of the people while they are compared.
class ExperimentService {
  ExperimentService({http.Client? httpClient, String? Function()? installId})
    : _http = httpClient ?? http.Client(),
      _installId = installId ?? (() => AnalyticsService.instance.installId);

  static final ExperimentService shared = ExperimentService();

  /// What the home button "auto cut" opens: `album` or `menu`.
  static const autoCutIntro = 'auto_cut_intro';

  /// What the home button "cut video" opens: `album` or `menu`.
  static const videoCutIntro = 'video_cut_intro';

  /// What the home button "new video" opens: `album` or `empty`, a project
  /// without a video.
  static const newVideoIntro = 'new_video_intro';

  /// The variant of all that goes straight to the files.
  static const album = 'album';

  /// The variant of [newVideoIntro] that opens the editor at once.
  static const empty = 'empty';

  /// Every test of the app, with its two screens (A, B).
  static const variants = {
    autoCutIntro: (album, 'menu'),
    videoCutIntro: (album, 'menu'),
    newVideoIntro: (album, empty),
  };

  static const _cacheKey = 'experiments';
  static const _forcedKey = 'experiments_forced';

  final http.Client _http;
  final String? Function() _installId;
  AppLifecycleListener? _lifecycle;
  Map<String, Map<String, dynamic>> _items = const {};

  /// Screens chosen on this phone in a debug build, by test.
  Map<String, String> _forced = const {};

  /// Uses what was kept, fetches, and fetches again whenever the app is
  /// opened anew.
  Future<void> start() async {
    _lifecycle ??= AppLifecycleListener(onShow: () => unawaited(refresh()));
    final prefs = await SharedPreferences.getInstance();
    final kept = prefs.getString(_cacheKey);
    if (kept != null) _use(kept);
    if (kDebugMode) {
      if (prefs.getString(_forcedKey) case final forced?) {
        _forced = Map<String, String>.from(jsonDecode(forced) as Map);
      }
    }
    await refresh();
  }

  Future<void> refresh() async {
    try {
      final response = await _http
          .get(Uri.parse('${CreditService.baseUrl}/api/experiments'))
          .timeout(const Duration(seconds: 12));
      if (response.statusCode != 200) {
        throw StateError('HTTP ${response.statusCode}');
      }
      final body = utf8.decode(response.bodyBytes);
      if (!_use(body)) throw const FormatException('unreadable experiments');
      final prefs = await SharedPreferences.getInstance();
      await prefs.setString(_cacheKey, body);
    } catch (error) {
      debugPrint('[Experiments] not fetched: $error');
    }
  }

  /// Uses [body] as if the server had sent it.
  @visibleForTesting
  void useForTest(String body) => _use(body);

  bool _use(String body) {
    try {
      final json = jsonDecode(body);
      final items = json is Map ? json['items'] : null;
      if (items is! List) return false;
      _items = {
        for (final item in items)
          if (item case {'id': final String id})
            id: Map<String, dynamic>.from(item),
      };
      return true;
    } on FormatException {
      return false;
    }
  }

  /// Debug builds only: what [force] set for [test], null = as the server says.
  String? forcedOf(String test) => _forced[test];

  /// Debug builds only: always show [variant] in [test] on this phone; null
  /// goes back to what the server says. Kept over restarts, never counted.
  Future<void> force(String test, String? variant) async {
    if (!kDebugMode) return;
    _forced = {
      for (final MapEntry(:key, :value) in _forced.entries)
        if (key != test) key: value,
      test: ?variant,
    };
    final prefs = await SharedPreferences.getInstance();
    await prefs.setString(_forcedKey, jsonEncode(_forced));
  }

  /// The screen this device gets in [test], counted as seen while two are
  /// compared: call it only when the screen really opens. Null while the
  /// server has not said (first start, offline): nothing is counted then.
  String? enter(String test) {
    if (_forced[test] case final forced?) return forced;
    switch (_items[test]) {
      case {'fixed': final String variant}:
        return variant;
      case {
        'run': final int run,
        'a': final String a,
        'b': final String b,
        'share': final num share,
      }:
        final installId = _installId();
        if (installId == null) return null;
        final variant = bucketOf('$test:$run:$installId') < share ? b : a;
        AnalyticsService.instance.log('ab_exposure', {
          'test': test,
          'run': run,
          'variant': variant,
          'installer': AnalyticsService.instance.installer,
        });
        return variant;
      case _:
        return null;
    }
  }

  /// 0 to 99, always the same for the same [text] (32-bit FNV-1a, then mixed
  /// so that close texts do not land close together).
  @visibleForTesting
  static int bucketOf(String text) {
    const mask = 0xffffffff;
    var hash = 0x811c9dc5;
    for (final byte in utf8.encode(text)) {
      hash = ((hash ^ byte) * 0x01000193) & mask;
    }
    hash ^= hash >> 16;
    hash = (hash * 0x85ebca6b) & mask;
    hash ^= hash >> 13;
    return hash % 100;
  }
}

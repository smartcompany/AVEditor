import 'dart:convert';

import 'package:aveditor/services/analytics_service.dart';
import 'package:aveditor/utils/error_props.dart';
import 'package:aveditor/models/auto_cut_example.dart';
import 'package:aveditor/models/auto_cut_theme.dart';
import 'package:aveditor/models/beat_hit.dart';
import 'package:aveditor/models/video_effect.dart';
import 'package:aveditor/services/text_template_pack_service.dart';
import 'package:flutter/foundation.dart';
import 'package:http/http.dart' as http;
import 'package:shared_preferences/shared_preferences.dart';

/// Auto-cut themes from the server, and the colour looks and video effects
/// they and the editor use. The app has none of its own: it uses the lists
/// fetched at launch, else the ones kept from an earlier launch. With neither,
/// all are empty and the app does not offer them.
class AutoCutThemeService extends ChangeNotifier {
  AutoCutThemeService({http.Client? httpClient})
    : _http = httpClient ?? http.Client();

  static final AutoCutThemeService shared = AutoCutThemeService();

  static const _cacheKey = 'auto_cut_themes';

  final http.Client _http;
  int? _version;
  List<AutoCutTheme> _themes = const [];

  List<VideoLook> _looks = const [];
  List<VideoEffect> _effects = const [];
  List<BeatMotionShape> _motions = const [];
  AutoCutExample? _example;

  List<VideoLook> get looks => _looks;
  List<VideoEffect> get effects => _effects;

  VideoLook? lookById(String? id) =>
      _looks.where((look) => look.id == id).firstOrNull;
  VideoEffect? effectById(String? id) =>
      _effects.where((effect) => effect.id == id).firstOrNull;

  /// Movement of a beat hit; null for one the server no longer sends.
  BeatMotionShape? motionByKind(String kind) =>
      _motions.where((motion) => motion.kind == kind).firstOrNull;

  /// What [theme] puts on a cut. One that needs a plan is shown like any
  /// other; saving the video asks for the plan or an ad.
  VideoLook? lookOf(AutoCutTheme theme) => lookById(theme.lookId);
  VideoEffect? effectOf(AutoCutTheme theme) => effectById(theme.effectId);

  /// Played on the auto cut page before anything is added; null = the server
  /// has none.
  AutoCutExample? get example => _example;

  /// In the order the server lists them.
  List<AutoCutTheme> get themes => _themes;

  /// The kept list first, so auto cut is there at once, then the server's.
  Future<void> load() async {
    final prefs = await SharedPreferences.getInstance();
    final kept = prefs.getString(_cacheKey);
    if (kept != null) _tryUse(kept);

    final fetched = await _fetch();
    if (fetched == null) return;
    final before = _version;
    if (!_tryUse(fetched)) {
      _logFailed(const FormatException('unreadable themes'));
      return;
    }
    if (_version != before) {
      await prefs.setString(_cacheKey, fetched);
    }
  }

  /// Without a kept list the auto cut button stays hidden: `themes` 0.
  void _logFailed(Object error) {
    AnalyticsService.instance.log('auto_cut_themes_failed', {
      'themes': _themes.length,
      ...errorProps(error),
    });
  }

  static Uri get _server {
    final remote = TextTemplatePackService.instance.remoteBaseUrl.trim();
    return Uri.parse(
      remote.isEmpty ? TextTemplatePackService.defaultRemoteBaseUrl : remote,
    );
  }

  Future<String?> _fetch() async {
    try {
      final response = await _http
          .get(_server.resolve('/api/auto-cut/themes'))
          .timeout(const Duration(seconds: 12));
      if (response.statusCode != 200) {
        throw StateError('HTTP ${response.statusCode}');
      }
      return utf8.decode(response.bodyBytes);
    } catch (error) {
      debugPrint('[AutoCut] themes not fetched: $error');
      _logFailed(error);
      return null;
    }
  }

  /// Uses [body] as if the server had sent it.
  @visibleForTesting
  void useForTest(String body) => _tryUse(body);

  /// False when [body] is not a theme list; what is shown then stays.
  bool _tryUse(String body) {
    final Object? json;
    try {
      json = jsonDecode(body);
    } on FormatException catch (error) {
      debugPrint('[AutoCut] themes unreadable: $error');
      return false;
    }
    if (json is! Map) return false;
    final version = json['version'];
    final items = json['items'];
    if (version is! int || items is! List) return false;
    if (version == _version) return true;
    _version = version;
    _themes = _parse(items, AutoCutTheme.tryParse);
    _looks = _parse(json['looks'], VideoLook.tryParse);
    _effects = _parse(json['effects'], VideoEffect.tryParse);
    _motions = _parse(json['beatMotions'], BeatMotionShape.tryParse);
    _example = AutoCutExample.tryParse(json['example'], server: _server);
    notifyListeners();
    return true;
  }

  /// Entries this app version understands; a server without the list has none.
  static List<T> _parse<T extends Object>(
    Object? items,
    T? Function(Object? json) tryParse,
  ) => List.unmodifiable([
    if (items is List)
      for (final item in items) ?tryParse(item),
  ]);
}

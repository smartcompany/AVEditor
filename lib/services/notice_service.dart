import 'dart:async';
import 'dart:convert';

import 'package:aveditor/models/notice.dart';
import 'package:aveditor/services/analytics_service.dart';
import 'package:aveditor/services/credit_service.dart';
import 'package:flutter/widgets.dart';
import 'package:http/http.dart' as http;
import 'package:shared_preferences/shared_preferences.dart';

/// Notices from the dashboard, and whether there is one the user has not seen
/// (the dot on Home's notices button).
class NoticeService extends ChangeNotifier {
  NoticeService({http.Client? httpClient})
    : _http = httpClient ?? http.Client();

  static final NoticeService shared = NoticeService();

  static const _cacheKey = 'notices';
  static const _seenKey = 'notices_seen_until';

  final http.Client _http;
  List<Notice> _notices = const [];
  DateTime? _seenUntil;

  /// Pushed while the app was open: new again, also when seen before.
  final Set<String> _pushed = {};
  bool _failed = false;
  AppLifecycleListener? _lifecycle;

  /// Newest first.
  List<Notice> get notices => _notices;

  /// A push about [noticeId] came in while the app is open.
  Future<void> onPush(String? noticeId) {
    if (noticeId != null) _pushed.add(noticeId);
    return refresh();
  }

  Notice? byId(String id) =>
      _notices.where((notice) => notice.id == id).firstOrNull;

  /// The last fetch gave nothing; [notices] are the ones kept before.
  bool get failed => _failed;

  bool isNew(Notice notice) {
    if (_pushed.contains(notice.id)) return true;
    final seen = _seenUntil;
    // Kept in milliseconds: a finer time would never count as seen.
    return seen != null &&
        notice.publishedAt.millisecondsSinceEpoch > seen.millisecondsSinceEpoch;
  }

  bool get hasNew => _notices.any(isNew);

  /// Shows what was kept, fetches, and fetches again whenever the app is
  /// opened anew.
  Future<void> start() async {
    _lifecycle ??= AppLifecycleListener(onShow: () => unawaited(refresh()));
    final prefs = await SharedPreferences.getInstance();
    final kept = prefs.getString(_cacheKey);
    if (kept != null) _use(kept);
    await refresh();
  }

  Future<void> refresh() async {
    final prefs = await SharedPreferences.getInstance();
    // What went out before the app was installed is no news to its user.
    final seen = prefs.getInt(_seenKey);
    _seenUntil = seen == null
        ? await AnalyticsService.installedAt()
        : DateTime.fromMillisecondsSinceEpoch(seen);
    try {
      final response = await _http
          .get(Uri.parse('${CreditService.baseUrl}/api/notices'))
          .timeout(const Duration(seconds: 12));
      if (response.statusCode != 200) {
        throw StateError('HTTP ${response.statusCode}');
      }
      final body = utf8.decode(response.bodyBytes);
      if (!_use(body)) throw const FormatException('unreadable notices');
      _failed = false;
      await prefs.setString(_cacheKey, body);
    } catch (error) {
      debugPrint('[Notices] not fetched: $error');
      _failed = true;
    }
    notifyListeners();
  }

  bool _use(String body) {
    try {
      final json = jsonDecode(body);
      final items = json is Map ? json['items'] : null;
      if (items is! List) return false;
      _notices = [for (final item in items) ?Notice.tryParse(item)]
        ..sort((a, b) => b.publishedAt.compareTo(a.publishedAt));
      return true;
    } on FormatException {
      return false;
    }
  }

  /// The user has the list in front of them. By the newest notice, not by the
  /// phone's clock, which may be off.
  Future<void> markSeen() async {
    if (!hasNew) return;
    final newest = _notices.first.publishedAt;
    _seenUntil = newest;
    _pushed.clear();
    notifyListeners();
    final prefs = await SharedPreferences.getInstance();
    await prefs.setInt(_seenKey, newest.millisecondsSinceEpoch);
  }

  @override
  void dispose() {
    _lifecycle?.dispose();
    super.dispose();
  }
}

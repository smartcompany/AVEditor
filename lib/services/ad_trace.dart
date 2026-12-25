import 'package:aveditor/services/analytics_service.dart';

/// One full-screen ad attempt, logged for retention analysis: how long the
/// user waited for it (`ad_shown`), how long it stayed up and whether the
/// reward came (`ad_closed`), or why nothing showed (`ad_failed`).
class AdTrace {
  AdTrace(this.placement) : _startedAt = DateTime.now();

  /// Where the ad was asked for: `auto_captions`, `export_premium`.
  final String placement;
  final DateTime _startedAt;
  DateTime? _shownAt;
  String? _format;
  bool _done = false;

  /// [error]: a failed first try before this ad showed (e.g. `show:1`).
  void shown(String format, {String? error}) {
    if (_shownAt != null || _done) return;
    _shownAt = DateTime.now();
    _format = format;
    AnalyticsService.instance.log('ad_shown', {
      'placement': placement,
      'format': format,
      'wait_ms': _shownAt!.difference(_startedAt).inMilliseconds,
      'retried_after': ?error,
    });
  }

  void closed({required bool earned}) {
    final shownAt = _shownAt;
    if (_done || shownAt == null) return;
    _done = true;
    AnalyticsService.instance.log('ad_closed', {
      'placement': placement,
      'format': ?_format,
      'watch_s': DateTime.now().difference(shownAt).inSeconds,
      'earned': earned,
    });
  }

  /// [reason]: `no_unit`, `no_fill`, `show_error`, `timeout`, `offline`.
  /// [error]: the ad SDK's code, e.g. `load:3`.
  void failed(String reason, {String? error}) {
    if (_done || _shownAt != null) return;
    _done = true;
    AnalyticsService.instance.log('ad_failed', {
      'placement': placement,
      'reason': reason,
      'error': ?error,
      'wait_ms': DateTime.now().difference(_startedAt).inMilliseconds,
    });
  }
}

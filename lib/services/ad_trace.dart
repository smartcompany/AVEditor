import 'package:aveditor/services/analytics_service.dart';
import 'package:google_mobile_ads/google_mobile_ads.dart';

/// One full-screen ad attempt, logged for retention analysis: how long the
/// user waited for it (`ad_shown`), how long it stayed up and whether the
/// reward came (`ad_closed`), or why nothing showed (`ad_failed`). What the
/// ad earned (`ad_revenue`) is set against the AI cost on the dashboard.
class AdTrace {
  AdTrace(this.placement, {this.action}) : _startedAt = DateTime.now();

  /// Where the ad was asked for: `auto_captions`, `export_premium`.
  final String placement;

  /// The AI feature the ad pays for (its id on the server, e.g.
  /// `scene_captions`); null for ads that pay for no AI call.
  final String? action;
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
      'action': ?action,
      'format': format,
      'wait_ms': _shownAt!.difference(_startedAt).inMilliseconds,
      'retried_after': ?error,
    });
  }

  /// AdMob's value for this impression ([Ad]'s `onPaidEvent`). May come
  /// before or after [shown], and zero values count too.
  void paid(
    Ad ad,
    double valueMicros,
    PrecisionType precision,
    String currencyCode,
  ) {
    AnalyticsService.instance.log('ad_revenue', {
      'placement': placement,
      'action': ?action,
      'format': ad is RewardedAd ? 'rewarded' : 'interstitial',
      'value': valueMicros / 1000000,
      'currency': currencyCode,
      'precision': precision.name,
    });
  }

  void closed({required bool earned}) {
    final shownAt = _shownAt;
    if (_done || shownAt == null) return;
    _done = true;
    AnalyticsService.instance.log('ad_closed', {
      'placement': placement,
      'action': ?action,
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
      'action': ?action,
      'reason': reason,
      'error': ?error,
      'wait_ms': DateTime.now().difference(_startedAt).inMilliseconds,
    });
  }
}

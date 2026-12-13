import 'dart:async';
import 'dart:convert';
import 'dart:io' show Platform;

import 'package:aveditor/services/analytics_service.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';
import 'package:http/http.dart' as http;
import 'package:shared_preferences/shared_preferences.dart';

/// Apple Search Ads attribution for this install (iOS 14.3+, no tracking
/// prompt): asks iOS for an AdServices token, trades it at Apple's API for
/// campaign / ad group / keyword ids, and logs `install_attribution` once so
/// the dashboard can tie later behavior to the ad keyword.
class InstallAttributionService {
  InstallAttributionService._();

  static final InstallAttributionService instance =
      InstallAttributionService._();

  static const _channel = MethodChannel('aveditor/attribution');
  static const _api = 'https://api-adservices.apple.com/api/v1/';
  static const _doneKey = 'install_attribution_done';
  static const _triesKey = 'install_attribution_tries';

  /// Launches to keep trying when Apple can't be reached (the token is only
  /// good for 24 hours after install anyway).
  static const _maxLaunches = 3;

  bool _running = false;

  Future<void> run() async {
    if (kIsWeb || !Platform.isIOS || _running) return;
    _running = true;
    try {
      final prefs = await SharedPreferences.getInstance();
      if (prefs.getBool(_doneKey) ?? false) return;
      final tries = (prefs.getInt(_triesKey) ?? 0) + 1;
      await prefs.setInt(_triesKey, tries);
      final props = await _lookup();
      if (props == null) {
        if (tries >= _maxLaunches) {
          await prefs.setBool(_doneKey, true);
          AnalyticsService.instance.log('install_attribution', {
            'status': 'unavailable',
          });
        }
        return;
      }
      await prefs.setBool(_doneKey, true);
      AnalyticsService.instance.log('install_attribution', props);
    } catch (e) {
      debugPrint('[attribution] failed: $e');
    } finally {
      _running = false;
    }
  }

  /// Attribution props, or null to try again on a later launch.
  Future<Map<String, Object?>?> _lookup() async {
    final String? token;
    try {
      token = await _channel.invokeMethod<String>('token');
    } on PlatformException catch (e) {
      // No token (e.g. simulator, old iOS): nothing to attribute.
      debugPrint('[attribution] no token: ${e.code} ${e.message}');
      return {'status': 'no_token'};
    } on MissingPluginException {
      return {'status': 'no_token'};
    }
    if (token == null || token.isEmpty) return {'status': 'no_token'};

    // Apple may need a few seconds after install before the record exists
    // (404); it asks clients to retry.
    for (var attempt = 0; attempt < 3; attempt++) {
      if (attempt > 0) await Future<void>.delayed(const Duration(seconds: 5));
      final http.Response res;
      try {
        res = await http
            .post(
              Uri.parse(_api),
              headers: {'Content-Type': 'text/plain'},
              body: token,
            )
            .timeout(const Duration(seconds: 10));
      } catch (e) {
        debugPrint('[attribution] request failed: $e');
        return null;
      }
      if (res.statusCode == 404) continue;
      if (res.statusCode == 400) return {'status': 'invalid_token'};
      if (res.statusCode != 200) return null;
      final json = jsonDecode(res.body);
      if (json is! Map) return {'status': 'bad_response'};
      final attributed = json['attribution'] == true;
      return {
        'status': 'ok',
        'ad': attributed,
        if (attributed) ...{
          'campaign_id': json['campaignId'],
          'ad_group_id': json['adGroupId'],
          'keyword_id': json['keywordId'],
          'ad_id': json['adId'],
          'country': json['countryOrRegion'],
          'conversion': json['conversionType'],
        },
      };
    }
    return null;
  }
}

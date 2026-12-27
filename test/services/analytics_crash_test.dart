import 'dart:convert';

import 'package:aveditor/services/analytics_service.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:shared_preferences/shared_preferences.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  test('a crash is logged where the user was', () async {
    SharedPreferences.setMockInitialValues({
      'analytics_install_id': 'test-install',
      'analytics_last': jsonEncode({
        'event': 'clip_speed_changed',
        'ts': 1000,
        'sid': 'old',
        'scr': 'editor',
        'version': '1.0.14+48',
        'error': false,
      }),
    });
    final sent = <Map<String, dynamic>>[];
    final client = MockClient((request) async {
      final body = jsonDecode(request.body) as Map<String, dynamic>;
      sent.addAll((body['events'] as List).cast());
      return http.Response('{}', 200);
    });
    await http.runWithClient(() async {
      final analytics = AnalyticsService.instance..enabled = true;
      await analytics.logLastRunCrashed();
      analytics.enterScreen('editor');
      analytics.logUncaught(StateError('broken /private/x.mov'));
      analytics.logUncaught(StateError('broken /private/x.mov'));
      await analytics.flush();
    }, () => client);

    final crashes = sent.where((e) => e['event'] == 'app_crash').toList();
    expect(crashes, hasLength(2));
    expect(crashes[0], {
      'event': 'app_crash',
      'ts': 1001,
      'sid': 'old',
      'scr': 'editor',
      'props': {
        'kind': 'closed',
        'after': 'clip_speed_changed',
        'version': '1.0.14+48',
      },
    });
    expect(crashes[1]['scr'], 'editor');
    expect(crashes[1]['props'], {
      'kind': 'error',
      'error': 'StateError',
      'msg': 'Bad state: broken <path>',
      'after': 'screen_view',
    });
    // Next time this run's crash marker means the error logged above.
    final prefs = await SharedPreferences.getInstance();
    final last = jsonDecode(prefs.getString('analytics_last')!) as Map;
    expect(last['error'], isTrue);
  });
}

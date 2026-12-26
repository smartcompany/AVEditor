import 'dart:convert';

import 'package:aveditor/services/analytics_service.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:shared_preferences/shared_preferences.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  test('events the last run could not send are sent once, first', () async {
    SharedPreferences.setMockInitialValues({
      'analytics_install_id': 'test-install',
      'analytics_queue': jsonEncode([
        {'event': 'export_started', 'ts': 1, 'sid': 'old'},
      ]),
    });
    final sent = <String>[];
    final client = MockClient((request) async {
      final body = jsonDecode(request.body) as Map<String, dynamic>;
      for (final event in body['events'] as List) {
        sent.add((event as Map)['event'] as String);
      }
      return http.Response('{}', 200);
    });
    await http.runWithClient(() async {
      final analytics = AnalyticsService.instance..enabled = true;
      // The first screen opens before the saved events are read.
      analytics.enterScreen('home');
      await Future<void>.delayed(Duration.zero);
      await analytics.init();
      await analytics.flush();
    }, () => client);
    expect(sent, ['export_started', 'screen_view', 'app_open']);
  });
}

import 'package:aveditor/screens/debug_experiments_screen.dart';
import 'package:aveditor/services/experiment_service.dart';
import 'package:aveditor/theme/app_theme.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:shared_preferences/shared_preferences.dart';

void main() {
  const test = ExperimentService.autoCutIntro;
  const body = '{"items":[{"id":"$test","fixed":"menu"}]}';

  testWidgets('the choice on the phone wins, is kept, and can be undone', (
    tester,
  ) async {
    SharedPreferences.setMockInitialValues({});
    final service = ExperimentService.shared..useForTest(body);
    await tester.pumpWidget(
      MaterialApp(theme: AppTheme.dark(), home: const DebugExperimentsScreen()),
    );
    expect(service.enter(test), 'menu');

    await tester.tap(find.byKey(const Key('ab-$test-album')));
    await tester.pumpAndSettle();
    expect(service.enter(test), 'album');
    expect(service.forcedOf(ExperimentService.videoCutIntro), isNull);

    final restarted = ExperimentService(
      httpClient: MockClient((_) async => http.Response(body, 200)),
    );
    await restarted.start();
    expect(restarted.enter(test), 'album');

    await tester.tap(find.byKey(const Key('ab-$test-server')));
    await tester.pumpAndSettle();
    expect(service.enter(test), 'menu');
  });
}

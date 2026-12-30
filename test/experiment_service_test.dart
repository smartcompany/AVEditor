import 'dart:convert';

import 'package:aveditor/services/experiment_service.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:uuid/uuid.dart';

String _body(Map<String, Object?> item) => jsonEncode({
  'items': [
    {'id': ExperimentService.newVideoIntro, ...item},
  ],
});

String _running({int run = 1, int share = 50}) =>
    _body({'run': run, 'a': 'album', 'b': 'empty', 'share': share});

void main() {
  // Every tap is printed otherwise: tens of thousands of lines.
  final print = debugPrint;
  setUpAll(() => debugPrint = (_, {wrapWidth}) {});
  tearDownAll(() => debugPrint = print);
  TestWidgetsFlutterBinding.ensureInitialized();

  String? enter(String body, String? installId) => (ExperimentService(
    installId: () => installId,
  )..useForTest(body)).enter(ExperimentService.newVideoIntro);

  test('fixed: everyone gets that screen', () {
    expect(enter(_body({'fixed': 'album'}), 'x'), 'album');
    expect(enter(_body({'fixed': 'empty'}), null), 'empty');
  });

  test('nothing from the server, or no install id yet: no answer', () {
    expect(enter('{"items":[]}', 'x'), isNull);
    expect(enter('<html>', 'x'), isNull);
    expect(enter(_body({}), 'x'), isNull);
    expect(enter(_running(), null), isNull);
  });

  test('people are split as set, stay put, and are mixed anew next run', () {
    const uuid = Uuid();
    for (final ids in [
      [for (var i = 0; i < 20000; i++) uuid.v4()],
      [for (var i = 0; i < 20000; i++) 'device-$i'],
    ]) {
      double partOfB(int share) =>
          ids
              .where((id) => enter(_running(share: share), id) == 'empty')
              .length /
          ids.length;
      expect(partOfB(50), closeTo(0.5, 0.015));
      expect(partOfB(10), closeTo(0.1, 0.01));
      final moved = ids.where((id) {
        final first = enter(_running(), id);
        expect(enter(_running(), id), first);
        return enter(_running(run: 2), id) != first;
      });
      expect(moved.length / ids.length, closeTo(0.5, 0.015));
    }
  });

  test('offline: what was fetched last still counts', () async {
    SharedPreferences.setMockInitialValues({});
    final online = ExperimentService(
      installId: () => 'x',
      httpClient: MockClient((request) async {
        expect(request.url.path, '/api/experiments');
        return http.Response(_body({'fixed': 'album'}), 200);
      }),
    );
    await online.start();
    expect(online.enter(ExperimentService.newVideoIntro), 'album');

    final offline = ExperimentService(
      installId: () => 'x',
      httpClient: MockClient((_) async => http.Response('', 503)),
    );
    await offline.start();
    expect(offline.enter(ExperimentService.newVideoIntro), 'album');
  });
}

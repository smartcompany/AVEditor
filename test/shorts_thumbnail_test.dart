import 'dart:io';

import 'package:aveditor/services/shorts_thumbnail_service.dart';
import 'package:aveditor/services/youtube_upload_service.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:shared_preferences/shared_preferences.dart';

void main() {
  final binding = TestWidgetsFlutterBinding.ensureInitialized();
  late Directory tmp;
  late DateTime now;
  late List<http.Request> sent;
  late int status;
  late List<Object?> bySystem;
  MethodCall? handed;
  String? token;

  /// A new one is a new start of the app.
  ShortsThumbnailService app({bool ios = true}) => ShortsThumbnailService(
    upload: YouTubeUploadService(
      client: MockClient((request) async {
        sent.add(request);
        return http.Response('{}', status);
      }),
    ),
    silentToken: () async => token,
    folder: () async => Directory('${tmp.path}/kept'),
    now: () => now,
    systemSends: ios,
  );

  setUp(() async {
    SharedPreferences.setMockInitialValues({});
    tmp = await Directory.systemTemp.createTemp('shorts_thumbnail');
    now = DateTime(2026, 12, 26, 20);
    sent = [];
    status = 200;
    bySystem = [];
    handed = null;
    token = 'later';
    binding.defaultBinaryMessenger.setMockMethodCallHandler(
      ShortsThumbnailService.channel,
      (call) async {
        if (call.method == 'schedule') {
          handed = call;
          return null;
        }
        final results = bySystem;
        bySystem = [];
        return results;
      },
    );
    addTearDown(() => tmp.delete(recursive: true));
  });

  Future<void> upload(ShortsThumbnailService service) async {
    final image = File('${tmp.path}/thumb.png');
    await image.writeAsBytes([1, 2, 3]);
    await service.schedule(
      videoId: 'abc',
      imagePath: image.path,
      accessToken: 'first',
    );
    // The editor's own file may be cleaned up.
    await image.delete();
  }

  void pass(Duration time) => now = now.add(time);
  bool kept() => File('${tmp.path}/kept/abc.png').existsSync();

  test('iOS gets every send with all they need', () async {
    await upload(app());
    final args = handed!.arguments as Map;
    expect(args['url'], contains('thumbnails/set?videoId=abc'));
    expect(args['headers'], {
      'Authorization': 'Bearer first',
      'Content-Type': 'image/png',
    });
    expect(File(args['path'] as String).existsSync(), isTrue);
    expect(args['due'], [
      for (final delay in ShortsThumbnailService.delays)
        now.add(delay).millisecondsSinceEpoch,
    ]);
  });

  test('what iOS sent is not sent again', () async {
    await upload(app());
    final due = (handed!.arguments as Map)['due'] as List;
    pass(const Duration(minutes: 3));
    bySystem = [
      for (final time in due.take(3)) {'id': 'abc', 'due': time, 'status': 200},
    ];
    await app().sendDue();
    expect(sent, isEmpty);
    expect(kept(), isTrue, reason: 'more sends to come');

    pass(const Duration(minutes: 30));
    bySystem = [
      {'id': 'abc', 'due': due.last, 'status': 200},
    ];
    await app().sendDue();
    expect(sent, isEmpty);
    expect(kept(), isFalse);
  });

  for (final ios in [true, false]) {
    test('missed ones go out once on the next open (ios $ios)', () async {
      await upload(app(ios: ios));
      pass(const Duration(seconds: 20));
      await app(ios: ios).sendDue();
      expect(sent, isEmpty, reason: 'too early');

      pass(const Duration(hours: 2));
      await app(ios: ios).sendDue();
      expect(sent, hasLength(1));
      expect(sent.single.headers['Authorization'], 'Bearer later');
      expect(sent.single.bodyBytes, [1, 2, 3]);
      expect(kept(), isFalse);
      await app(ios: ios).sendDue();
      expect(sent, hasLength(1));
    });
  }

  test('signed out or YouTube down: kept for the next time', () async {
    await upload(app());
    pass(const Duration(hours: 1));
    token = null;
    await app().sendDue();
    expect(sent, isEmpty);
    token = 'later';
    status = 503;
    await app().sendDue();
    expect(kept(), isTrue);
    status = 200;
    await app().sendDue();
    expect(sent, hasLength(2));
    expect(kept(), isFalse);
  });

  test('refused for good, or too late: given up', () async {
    await upload(app());
    pass(const Duration(hours: 1));
    status = 404;
    await app().sendDue();
    expect(kept(), isFalse);

    sent.clear();
    await upload(app());
    pass(const Duration(days: 3));
    await app().sendDue();
    expect(sent, isEmpty);
    expect(kept(), isFalse);
  });
}

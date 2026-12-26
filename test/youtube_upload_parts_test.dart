import 'dart:io';
import 'dart:typed_data';

import 'package:aveditor/services/youtube_errors.dart';
import 'package:aveditor/services/youtube_upload_service.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';

/// Stands in for YouTube's resumable upload.
class _YouTube {
  _YouTube(this.length);

  final int length;
  final received = BytesBuilder();
  final partSizes = <int>[];
  var requests = 0;

  /// What happens to the nth part request (from 1); null = goes well.
  Object? Function(int request)? trouble;

  late final client = MockClient((request) async {
    if (request.method == 'POST') {
      return http.Response(
        '',
        200,
        headers: {'location': 'https://example.com/session'},
      );
    }
    final range = request.headers['Content-Range']!;
    if (range.startsWith('bytes */')) return _state();
    requests++;
    final problem = trouble?.call(requests);
    if (problem is int) return http.Response('{}', problem);
    final start = int.parse(range.substring(6, range.indexOf('-')));
    expect(start, received.length, reason: 'goes on where YouTube is');
    if (problem == 'half') {
      // The connection drops with part of it through.
      final half = request.bodyBytes.length ~/ 2;
      received.add(request.bodyBytes.sublist(0, half));
      throw http.ClientException('Write failed');
    }
    partSizes.add(request.bodyBytes.length);
    received.add(request.bodyBytes);
    return _state();
  });

  http.Response _state() => received.length == length
      ? http.Response('{"id": "abc"}', 200)
      : http.Response(
          '',
          308,
          headers: {
            if (received.length > 0) 'range': 'bytes=0-${received.length - 1}',
          },
        );
}

void main() {
  const mib = 1024 * 1024;
  const length = 20 * mib + 123;
  late Directory dir;
  late File file;
  late Uint8List bytes;

  setUp(() async {
    dir = await Directory.systemTemp.createTemp('yt_parts');
    file = File('${dir.path}/video.mp4');
    bytes = Uint8List.fromList([
      for (var i = 0; i < length; i++) (i * 31 + i ~/ 977) & 0xFF,
    ]);
    await file.writeAsBytes(bytes);
  });
  tearDown(() => dir.delete(recursive: true));

  Future<String> upload(_YouTube youTube, {List<double>? progress}) =>
      YouTubeUploadService(
        client: youTube.client,
        pause: (_) async {},
      ).uploadShort(
        filePath: file.path,
        accessToken: 'token',
        title: 't',
        description: '',
        privacyStatus: 'private',
        madeForKids: false,
        onProgress: progress?.add,
      );

  test('a big file goes in parts, never at once', () async {
    final youTube = _YouTube(length);
    final progress = <double>[];
    expect(await upload(youTube, progress: progress), 'abc');
    expect(youTube.partSizes, [8 * mib, 8 * mib, 4 * mib + 123]);
    expect(youTube.received.toBytes(), bytes);
    expect(progress.first, 0);
    expect(progress.last, 1);
    expect(progress, [...progress]..sort());
  });

  test('a dropped connection goes on from what arrived', () async {
    final youTube = _YouTube(length)
      ..trouble = (n) => switch (n) {
        2 => 'half',
        3 => 503,
        _ => null,
      };
    expect(await upload(youTube), 'abc');
    expect(youTube.received.toBytes(), bytes);
  });

  test('gives up when it never works, at once when YouTube says no', () async {
    final down = _YouTube(length)..trouble = (_) => 503;
    await expectLater(upload(down), throwsA(isA<YouTubeApiException>()));
    expect(down.requests, 6);

    final refused = _YouTube(length)..trouble = (_) => 403;
    await expectLater(upload(refused), throwsA(isA<YouTubeApiException>()));
    expect(refused.requests, 1);
  });
}

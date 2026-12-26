import 'dart:async';
import 'dart:convert';
import 'dart:io';
import 'dart:math' as math;

import 'package:aveditor/services/analytics_service.dart';
import 'package:aveditor/utils/error_props.dart';
import 'package:aveditor/models/video_project.dart';
import 'package:aveditor/services/youtube_errors.dart';
import 'package:flutter/foundation.dart';
import 'package:http/http.dart' as http;

/// Uploads an exported MP4 with YouTube Data API `videos.insert` (resumable).
class YouTubeUploadService {
  YouTubeUploadService({
    http.Client? client,
    @visibleForTesting Future<void> Function(Duration)? pause,
  }) : _client = client ?? http.Client(),
       _pause = pause ?? Future<void>.delayed;

  final http.Client _client;

  /// Waits between tries.
  final Future<void> Function(Duration) _pause;

  Future<String> uploadShort({
    required String filePath,
    required String accessToken,
    required String title,
    required String description,
    required String privacyStatus,
    required bool madeForKids,
    List<String> tags = const [],
    bool containsSyntheticMedia = false,
    bool paidPromotion = false,
    void Function(double progress)? onProgress,
  }) async {
    final file = File(filePath);
    if (!await file.exists()) {
      throw StateError('Exported video not found');
    }
    final length = await file.length();
    final parts = <String>['snippet', 'status'];
    final snippet = <String, Object>{
      'title': title,
      'description': description,
      'categoryId': '22',
      if (tags.isNotEmpty) 'tags': tags,
    };
    final status = <String, Object>{
      'privacyStatus': privacyStatus,
      'selfDeclaredMadeForKids': madeForKids,
      if (containsSyntheticMedia) 'containsSyntheticMedia': true,
    };
    final metadata = <String, Object>{'snippet': snippet, 'status': status};
    if (paidPromotion) {
      parts.add('paidProductPlacementDetails');
      metadata['paidProductPlacementDetails'] = {
        'hasPaidProductPlacement': true,
      };
    }
    debugPrint('[YouTubeUpload] 업로드 세션 요청 $length바이트');
    final start = await _client.post(
      Uri.parse(
        'https://www.googleapis.com/upload/youtube/v3/videos'
        '?uploadType=resumable&part=${parts.join(',')}',
      ),
      headers: {
        'Authorization': 'Bearer $accessToken',
        'Content-Type': 'application/json; charset=UTF-8',
        'X-Upload-Content-Length': '$length',
        'X-Upload-Content-Type': 'video/*',
      },
      body: jsonEncode(metadata),
    );
    if (start.statusCode != 200) {
      debugPrint('[YouTubeUpload] 세션 실패 ${start.statusCode} ${start.body}');
      throw YouTubeApiException.fromResponse(
        step: 'upload',
        statusCode: start.statusCode,
        body: start.body,
      );
    }
    final location = start.headers['location'];
    if (location == null || location.isEmpty) {
      debugPrint('[YouTubeUpload] 세션 응답에 업로드 주소 없음');
      throw StateError('YouTube upload location missing');
    }
    debugPrint('[YouTubeUpload] 업로드 세션 준비됨');

    final body = await _sendInParts(
      file,
      length: length,
      session: Uri.parse(location),
      accessToken: accessToken,
      onProgress: onProgress,
    );
    final decoded = jsonDecode(body);
    if (decoded is! Map<String, dynamic>) {
      throw StateError('YouTube upload response was not an object');
    }
    final id = decoded['id'];
    if (id is! String || id.isEmpty) {
      throw StateError('YouTube video id missing');
    }
    return id;
  }

  /// One request per part: handing the socket a whole long video at once
  /// breaks the connection, and a lost one would start again from zero.
  /// YouTube wants a multiple of 256 KiB.
  static const _partBytes = 8 * 1024 * 1024;

  /// Failures in a row before giving up; any progress starts the count over.
  static const _maxFailures = 6;

  static const _partTimeout = Duration(minutes: 5);

  /// Sends [file] to the upload [session] and returns YouTube's final answer.
  /// After a dropped connection it goes on from what YouTube already has.
  Future<String> _sendInParts(
    File file, {
    required int length,
    required Uri session,
    required String accessToken,
    void Function(double progress)? onProgress,
  }) async {
    final auth = {'Authorization': 'Bearer $accessToken'};
    var sent = 0;
    var failures = 0;
    var askWhereToGoOn = false;
    onProgress?.call(0);
    while (true) {
      http.Response? answer;
      Object? problem;
      try {
        if (askWhereToGoOn) {
          answer = await _client
              .put(
                session,
                headers: {...auth, 'Content-Range': 'bytes */$length'},
              )
              .timeout(_partTimeout);
        } else {
          final end = math.min(sent + _partBytes, length);
          final part = await _read(file, sent, end);
          answer = await _client
              .put(
                session,
                headers: {
                  ...auth,
                  'Content-Type': 'video/*',
                  'Content-Range': 'bytes $sent-${end - 1}/$length',
                },
                body: part,
              )
              .timeout(_partTimeout);
        }
      } on http.ClientException catch (error) {
        problem = error;
      } on SocketException catch (error) {
        problem = error;
      } on TimeoutException catch (error) {
        problem = error;
      }

      if (answer != null) {
        final status = answer.statusCode;
        if (status == 200 || status == 201) {
          onProgress?.call(1);
          return answer.body;
        }
        if (status == 308) {
          final has = _receivedBytes(answer.headers['range']);
          if (has > sent) {
            failures = 0;
          } else if (!askWhereToGoOn) {
            problem = const HttpException('upload part not accepted');
          }
          sent = has;
          askWhereToGoOn = false;
          onProgress?.call(sent / length);
          debugPrint('[YouTubeUpload] 전송 $sent/$length');
        } else {
          debugPrint('[YouTubeUpload] 전송 실패 $status ${answer.body}');
          problem = YouTubeApiException.fromResponse(
            step: 'upload',
            statusCode: status,
            body: answer.body,
          );
          // Only YouTube's own hiccups are worth another try.
          if (status < 500) throw problem;
        }
      }

      if (problem != null) {
        failures++;
        debugPrint('[YouTubeUpload] 전송 끊김 $failures: $problem');
        if (failures >= _maxFailures) throw problem;
        askWhereToGoOn = true;
        await _pause(Duration(seconds: 1 << (failures - 1)));
      }
    }
  }

  static Future<Uint8List> _read(File file, int start, int end) async {
    final handle = await file.open();
    try {
      await handle.setPosition(start);
      return await handle.read(end - start);
    } finally {
      await handle.close();
    }
  }

  /// `bytes=0-524287` means 524288 arrived; no header means none did.
  static int _receivedBytes(String? range) {
    final last = RegExp(r'-(\d+)$').firstMatch(range ?? '')?.group(1);
    return last == null ? 0 : int.parse(last) + 1;
  }

  Future<String> uploadProject({
    required VideoProject project,
    required String exportedPath,
    required String accessToken,
    required String title,
    required String description,
    required String privacyStatus,
    required bool madeForKids,
    List<String> tags = const [],
    bool containsSyntheticMedia = false,
    bool paidPromotion = false,
    void Function(double progress)? onProgress,
  }) {
    return uploadShort(
      filePath: exportedPath,
      accessToken: accessToken,
      title: title,
      description: description,
      privacyStatus: privacyStatus,
      madeForKids: madeForKids,
      tags: tags,
      containsSyntheticMedia: containsSyntheticMedia,
      paidPromotion: paidPromotion,
      onProgress: onProgress,
    );
  }

  /// Long enough for YouTube to process most Shorts.
  static const _shortsProcessing = Duration(minutes: 3);

  /// [setThumbnail] for a Short. YouTube only keeps a Short's thumbnail once
  /// the video is processed, and the app's upload-only permission cannot ask
  /// when that is. So it is sent now and, unnoticed, once more later.
  Future<void> setShortsThumbnail({
    required Future<String> Function() accessToken,
    required String videoId,
    required String imagePath,
  }) async {
    unawaited(
      Future<void>.delayed(_shortsProcessing, () async {
        try {
          await setThumbnail(
            accessToken: await accessToken(),
            videoId: videoId,
            imagePath: imagePath,
          );
        } catch (error) {
          debugPrint('[YouTubeUpload] 쇼츠 썸네일 재전송 실패: $error');
          AnalyticsService.instance.log('youtube_thumbnail_failed', {
            'shorts': true,
            'again': true,
            ...errorProps(error),
          });
        }
      }),
    );
    await setThumbnail(
      accessToken: await accessToken(),
      videoId: videoId,
      imagePath: imagePath,
    );
  }

  Future<void> setThumbnail({
    required String accessToken,
    required String videoId,
    required String imagePath,
  }) async {
    final file = File(imagePath);
    final bytes = await file.readAsBytes();
    final lower = imagePath.toLowerCase();
    final type = lower.endsWith('.png') ? 'image/png' : 'image/jpeg';
    debugPrint('[YouTubeUpload] 썸네일 설정 ${bytes.length}바이트');
    final response = await _client.post(
      Uri.parse(
        'https://www.googleapis.com/upload/youtube/v3/thumbnails/set'
        '?videoId=$videoId&uploadType=media',
      ),
      headers: {'Authorization': 'Bearer $accessToken', 'Content-Type': type},
      body: bytes,
    );
    if (response.statusCode != 200) {
      debugPrint(
        '[YouTubeUpload] 썸네일 실패 ${response.statusCode} ${response.body}',
      );
      throw YouTubeApiException.fromResponse(
        step: 'thumbnail',
        statusCode: response.statusCode,
        body: response.body,
      );
    }
    debugPrint('[YouTubeUpload] 썸네일 완료');
  }
}

/// Accepts a bare id or a watch, shorts, embed, or youtu.be link.
String? youtubeVideoId(String raw) {
  final text = raw.trim();
  if (text.isEmpty) return null;
  if (RegExp(r'^[A-Za-z0-9_-]{11}$').hasMatch(text)) return text;
  return RegExp(
    r'(?:youtu\.be/|youtube\.com/(?:watch\?(?:.*&)?v=|shorts/|embed/|live/))([A-Za-z0-9_-]{11})',
  ).firstMatch(text)?.group(1);
}

/// Splits comma-separated tags and keeps YouTube's 500-character budget.
List<String> youtubeTags(String raw) {
  final tags = <String>[];
  var budget = 500;
  for (final part in raw.split(RegExp(r'[,\n]'))) {
    final tag = part.trim();
    if (tag.isEmpty) continue;
    final cost = tag.contains(' ') ? tag.length + 2 : tag.length;
    final separator = tags.isEmpty ? 0 : 1;
    if (separator + cost > budget) break;
    budget -= separator + cost;
    tags.add(tag);
  }
  return tags;
}

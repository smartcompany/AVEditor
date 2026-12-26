import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:aveditor/services/analytics_service.dart';
import 'package:aveditor/services/youtube_auth_service.dart';
import 'package:aveditor/services/youtube_errors.dart';
import 'package:aveditor/services/youtube_upload_service.dart';
import 'package:aveditor/utils/error_props.dart';
import 'package:flutter/services.dart';
import 'package:flutter/widgets.dart';
import 'package:path_provider/path_provider.dart';
import 'package:shared_preferences/shared_preferences.dart';

/// A thumbnail to send again to a Short that YouTube was still processing.
class PendingThumbnail {
  const PendingThumbnail({
    required this.videoId,
    required this.fileName,
    required this.dueMs,
  });

  final String videoId;

  /// In [ShortsThumbnailService]'s folder (its path changes on iOS updates).
  final String fileName;

  /// Sends not done yet, in time order.
  final List<int> dueMs;

  PendingThumbnail withDue(List<int> dueMs) =>
      PendingThumbnail(videoId: videoId, fileName: fileName, dueMs: dueMs);

  Map<String, Object> toJson() => {
    'videoId': videoId,
    'file': fileName,
    'due': dueMs,
  };

  static PendingThumbnail? tryParse(Object? json) {
    if (json case {
      'videoId': final String videoId,
      'file': final String fileName,
      'due': final List<dynamic> due,
    }) {
      return PendingThumbnail(
        videoId: videoId,
        fileName: fileName,
        dueMs: due.whereType<int>().toList(),
      );
    }
    return null;
  }
}

/// YouTube keeps a Short's thumbnail only when it arrives after the video is
/// processed, and the app's upload-only permission cannot ask when that is.
/// So it is sent again later. People leave the app right after an upload:
/// iOS sends it by itself then; what was still missed goes out when the app
/// is opened again.
class ShortsThumbnailService {
  ShortsThumbnailService({
    YouTubeUploadService? upload,
    Future<String?> Function()? silentToken,
    Future<Directory> Function()? folder,
    DateTime Function()? now,
    bool? systemSends,
  }) : _upload = upload ?? YouTubeUploadService(),
       _silentToken = silentToken ?? YouTubeAuthService().silentAccessToken,
       _folder = folder ?? _defaultFolder,
       _now = now ?? DateTime.now,
       _systemSends = systemSends ?? Platform.isIOS;

  static final ShortsThumbnailService shared = ShortsThumbnailService();

  static const channel = MethodChannel('aveditor/later_upload');
  static const _key = 'youtube_thumbnails_pending';

  /// After the upload. Close together at first: people look at the Short on
  /// YouTube right away, so it has to arrive soon after the processing ends.
  /// Not more of them: each costs API quota (50 units), and YouTube limits
  /// how many thumbnails a channel may send.
  static const delays = [
    Duration(seconds: 30),
    Duration(minutes: 1),
    Duration(minutes: 2),
    Duration(minutes: 5),
    Duration(minutes: 15),
  ];

  /// Time for the system's own send before the app does it.
  static const _grace = Duration(seconds: 30);

  /// Later than this the user may have set another one on YouTube.
  static const _giveUp = Duration(days: 1);

  final YouTubeUploadService _upload;
  final Future<String?> Function() _silentToken;
  final Future<Directory> Function() _folder;
  final DateTime Function() _now;
  final bool _systemSends;
  AppLifecycleListener? _lifecycle;
  Timer? _timer;
  Future<void> _work = Future<void>.value();

  static Future<Directory> _defaultFolder() async {
    final support = await getApplicationSupportDirectory();
    return Directory('${support.path}/youtube_thumbnails');
  }

  /// Sends what earlier uploads still wait for, now and whenever the app is
  /// opened again.
  void start() {
    // iOS tells what it sent only a moment after the app is back.
    void soon() =>
        Timer(const Duration(seconds: 3), () => unawaited(sendDue()));
    _lifecycle ??= AppLifecycleListener(onShow: soon);
    soon();
  }

  /// Sends the thumbnail again after [delays]. [accessToken] is the one the
  /// video was just uploaded with.
  Future<void> schedule({
    required String videoId,
    required String imagePath,
    required String accessToken,
  }) => _inOrder(() async {
    final folder = await _folder();
    await folder.create(recursive: true);
    final extension = imagePath.toLowerCase().endsWith('.png') ? 'png' : 'jpg';
    final fileName = '$videoId.$extension';
    final file = await File(imagePath).copy('${folder.path}/$fileName');
    final due = [
      for (final delay in delays) _now().add(delay).millisecondsSinceEpoch,
    ];
    await _save([
      for (final other in await _load())
        if (other.videoId != videoId) other,
      PendingThumbnail(videoId: videoId, fileName: fileName, dueMs: due),
    ]);
    if (_systemSends) {
      try {
        await channel.invokeMethod<void>('schedule', {
          'url': YouTubeUploadService.thumbnailUrl(videoId).toString(),
          'headers': YouTubeUploadService.thumbnailHeaders(
            accessToken: accessToken,
            imagePath: file.path,
          ),
          'path': file.path,
          'id': videoId,
          'due': due,
        });
      } catch (error) {
        debugPrint('[ShortsThumbnail] system did not take it: $error');
      }
    }
    _wait(due.first);
  });

  /// Sends whatever is due and not known to be sent.
  Future<void> sendDue() => _inOrder(() async {
    var pending = await _load();
    if (pending.isEmpty) return;
    pending = await _withoutSent(pending);
    final now = _now().millisecondsSinceEpoch;
    final left = <PendingThumbnail>[];
    for (final item in pending) {
      final later = [
        for (final due in item.dueMs)
          if (due + _grace.inMilliseconds > now) due,
      ];
      final missed = later.length < item.dueMs.length;
      final tooOld = item.dueMs.every(
        (due) => due + _giveUp.inMilliseconds < now,
      );
      final keepAll = missed && !tooOld && !await _send(item);
      final next = item.withDue(keepAll ? item.dueMs : later);
      if (next.dueMs.isEmpty) {
        await _deleteFile(item);
      } else {
        left.add(next);
      }
    }
    await _save(left);
    final upcoming = [
      for (final item in left)
        for (final due in item.dueMs)
          if (due + _grace.inMilliseconds > now) due,
    ]..sort();
    if (upcoming.isNotEmpty) _wait(upcoming.first);
  });

  /// Whether it is settled: sent, or refused for good.
  Future<bool> _send(PendingThumbnail item) async {
    try {
      final token = await _silentToken();
      if (token == null) return false;
      final folder = await _folder();
      await _upload.setThumbnail(
        accessToken: token,
        videoId: item.videoId,
        imagePath: '${folder.path}/${item.fileName}',
      );
      _log(200, by: 'app');
      return true;
    } catch (error) {
      debugPrint('[ShortsThumbnail] not sent: $error');
      AnalyticsService.instance.log('youtube_thumbnail_failed', {
        'shorts': true,
        'again': true,
        'by': 'app',
        ...errorProps(error),
      });
      return switch (error) {
        YouTubeApiException(:final statusCode) =>
          statusCode < 500 && statusCode != 401 && statusCode != 429,
        FileSystemException() => true,
        _ => false,
      };
    }
  }

  /// Takes out the sends iOS did while the app was away.
  Future<List<PendingThumbnail>> _withoutSent(
    List<PendingThumbnail> pending,
  ) async {
    if (!_systemSends) return pending;
    final List<Object?> results;
    try {
      results = await channel.invokeListMethod<Object?>('results') ?? const [];
    } catch (error) {
      debugPrint('[ShortsThumbnail] no results: $error');
      return pending;
    }
    var left = pending;
    for (final result in results) {
      if (result case {
        'id': final String id,
        'due': final int due,
        'status': final int status,
      }) {
        _log(status, by: 'system');
        if (status != 200) continue;
        left = [
          for (final item in left)
            item.videoId == id
                ? item.withDue([
                    for (final time in item.dueMs)
                      if (time > due) time,
                  ])
                : item,
        ];
      }
    }
    return left;
  }

  void _log(int status, {required String by}) {
    AnalyticsService.instance.log(
      status == 200 ? 'youtube_thumbnail_set' : 'youtube_thumbnail_failed',
      {
        'shorts': true,
        'again': true,
        'by': by,
        if (status != 200) 'status': status,
      },
    );
  }

  void _wait(int dueMs) {
    _timer?.cancel();
    final wait =
        Duration(milliseconds: dueMs - _now().millisecondsSinceEpoch) +
        _grace +
        const Duration(seconds: 1);
    _timer = Timer(wait, () => unawaited(sendDue()));
  }

  Future<void> _deleteFile(PendingThumbnail item) async {
    try {
      await File('${(await _folder()).path}/${item.fileName}').delete();
    } on FileSystemException {
      // Gone already.
    }
  }

  Future<List<PendingThumbnail>> _load() async {
    final raw = (await SharedPreferences.getInstance()).getString(_key);
    if (raw == null) return const [];
    final json = jsonDecode(raw);
    if (json is! List) return const [];
    return [for (final item in json) ?PendingThumbnail.tryParse(item)];
  }

  Future<void> _save(List<PendingThumbnail> items) async {
    final prefs = await SharedPreferences.getInstance();
    if (items.isEmpty) {
      await prefs.remove(_key);
      return;
    }
    await prefs.setString(
      _key,
      jsonEncode([for (final i in items) i.toJson()]),
    );
  }

  Future<void> _inOrder(Future<void> Function() work) =>
      _work = _work.then((_) => work()).catchError((Object error) {
        debugPrint('[ShortsThumbnail] failed: $error');
      });
}

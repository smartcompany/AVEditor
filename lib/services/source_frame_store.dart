import 'dart:io';
import 'dart:math' as math;
import 'dart:typed_data';

import 'package:aveditor/services/video_frame_grab.dart';
import 'package:aveditor/utils/av_editor_log.dart';
import 'package:path/path.dart' as p;
import 'package:path_provider/path_provider.dart';

/// Pictures of source videos kept on disk, one per source second, shared by
/// the timeline filmstrip and AI scene captions so a frame is decoded once.
///
/// Everything lives in the temporary folder and can be made again.
class SourceFrameStore {
  SourceFrameStore._();

  static final instance = SourceFrameStore._();

  /// Longest side of a picture: what the AI needs. The timeline decodes them
  /// smaller.
  static const longSide = 512;

  static const _quality = 75;
  static const _folder = 'aveditor_source_frames';

  /// Where the 96 px timeline tiles were kept before this store.
  static const _oldFolder = 'aveditor_timeline_thumbs';

  /// Frames read per decoder session. Small, so cancelling, pausing and other
  /// readers never wait long.
  static const _chunk = 8;

  /// Up to this length every second gets a picture; longer ranges are spaced
  /// out to keep the same count.
  static const _everySecondUpTo = Duration(minutes: 10);

  /// Disk use above which the videos not opened for longest are dropped.
  static const _maxBytes = 300 * 1024 * 1024;

  static const _usedMarker = '.used';

  Future<void>? _tidied;
  var _tempId = 0;

  /// The picture time that stands for the source second holding [ms].
  static int slotOf(int ms) => ms ~/ 1000 * 1000 + 500;

  /// Picture times inside [fromMs]..[toMs], in order.
  static List<int> slots(int fromMs, int toMs) {
    if (toMs <= fromMs) return const [];
    final every = math.max(
      1,
      ((toMs - fromMs) / _everySecondUpTo.inMilliseconds).ceil(),
    );
    return [
      for (
        var second = (fromMs ~/ 1000 / every).ceil() * every;
        second * 1000 + 500 <= toMs;
        second += every
      )
        if (second * 1000 + 500 >= fromMs) second * 1000 + 500,
    ];
  }

  /// Hands every picture of [video] at [timesMs] to [onFrame], reading the
  /// ones that aren't stored yet. The file is null when a picture can't be
  /// read.
  ///
  /// [oneByOne] false skips what the fast reader can't give instead of
  /// spending seconds per frame. [beforeChunk] is awaited before each decoder
  /// session. Returns false when [cancelled].
  Future<bool> load({
    required String video,
    required Iterable<int> timesMs,
    required Future<void> Function(int timeMs, File? file) onFrame,
    bool Function()? cancelled,
    Future<void> Function()? beforeChunk,
    bool oneByOne = true,
  }) async {
    bool stop() => cancelled?.call() ?? false;
    if (stop()) return false;
    await (_tidied ??= _tidy());
    final dir = await _directory(video);
    // A decoder session only moves forward.
    final times = timesMs.toSet().toList()..sort();
    const grab = VideoFrameGrab();

    for (var i = 0; i < times.length; i += _chunk) {
      await beforeChunk?.call();
      if (stop()) return false;
      final chunk = times.sublist(i, math.min(i + _chunk, times.length));
      final files = {
        for (final t in chunk) t: File(p.join(dir.path, '$t.jpg')),
      };
      final missing = [
        for (final t in chunk)
          if (!await files[t]!.exists()) t,
      ];
      final batch = missing.isEmpty
          ? null
          : await grab.nativeBatch(
              video: video,
              timesMs: missing,
              maxWidth: longSide,
              maxHeight: longSide,
              quality: _quality,
              exact: true,
            );
      for (final t in chunk) {
        if (stop()) return false;
        final file = files[t]!;
        final at = missing.indexOf(t);
        if (at < 0) {
          await onFrame(t, file);
          continue;
        }
        var bytes = batch?[at];
        if (bytes == null && oneByOne) {
          bytes = await grab.jpegBytes(
            video: video,
            timeMs: t,
            maxWidth: longSide,
            maxHeight: longSide,
            quality: _quality,
            fastSeek: true,
          );
        }
        final saved = bytes != null && await _save(file, bytes);
        await onFrame(t, saved ? file : null);
      }
    }
    return !stop();
  }

  /// Written aside and renamed, so a half written picture is never read.
  Future<bool> _save(File file, Uint8List bytes) async {
    final part = File('${file.path}.${_tempId++}.part');
    try {
      await part.writeAsBytes(bytes);
      await part.rename(file.path);
      return true;
    } catch (error) {
      avEditorLog('source frame write failed: $error');
      return false;
    }
  }

  Future<Directory> _root() async =>
      Directory(p.join((await getTemporaryDirectory()).path, _folder));

  Future<Directory> _directory(String video) async {
    final stat = await File(video).stat();
    // Name, time and size: a replaced source.mp4 must not reuse old pictures,
    // and the app folder's path changes with every iOS update.
    final key =
        '${p.basename(video)}_${stat.modified.millisecondsSinceEpoch}'
        '_${stat.size}';
    final dir = Directory(p.join((await _root()).path, key));
    await dir.create(recursive: true);
    await File(p.join(dir.path, _usedMarker)).writeAsString('', flush: true);
    return dir;
  }

  /// Once per launch: keeps the folder under [_maxBytes].
  Future<void> _tidy() async {
    try {
      final root = await _root();
      final old = Directory(p.join(root.parent.path, _oldFolder));
      if (await old.exists()) await old.delete(recursive: true);
      if (!await root.exists()) return;

      final videos = <({Directory dir, DateTime used, int bytes})>[];
      var total = 0;
      await for (final dir in root.list()) {
        if (dir is! Directory) continue;
        var bytes = 0;
        await for (final file in dir.list()) {
          bytes += (await file.stat()).size;
        }
        final marker = await File(p.join(dir.path, _usedMarker)).stat();
        videos.add((dir: dir, used: marker.modified, bytes: bytes));
        total += bytes;
      }
      videos.sort((a, b) => a.used.compareTo(b.used));
      for (final video in videos) {
        if (total <= _maxBytes) break;
        await video.dir.delete(recursive: true);
        total -= video.bytes;
      }
    } catch (error) {
      avEditorLog('source frame tidy failed: $error');
    }
  }
}

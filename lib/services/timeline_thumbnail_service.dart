import 'dart:async';
import 'dart:io';
import 'dart:math' as math;
import 'dart:ui' as ui;

import 'package:aveditor/models/clip_segment.dart';
import 'package:aveditor/models/timeline_filmstrip_frame.dart';
import 'package:aveditor/models/video_project.dart';
import 'package:aveditor/services/media_concat_service.dart';
import 'package:aveditor/services/source_frame_store.dart';
import 'package:aveditor/utils/av_editor_log.dart';
import 'package:ffmpeg_kit_flutter_new_min_gpl/ffmpeg_kit.dart';
import 'package:ffmpeg_kit_flutter_new_min_gpl/return_code.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/painting.dart';
import 'package:path/path.dart' as p;
import 'package:path_provider/path_provider.dart';

/// Source times (ms) of one video's filmstrip frames, each in time order.
typedef FilmstripTimes = ({List<int> first, List<int> rest});

typedef _VideoPart = ({String path, String? mediaId, FilmstripTimes times});

/// Reads the filmstrip of the timeline clip track: an even spread of each
/// video first, then the rest of its seconds in the background.
class TimelineThumbnailService {
  const TimelineThumbnailService();

  /// Frames per video shown before the rest is filled in.
  static const _maxFirstFrames = 36;
  static const _minFrames = 8;
  static const _thumbHeight = 96;

  /// How often a paused fill looks whether it may go on.
  static const _busyPoll = Duration(milliseconds: 300);

  static const _showEvery = Duration(seconds: 1);

  /// Reads frames for every media asset the timeline uses.
  ///
  /// The first [onFrames] call has the whole sparse strip (maybe empty), or
  /// with [asTheyCome] only its beginning: a slow phone reads a long video for
  /// half a minute. Later calls add to it. The receiver owns the images.
  /// Filling waits while [busy] and everything stops once [cancelled].
  Future<void> loadProjectFilmstrip(
    VideoProject project, {
    required void Function(List<TimelineFilmstripFrame> frames) onFrames,
    required bool asTheyCome,
    required bool Function() cancelled,
    required bool Function() busy,
  }) async {
    final stills = <TimelineFilmstripFrame>[];
    final videos = <_VideoPart>[];
    await _collect(project, stills, videos);

    var added = stills;
    final sinceShown = Stopwatch()..start();
    void show() {
      onFrames(added);
      added = [];
      sinceShown.reset();
    }

    // Every hand-over rebuilds the timeline.
    void showNowAndThen() {
      if (sinceShown.elapsed >= _showEvery) show();
    }

    for (final video in videos) {
      await _read(
        video,
        video.times.first,
        onFrame: (frame) {
          added.add(frame);
          if (asTheyCome) showNowAndThen();
        },
        cancelled: cancelled,
      );
    }
    // Always handed over, also when cancelled: the images need an owner.
    show();

    Future<void> whileBusy() async {
      while (busy() && !cancelled()) {
        await Future<void>.delayed(_busyPoll);
      }
    }

    for (final video in videos) {
      if (cancelled()) return;
      if (video.times.rest.isEmpty) continue;
      await _read(
        video,
        video.times.rest,
        onFrame: (frame) {
          added.add(frame);
          showNowAndThen();
        },
        cancelled: cancelled,
        beforeChunk: whileBusy,
        // Files only ffmpeg can read keep the sparse strip.
        oneByOne: false,
      );
      if (added.isNotEmpty) show();
    }
  }

  Future<void> _collect(
    VideoProject project,
    List<TimelineFilmstripFrame> stills,
    List<_VideoPart> videos,
  ) async {
    final segs = project.segments;
    if (segs.isEmpty) return;

    if (project.mediaAssets.isEmpty) {
      // project.duration is packed timeline length — never use it as the
      // source-file sample window. Cover every segment's local in/out.
      final (minStart, maxEnd) = _windowOf(segs);
      if (!await File(project.sourcePath).exists()) return;
      videos.add((
        path: project.sourcePath,
        mediaId: segs.map((s) => s.mediaId).nonNulls.firstOrNull,
        times: filmstripTimes(
          start: minStart,
          end: maxEnd > minStart
              ? maxEnd
              : minStart + const Duration(seconds: 1),
          segments: segs,
        ),
      ));
      return;
    }

    final byMedia = <String, List<ClipSegment>>{};
    final fallbackId = project.mediaAssets.first.id;
    for (final segment in segs) {
      (byMedia[segment.mediaId ?? fallbackId] ??= []).add(segment);
    }

    for (final MapEntry(key: id, value: mediaSegs) in byMedia.entries) {
      final asset = project.assetById(id);
      if (asset == null) {
        avEditorLog('filmstrip missing asset id=$id');
        continue;
      }
      final path = project.absoluteMediaPath(asset);
      if (!await File(path).exists()) {
        avEditorLog('filmstrip missing media $path');
        continue;
      }
      if (asset.isImage || MediaConcatService.isImagePath(path)) {
        stills.addAll(await _loadImageStill(path, mediaId: id));
        continue;
      }

      // The union of kept windows (+ small pad), not the whole file.
      final (minStart, maxEnd) = _windowOf(mediaSegs);
      const pad = Duration(milliseconds: 400);
      final base = minStart > pad ? minStart - pad : Duration.zero;
      var end = maxEnd + pad;
      if (asset.duration > Duration.zero && end > asset.duration) {
        end = asset.duration;
      }
      videos.add((
        path: path,
        mediaId: id,
        times: filmstripTimes(
          start: base,
          end: end > base ? end : base + const Duration(milliseconds: 1),
          segments: mediaSegs,
        ),
      ));
    }
  }

  static (Duration, Duration) _windowOf(List<ClipSegment> segments) {
    var start = segments.first.start;
    var end = segments.first.end;
    for (final segment in segments) {
      if (segment.start < start) start = segment.start;
      if (segment.end > end) end = segment.end;
    }
    return (start, end);
  }

  /// Source times (ms) to read from one video: `first` is shown as soon as it
  /// is there, `rest` completes one picture per second.
  @visibleForTesting
  static FilmstripTimes filmstripTimes({
    required Duration start,
    required Duration end,
    required List<ClipSegment> segments,
  }) {
    final lo = start.inMilliseconds;
    final length = end.inMilliseconds - lo;
    // Stay off the last millisecond — short/probe-rounded clips often have no
    // frame there.
    final hi =
        lo +
        (length <= 1
            ? 0
            : length > 500
            ? length - 250
            : length ~/ 2);
    final slots = SourceFrameStore.slots(lo, hi);
    final first = <int>{lo, hi};
    if (slots.length <= _maxFirstFrames) {
      first.addAll(slots);
    } else {
      for (var i = 0; i < _maxFirstFrames; i++) {
        first.add(slots[i * slots.length ~/ _maxFirstFrames]);
      }
    }
    if (slots.length < _minFrames) {
      for (var i = 0; i < _minFrames; i++) {
        first.add((lo + length * i ~/ _minFrames).clamp(lo, hi));
      }
    }
    // Cuts show their own first frame; one too short to hold a picture also
    // gets its middle.
    for (final segment in segments) {
      if (segment.duration <= Duration.zero) continue;
      final from = segment.start.inMilliseconds;
      final ms = segment.sourceDuration.inMilliseconds;
      first.add(from.clamp(lo, hi));
      final slot = SourceFrameStore.slotOf(from);
      final nextSlot = slot >= from ? slot : slot + 1000;
      if (ms >= 500 && nextSlot >= from + ms) {
        first.add((from + ms ~/ 2).clamp(lo, hi));
      }
    }
    return (
      first: first.toList()..sort(),
      rest: [
        for (final slot in slots)
          if (!first.contains(slot)) slot,
      ],
    );
  }

  Future<void> _read(
    _VideoPart video,
    List<int> timesMs, {
    required void Function(TimelineFilmstripFrame frame) onFrame,
    required bool Function() cancelled,
    Future<void> Function()? beforeChunk,
    bool oneByOne = true,
  }) async {
    try {
      await SourceFrameStore.instance.load(
        video: video.path,
        timesMs: timesMs,
        cancelled: cancelled,
        beforeChunk: beforeChunk,
        oneByOne: oneByOne,
        onFrame: (timeMs, file) async {
          final image = file == null ? null : await _decodeSmall(file);
          if (image == null) return;
          onFrame(
            TimelineFilmstripFrame(
              sourceTime: Duration(milliseconds: timeMs),
              image: image,
              mediaId: video.mediaId,
            ),
          );
        },
      );
    } catch (error) {
      // One bad video must not take the whole strip down.
      avEditorLog('filmstrip read failed: $error');
    }
  }

  /// Decoded at track height, so hundreds of frames stay light in memory.
  static Future<ui.Image?> _decodeSmall(File file) async {
    try {
      final buffer = await ui.ImmutableBuffer.fromFilePath(file.path);
      final codec = await ui.instantiateImageCodecWithSize(
        buffer,
        getTargetSize: (width, height) =>
            ui.TargetImageSize(height: math.min(height, _thumbHeight)),
      );
      final frame = await codec.getNextFrame();
      codec.dispose();
      return frame.image;
    } catch (error) {
      avEditorLog('filmstrip frame decode failed: $error');
      return null;
    }
  }

  Future<List<TimelineFilmstripFrame>> _loadImageStill(
    String imagePath, {
    required String mediaId,
  }) async {
    if (!await File(imagePath).exists()) return const [];

    // 1) Platform image pipeline (FileImage) — required for iPhone HEIC/HEIF.
    //    Raw instantiateImageCodec / min-gpl ffmpeg often cannot decode those.
    final platformImage = await _decodeStillViaFileImage(imagePath);
    if (platformImage != null) {
      avEditorLog('filmstrip image via FileImage $imagePath');
      return [
        TimelineFilmstripFrame(
          sourceTime: Duration.zero,
          image: platformImage,
          mediaId: mediaId,
        ),
      ];
    }

    // 2) JPEG/PNG/WebP bytes via dart:ui codec.
    try {
      final bytes = await File(imagePath).readAsBytes();
      if (bytes.isNotEmpty) {
        final codec = await ui.instantiateImageCodec(
          bytes,
          targetHeight: _thumbHeight,
        );
        final frame = await codec.getNextFrame();
        avEditorLog('filmstrip image via codec $imagePath');
        return [
          TimelineFilmstripFrame(
            sourceTime: Duration.zero,
            image: frame.image,
            mediaId: mediaId,
          ),
        ];
      }
    } catch (error) {
      avEditorLog('filmstrip image codec failed: $error');
    }

    // 3) ffmpeg → JPEG cache, then codec.
    final cacheDir = await _cacheDirectory(imagePath);
    final cacheFile = File(p.join(cacheDir.path, 'still.jpg'));
    if (await cacheFile.exists() && await cacheFile.length() == 0) {
      await cacheFile.delete();
    }
    if (!await cacheFile.exists()) {
      final ready = await _ffmpegImageJpeg(imagePath, cacheFile.path);
      if (!ready) {
        avEditorLog('filmstrip image all decoders failed $imagePath');
        return const [];
      }
    }
    try {
      final bytes = await cacheFile.readAsBytes();
      if (bytes.isEmpty) return const [];
      final codec = await ui.instantiateImageCodec(
        bytes,
        targetHeight: _thumbHeight,
      );
      final frame = await codec.getNextFrame();
      return [
        TimelineFilmstripFrame(
          sourceTime: Duration.zero,
          image: frame.image,
          mediaId: mediaId,
        ),
      ];
    } catch (error) {
      avEditorLog('filmstrip image jpeg-cache decode failed: $error');
      return const [];
    }
  }

  /// Uses the same OS decoder as [Image.file] (HEIC on iOS, etc.).
  Future<ui.Image?> _decodeStillViaFileImage(String imagePath) async {
    final completer = Completer<ui.Image?>();
    final provider = ResizeImage(
      FileImage(File(imagePath)),
      height: _thumbHeight,
      allowUpscaling: false,
    );
    late final ImageStreamListener listener;
    final stream = provider.resolve(ImageConfiguration.empty);
    listener = ImageStreamListener(
      (info, _) {
        if (!completer.isCompleted) {
          completer.complete(info.image.clone());
        }
        stream.removeListener(listener);
      },
      onError: (error, stack) {
        avEditorLog('filmstrip FileImage failed: $error');
        if (!completer.isCompleted) completer.complete(null);
        stream.removeListener(listener);
      },
    );
    stream.addListener(listener);
    return completer.future.timeout(
      const Duration(seconds: 8),
      onTimeout: () {
        stream.removeListener(listener);
        avEditorLog('filmstrip FileImage timeout $imagePath');
        return null;
      },
    );
  }

  Future<bool> _ffmpegImageJpeg(String imagePath, String output) async {
    try {
      final session = await FFmpegKit.executeWithArguments([
        '-y',
        '-i',
        imagePath,
        '-frames:v',
        '1',
        '-update',
        '1',
        '-vf',
        'scale=-2:$_thumbHeight',
        '-q:v',
        '4',
        output,
      ]);
      final code = await session.getReturnCode();
      final file = File(output);
      return ReturnCode.isSuccess(code) &&
          await file.exists() &&
          await file.length() > 0;
    } catch (error) {
      avEditorLog('filmstrip image ffmpeg failed: $error');
      return false;
    }
  }

  Future<Directory> _cacheDirectory(String videoPath) async {
    final root = await getTemporaryDirectory();
    final stat = await File(videoPath).stat();
    // Include size so a replaced source.mp4 with the same mtime resolution
    // cannot reuse stale wrong JPEGs.
    final key =
        '${videoPath.hashCode}_${stat.modified.millisecondsSinceEpoch}_${stat.size}';
    final dir = Directory(p.join(root.path, 'aveditor_timeline_stills', key));
    if (!await dir.exists()) {
      await dir.create(recursive: true);
    }
    return dir;
  }
}

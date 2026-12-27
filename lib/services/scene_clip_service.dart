import 'dart:io';
import 'dart:math' as math;
import 'dart:ui' as ui;

import 'package:aveditor/models/video_project.dart';
import 'package:aveditor/services/media_concat_service.dart';
import 'package:aveditor/services/source_frame_store.dart';
import 'package:aveditor/utils/caption_range.dart';
import 'package:ffmpeg_kit_flutter_new_min_gpl/ffmpeg_kit.dart';
import 'package:ffmpeg_kit_flutter_new_min_gpl/return_code.dart';
import 'package:flutter/foundation.dart';
import 'package:path/path.dart' as p;
import 'package:path_provider/path_provider.dart';

/// One picture to show the AI: [path] at [sourceTime], standing for one
/// second of the timeline.
typedef SceneSample = ({String path, bool isImage, Duration sourceTime});

/// The small silent video sent for scene captions.
class SceneClip {
  const SceneClip({required this.bytes, required this.duration});

  final Uint8List bytes;

  /// Timeline time it covers.
  final Duration duration;
}

/// Shrinks the edited timeline to a tiny silent mp4 (1 frame every
/// [frameSpacing], ≤ [_longSide] px, at most [maxDuration] of it) for AI scene captions. Frames are
/// redrawn, so no location or other metadata leaves the device. The clips'
/// sound is added only on the server's say (see [withSound]).
class SceneClipService {
  SceneClipService._();

  static final instance = SceneClipService._();

  /// Longest part of the timeline scene captions cover. The server has the
  /// same limit.
  static const maxDuration = Duration(minutes: 3);

  /// Time between the pictures the AI sees. Captions stay 2 to 4 s on screen,
  /// so this still gives each one a picture of its own.
  static const frameSpacing = Duration(seconds: 2);

  static const _longSide = SourceFrameStore.longSide;

  /// Last clip built, reused when the same timeline is captioned again.
  (String, SceneClip)? _last;

  /// Timeline length the AI would see: the bundled ending doesn't count.
  static Duration contentDuration(VideoProject project) {
    var total = Duration.zero;
    for (final seg in project.segments) {
      if (project.assetById(seg.mediaId)?.isEnding ?? false) break;
      total += seg.duration;
    }
    return total;
  }

  /// The part of [range] (all when null) the AI gets to see.
  static CaptionRange coveredRange(
    VideoProject project, [
    CaptionRange? range,
  ]) {
    final total = contentDuration(project);
    final start = range?.start ?? Duration.zero;
    var end = range?.end ?? total;
    if (end > total) end = total;
    if (end - start > maxDuration) end = start + maxDuration;
    return CaptionRange(start, end < start ? start : end);
  }

  /// The middle of every [frameSpacing] of [range], in order. Videos use
  /// the stored picture of that source second (see [SourceFrameStore]), at
  /// most half a second off, unless it was cut away.
  @visibleForTesting
  static List<SceneSample> samples(
    VideoProject project, [
    CaptionRange? range,
  ]) {
    final part = coveredRange(project, range);
    final covered = part.length;
    final out = <SceneSample>[];
    var offset = Duration.zero;
    final spacing = frameSpacing.inMilliseconds;
    var step = 0;
    for (final seg in project.segments) {
      if (offset >= part.end) break;
      final end = offset + seg.duration;
      final path = project.pathForSegment(seg);
      while (step * spacing < covered.inMilliseconds) {
        // A last partial step is sampled in its own middle.
        final from = Duration(milliseconds: step * spacing);
        final length = covered - from;
        final at =
            part.start +
            from +
            (length < frameSpacing ? length : frameSpacing) ~/ 2;
        if (at >= end) break;
        step++;
        if (path == null) continue;
        final isImage =
            (project.assetById(seg.mediaId)?.isImage ?? false) ||
            MediaConcatService.isImagePath(path);
        var time = seg.sourceAt(at - offset);
        if (!isImage) {
          final stored = Duration(
            milliseconds: SourceFrameStore.slotOf(time.inMilliseconds),
          );
          final before = out.lastOrNull;
          final repeats = before?.path == path && before?.sourceTime == stored;
          if (stored >= seg.start && stored < seg.end && !repeats) {
            time = stored;
          }
        }
        out.add((path: path, isImage: isImage, sourceTime: time));
      }
      offset = end;
    }
    return out;
  }

  /// Largest upload the server takes for scene captions.
  static const _maxBytes = 4 * 1024 * 1024;

  /// [clip] with [pcm] (s16le mono at [sampleRate], as long as the clip) as
  /// its sound; null when that fails or gets too big to upload.
  Future<SceneClip?> withSound(
    SceneClip clip,
    Uint8List pcm, {
    required int sampleRate,
  }) async {
    final tmp = await getTemporaryDirectory();
    final silent = File(p.join(tmp.path, 'scene_silent.mp4'));
    final raw = File(p.join(tmp.path, 'scene_sound.pcm'));
    final mp4 = File(p.join(tmp.path, 'scene_with_sound.mp4'));
    try {
      await silent.writeAsBytes(clip.bytes, flush: true);
      await raw.writeAsBytes(pcm, flush: true);
      final session = await FFmpegKit.executeWithArguments([
        '-y',
        '-i',
        silent.path,
        '-f',
        's16le',
        '-ar',
        '$sampleRate',
        '-ac',
        '1',
        '-i',
        raw.path,
        '-map',
        '0:v',
        '-map',
        '1:a',
        '-c:v',
        'copy',
        '-c:a',
        'aac',
        '-b:a',
        '32k',
        '-movflags',
        '+faststart',
        mp4.path,
      ]);
      if (!ReturnCode.isSuccess(await session.getReturnCode())) {
        debugPrint('[SceneClip] sound failed: ${await session.getOutput()}');
        return null;
      }
      final bytes = await mp4.readAsBytes();
      debugPrint('[SceneClip] with sound ${bytes.length}B');
      if (bytes.length > _maxBytes) return null;
      return SceneClip(bytes: bytes, duration: clip.duration);
    } finally {
      for (final f in [silent, raw, mp4]) {
        if (await f.exists()) await f.delete();
      }
    }
  }

  /// Null when no picture could be read or encoded.
  Future<SceneClip?> build(
    VideoProject project, {
    CaptionRange? range,
    void Function(double progress)? onProgress,
    bool Function()? cancelled,
  }) async {
    final plan = samples(project, range);
    final covered = coveredRange(project, range).length;
    if (plan.isEmpty) return null;
    final key = [
      covered.inMilliseconds,
      for (final s in plan) '${s.path}@${s.sourceTime.inMilliseconds}',
    ].join('|');
    final last = _last;
    if (last != null && last.$1 == key) return last.$2;

    final tmp = await getTemporaryDirectory();
    final raw = File(p.join(tmp.path, 'scene_frames.rgba'));
    final mp4 = File(p.join(tmp.path, 'scene_clip.mp4'));
    final sink = raw.openWrite();
    ({int width, int height})? canvas;
    Uint8List? previous;
    var leadingMissing = 0;
    var done = 0;
    try {
      for (var i = 0; i < plan.length;) {
        // Frames of one file in a row come from a single decoder pass.
        var j = i + 1;
        while (j < plan.length && plan[j].path == plan[i].path) {
          j++;
        }
        final run = plan.sublist(i, j);
        i = j;
        // Reading the pictures is the slow part, so it moves the progress;
        // drawing them takes a moment.
        final pictures = await _pictures(
          run,
          onRead: () => onProgress?.call(++done / plan.length),
          cancelled: cancelled,
        );
        if (pictures == null) return null;
        for (final bytes in pictures) {
          if (cancelled?.call() ?? false) return null;
          final frame = bytes == null ? null : await _decode(bytes);
          if (frame != null) {
            canvas ??= _canvasFor(frame);
            previous = await _draw(frame, canvas);
            frame.dispose();
          }
          // A frame that can't be read repeats the one before it, so later
          // ones keep their second.
          final pixels = previous;
          if (pixels == null) {
            leadingMissing++;
          } else {
            for (; leadingMissing > 0; leadingMissing--) {
              sink.add(pixels);
            }
            sink.add(pixels);
            await sink.flush();
          }
        }
      }
      await sink.close();
      final size = canvas;
      if (size == null) return null;
      final session = await FFmpegKit.executeWithArguments([
        '-y',
        '-f',
        'rawvideo',
        '-pix_fmt',
        'rgba',
        '-s',
        '${size.width}x${size.height}',
        '-r',
        '${1000 / frameSpacing.inMilliseconds}',
        '-i',
        raw.path,
        '-an',
        '-c:v',
        'libx264',
        '-preset',
        'veryfast',
        '-crf',
        '30',
        '-pix_fmt',
        'yuv420p',
        '-movflags',
        '+faststart',
        mp4.path,
      ]);
      if (!ReturnCode.isSuccess(await session.getReturnCode())) {
        debugPrint('[SceneClip] encode failed: ${await session.getOutput()}');
        return null;
      }
      final clip = SceneClip(bytes: await mp4.readAsBytes(), duration: covered);
      debugPrint(
        '[SceneClip] ${plan.length} frames ${size.width}x${size.height} '
        '${clip.bytes.length}B',
      );
      _last = (key, clip);
      return clip;
    } finally {
      await sink.close();
      for (final f in [raw, mp4]) {
        if (await f.exists()) await f.delete();
      }
    }
  }

  /// Encoded pictures for [run], all from the same file. [onRead] is called
  /// once for each; null when [cancelled].
  Future<List<Uint8List?>?> _pictures(
    List<SceneSample> run, {
    required void Function() onRead,
    bool Function()? cancelled,
  }) async {
    final path = run.first.path;
    if (run.first.isImage) {
      final file = File(path);
      final bytes = await file.exists() ? await file.readAsBytes() : null;
      for (var i = 0; i < run.length; i++) {
        onRead();
      }
      return List.filled(run.length, bytes);
    }
    // A second used twice is read once.
    final uses = <int, List<int>>{};
    for (var i = 0; i < run.length; i++) {
      (uses[run[i].sourceTime.inMilliseconds] ??= []).add(i);
    }
    final out = List<Uint8List?>.filled(run.length, null);
    final finished = await SourceFrameStore.instance.load(
      video: path,
      timesMs: uses.keys,
      cancelled: cancelled,
      onFrame: (timeMs, file) async {
        final bytes = await file?.readAsBytes();
        for (final i in uses[timeMs]!) {
          out[i] = bytes;
          onRead();
        }
      },
    );
    return finished ? out : null;
  }

  static Future<ui.Image?> _decode(Uint8List bytes) async {
    try {
      final buffer = await ui.ImmutableBuffer.fromUint8List(bytes);
      final codec = await ui.instantiateImageCodecWithSize(
        buffer,
        getTargetSize: (w, h) {
          final scale = math.min(1.0, _longSide / math.max(w, h));
          return ui.TargetImageSize(
            width: math.max(1, (w * scale).round()),
            height: math.max(1, (h * scale).round()),
          );
        },
      );
      final frame = await codec.getNextFrame();
      codec.dispose();
      return frame.image;
    } catch (e) {
      debugPrint('[SceneClip] picture decode failed: $e');
      return null;
    }
  }

  /// The first picture's shape, with even sides for the encoder.
  static ({int width, int height}) _canvasFor(ui.Image image) => (
    width: math.max(2, image.width & ~1),
    height: math.max(2, image.height & ~1),
  );

  /// [image] fitted inside [canvas] on black, as RGBA.
  static Future<Uint8List> _draw(
    ui.Image image,
    ({int width, int height}) canvas,
  ) async {
    final recorder = ui.PictureRecorder();
    final area = ui.Rect.fromLTWH(
      0,
      0,
      canvas.width.toDouble(),
      canvas.height.toDouble(),
    );
    final scale = math.min(
      area.width / image.width,
      area.height / image.height,
    );
    ui.Canvas(recorder)
      ..drawRect(area, ui.Paint()..color = const ui.Color(0xFF000000))
      ..drawImageRect(
        image,
        ui.Rect.fromLTWH(0, 0, image.width.toDouble(), image.height.toDouble()),
        ui.Rect.fromCenter(
          center: area.center,
          width: image.width * scale,
          height: image.height * scale,
        ),
        ui.Paint()..filterQuality = ui.FilterQuality.medium,
      );
    final picture = recorder.endRecording();
    final drawn = await picture.toImage(canvas.width, canvas.height);
    picture.dispose();
    final data = await drawn.toByteData();
    drawn.dispose();
    if (data == null) throw StateError('scene frame has no pixels');
    return data.buffer.asUint8List();
  }
}

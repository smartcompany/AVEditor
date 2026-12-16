import 'dart:io';
import 'dart:math' as math;
import 'dart:ui' as ui;

import 'package:aveditor/models/video_project.dart';
import 'package:aveditor/services/media_concat_service.dart';
import 'package:aveditor/services/video_frame_grab.dart';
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

  /// Timeline time it covers, from the start.
  final Duration duration;
}

/// Shrinks the edited timeline to a tiny silent mp4 (1 frame per second,
/// ≤ [_longSide] px, first [maxDuration]) for AI scene captions. Frames are
/// redrawn, so no sound, location or other metadata leaves the device.
class SceneClipService {
  SceneClipService._();

  static final instance = SceneClipService._();

  /// Longest part of the timeline scene captions cover. The server has the
  /// same limit.
  static const maxDuration = Duration(seconds: 60);

  static const _longSide = 512;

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

  static Duration coveredDuration(VideoProject project) {
    final total = contentDuration(project);
    return total > maxDuration ? maxDuration : total;
  }

  /// The middle of every timeline second, in order.
  @visibleForTesting
  static List<SceneSample> samples(VideoProject project) {
    final covered = coveredDuration(project);
    final out = <SceneSample>[];
    var offset = Duration.zero;
    var second = 0;
    for (final seg in project.segments) {
      if (offset >= covered) break;
      final end = offset + seg.duration;
      final path = project.pathForSegment(seg);
      while (second * 1000 < covered.inMilliseconds) {
        // A last partial second is sampled in its own middle.
        final from = Duration(seconds: second);
        final length = covered - from;
        final at =
            from +
            (length < const Duration(seconds: 1)
                ? length ~/ 2
                : const Duration(milliseconds: 500));
        if (at >= end) break;
        second++;
        if (path == null) continue;
        out.add((
          path: path,
          isImage:
              (project.assetById(seg.mediaId)?.isImage ?? false) ||
              MediaConcatService.isImagePath(path),
          sourceTime: seg.start + (at - offset),
        ));
      }
      offset = end;
    }
    return out;
  }

  /// Null when no picture could be read or encoded.
  Future<SceneClip?> build(
    VideoProject project, {
    void Function(double progress)? onProgress,
    bool Function()? cancelled,
  }) async {
    final plan = samples(project);
    if (plan.isEmpty) return null;
    final key = plan
        .map((s) => '${s.path}@${s.sourceTime.inMilliseconds}')
        .join('|');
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
        final pictures = await _pictures(run);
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
          onProgress?.call(++done / plan.length);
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
        '1',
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
      final clip = SceneClip(
        bytes: await mp4.readAsBytes(),
        duration: coveredDuration(project),
      );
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

  /// Encoded pictures for [run], all from the same file.
  Future<List<Uint8List?>> _pictures(List<SceneSample> run) async {
    final path = run.first.path;
    if (run.first.isImage) {
      final file = File(path);
      final bytes = await file.exists() ? await file.readAsBytes() : null;
      return List.filled(run.length, bytes);
    }
    const grab = VideoFrameGrab();
    // One pass only moves forward, so a file used out of order is read in
    // time order and put back.
    final times = [for (final s in run) s.sourceTime.inMilliseconds];
    final order = [for (var i = 0; i < times.length; i++) i]
      ..sort((a, b) => times[a].compareTo(times[b]));
    final out = List<Uint8List?>.filled(run.length, null);
    final batch = await grab.nativeBatch(
      video: path,
      timesMs: [for (final i in order) times[i]],
      maxWidth: _longSide,
      maxHeight: _longSide,
      exact: true,
    );
    if (batch != null) {
      for (var k = 0; k < order.length; k++) {
        out[order[k]] = batch[k];
      }
    }
    for (var i = 0; i < out.length; i++) {
      out[i] ??= await grab.jpegBytes(
        video: path,
        timeMs: times[i],
        maxWidth: _longSide,
        maxHeight: _longSide,
      );
    }
    return out;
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

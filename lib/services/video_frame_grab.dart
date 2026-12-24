import 'dart:io';
import 'dart:typed_data';

import 'package:aveditor/services/native_video_engine.dart';
import 'package:aveditor/services/playback_fallback_transcoder.dart';
import 'package:aveditor/utils/av_editor_log.dart';
import 'package:ffmpeg_kit_flutter_new_min_gpl/ffmpeg_kit.dart';
import 'package:ffmpeg_kit_flutter_new_min_gpl/return_code.dart';
import 'package:path/path.dart' as p;
import 'package:path_provider/path_provider.dart';
import 'package:video_thumbnail/video_thumbnail.dart';

/// Still frames for the filmstrip, thumbnail editor, and export card.
///
/// Android HEVC and ProRes stay on ffmpeg. MediaMetadataRetriever returns a
/// null frame for those files and the thumbnail plugin reports that as a
/// missing method.
class VideoFrameGrab {
  const VideoFrameGrab();

  static final _ffmpegByPath = <String, bool>{};

  Future<String?> jpegFile({
    required String video,
    String? thumbnailPath,
    int maxHeight = 0,
    int maxWidth = 0,
    int timeMs = 0,
    int quality = 75,

    /// Prefer ffmpeg decode seek (accurate on concat / multi-import sources).
    bool accurate = false,
  }) async {
    if (accurate || await _usesFfmpeg(video)) {
      return _ffmpegJpeg(
        video: video,
        thumbnailPath: thumbnailPath,
        maxHeight: maxHeight,
        maxWidth: maxWidth,
        timeMs: timeMs,
        quality: quality,
        accurate: accurate,
      );
    }

    // A time just past the last frame has no picture; one a little earlier
    // costs nothing next to ffmpeg decoding the whole file.
    for (final at in [timeMs, if (timeMs > 400) timeMs - 400]) {
      try {
        final generated = await VideoThumbnail.thumbnailFile(
          video: video,
          thumbnailPath: thumbnailPath,
          imageFormat: ImageFormat.JPEG,
          maxHeight: maxHeight,
          maxWidth: maxWidth,
          timeMs: at,
          quality: quality,
        );
        if (generated != null && await File(generated).exists()) {
          return generated;
        }
      } catch (error) {
        avEditorLog('thumbnail platform failed: $error');
      }
    }

    // Only the codec decides who reads a file ([_usesFfmpeg]). One miss (e.g.
    // a tile just past the last frame) must not send every later grab of the
    // file down the much slower ffmpeg path.
    return _ffmpegJpeg(
      video: video,
      thumbnailPath: thumbnailPath,
      maxHeight: maxHeight,
      maxWidth: maxWidth,
      timeMs: timeMs,
      quality: quality,
      accurate: accurate,
    );
  }

  Future<Uint8List?> jpegBytes({
    required String video,
    int maxHeight = 0,
    int maxWidth = 0,
    int timeMs = 0,
    int quality = 75,

    /// YouTube/export scrubber: force the hardened ffmpeg seek path.
    bool accurate = false,

    /// ffmpeg jumps near [timeMs] instead of decoding from the start, so
    /// late frames of a long file don't take seconds each.
    bool fastSeek = false,
  }) async {
    // Still image on the timeline — no seek needed.
    final lower = video.toLowerCase();
    if (lower.endsWith('.jpg') ||
        lower.endsWith('.jpeg') ||
        lower.endsWith('.png') ||
        lower.endsWith('.webp') ||
        lower.endsWith('.heic') ||
        lower.endsWith('.heif') ||
        lower.endsWith('.bmp') ||
        lower.endsWith('.gif')) {
      try {
        final bytes = await File(video).readAsBytes();
        return bytes.isEmpty ? null : bytes;
      } catch (_) {
        return null;
      }
    }

    // Exact frame from the hardware decoder (AVAssetImageGenerator with zero
    // tolerance / MediaCodec): it jumps to the nearest keyframe, unlike the
    // ffmpeg path below, which decodes in software from the file start and
    // takes seconds late in a long or 4K/HEVC clip.
    if (accurate) {
      try {
        final frames = await nativeBatch(
          video: video,
          timesMs: [timeMs],
          maxHeight: maxHeight,
          maxWidth: maxWidth,
          quality: quality,
          exact: true,
        );
        final bytes = frames == null || frames.isEmpty ? null : frames.first;
        if (bytes != null && bytes.isNotEmpty) return bytes;
      } catch (error) {
        avEditorLog('thumbnail native exact failed: $error');
      }
    }

    if (!accurate && !await _usesFfmpeg(video)) {
      try {
        final bytes = await VideoThumbnail.thumbnailData(
          video: video,
          imageFormat: ImageFormat.JPEG,
          maxHeight: maxHeight,
          maxWidth: maxWidth,
          timeMs: timeMs,
          quality: quality,
        );
        if (bytes != null && bytes.isNotEmpty) return bytes;
      } catch (error) {
        avEditorLog('thumbnail platform failed: $error');
      }
      // Do not permanently pin this path to ffmpeg — a single scrubber miss
      // must not force the timeline filmstrip off the platform thumbnailer.
    }

    final path = await _ffmpegJpeg(
      video: video,
      maxHeight: maxHeight,
      maxWidth: maxWidth,
      timeMs: timeMs,
      quality: quality,
      accurate: accurate,
      fastSeek: fastSeek,
    );
    if (path == null) return null;
    final bytes = await File(path).readAsBytes();
    return bytes.isEmpty ? null : bytes;
  }

  /// Many stills from ONE native decoder session (Android MediaCodec /
  /// iOS AVAssetImageGenerator), visiting times in order and only moving
  /// forward. [exact] false snaps to keyframes — what filmstrips want.
  ///
  /// Returns null when the native path doesn't apply (stills, ffmpeg-only
  /// codecs, unsupported platform); null entries are tiles the caller should
  /// fetch one by one.
  Future<List<Uint8List?>?> nativeBatch({
    required String video,
    required List<int> timesMs,
    int maxHeight = 0,
    int maxWidth = 0,
    int quality = 75,
    bool exact = false,
  }) async {
    if (timesMs.isEmpty || _isStillPath(video)) return null;
    if (!NativeVideoEngine.instance.isPlatformSupported) return null;
    if (await _usesFfmpeg(video)) return null;
    return NativeVideoEngine.instance.grabFrames(
      video,
      timesMs,
      maxWidth: maxWidth,
      maxHeight: maxHeight,
      quality: quality,
      exact: exact,
    );
  }

  static bool _isStillPath(String video) {
    final lower = video.toLowerCase();
    return const [
      '.jpg',
      '.jpeg',
      '.png',
      '.webp',
      '.heic',
      '.heif',
      '.bmp',
      '.gif',
    ].any(lower.endsWith);
  }

  Future<bool> _usesFfmpeg(String video) async {
    final cached = _ffmpegByPath[video];
    if (cached != null) return cached;
    final codec = await const PlaybackFallbackTranscoder().videoCodec(video);
    final use = PlaybackFallbackTranscoder.needsFfmpegPlayer(codec);
    _ffmpegByPath[video] = use;
    if (use) avEditorLog('thumbnail: ffmpeg codec=$codec');
    return use;
  }

  Future<String?> _ffmpegJpeg({
    required String video,
    String? thumbnailPath,
    required int maxHeight,
    required int maxWidth,
    required int timeMs,
    required int quality,
    bool accurate = false,
    bool fastSeek = false,
  }) async {
    final output =
        thumbnailPath ??
        p.join(
          (await getTemporaryDirectory()).path,
          'aveditor_thumb_${video.hashCode}_$timeMs.jpg',
        );
    final parent = Directory(p.dirname(output));
    if (!await parent.exists()) await parent.create(recursive: true);

    final written = await _encodeJpeg(
      video: video,
      output: output,
      timeMs: timeMs,
      maxWidth: maxWidth,
      maxHeight: maxHeight,
      quality: quality,
      accurate: accurate,
      fastSeek: fastSeek,
    );
    if (written) return output;
    // A seek on the last millisecond lands past the final frame and ffmpeg
    // still exits 0 with no image. Pull back / try mid / try start.
    final fallbacks = <int>[
      if (timeMs > 400) timeMs - 400,
      if (timeMs > 0) timeMs ~/ 2,
      0,
    ];
    for (final pulled in fallbacks) {
      if (pulled == timeMs) continue;
      final retry = await _encodeJpeg(
        video: video,
        output: output,
        timeMs: pulled,
        maxWidth: maxWidth,
        maxHeight: maxHeight,
        quality: quality,
        accurate: accurate,
        fastSeek: fastSeek,
      );
      if (retry) return output;
    }
    return null;
  }

  Future<bool> _encodeJpeg({
    required String video,
    required String output,
    required int timeMs,
    required int maxWidth,
    required int maxHeight,
    required int quality,
    bool accurate = false,
    bool fastSeek = false,
  }) async {
    if (accurate) {
      return _encodeJpegHardened(
        video: video,
        output: output,
        timeMs: timeMs,
        maxWidth: maxWidth,
        maxHeight: maxHeight,
        quality: quality,
      );
    }

    // Timeline filmstrip path — keep the previous stable encode.
    // Seek after -i for frame-accurate grabs (input -ss is faster but can
    // land on the wrong keyframe, especially on concatenated sources).
    final seek = ['-ss', (timeMs / 1000).toStringAsFixed(3)];
    final arguments = <String>[
      '-y',
      if (fastSeek) ...seek,
      '-i',
      video,
      if (!fastSeek) ...seek,
      '-frames:v',
      '1',
      '-update',
      '1',
      '-q:v',
      '${_qscale(quality)}',
    ];
    final scale = _scale(maxWidth, maxHeight);
    if (scale != null) arguments.addAll(['-vf', scale]);
    arguments.add(output);

    final session = await FFmpegKit.executeWithArguments(arguments);
    final code = await session.getReturnCode();
    final file = File(output);
    if (ReturnCode.isSuccess(code) &&
        await file.exists() &&
        await file.length() > 0) {
      return true;
    }
    if (await file.exists()) await file.delete();
    final text = await session.getOutput() ?? '';
    final tail = text.length > 400 ? text.substring(text.length - 400) : text;
    avEditorLog(
      'thumbnail ffmpeg failed timeMs=$timeMs code=${code?.getValue()} $tail',
    );
    return false;
  }

  /// YouTube / HDR scrubber: try decode seek then input seek + yuv420p.
  Future<bool> _encodeJpegHardened({
    required String video,
    required String output,
    required int timeMs,
    required int maxWidth,
    required int maxHeight,
    required int quality,
  }) async {
    final scale = _scale(maxWidth, maxHeight);
    final q = '${_qscale(quality)}';
    final seek = (timeMs / 1000).toStringAsFixed(3);
    for (final inputSeek in [false, true]) {
      final arguments = <String>['-y'];
      if (inputSeek) arguments.addAll(['-ss', seek]);
      arguments.addAll(['-i', video]);
      if (!inputSeek) arguments.addAll(['-ss', seek]);
      arguments.addAll(['-frames:v', '1', '-update', '1', '-q:v', q]);
      final vf = [if (scale != null) scale, 'format=yuv420p'].join(',');
      arguments.addAll(['-vf', vf, output]);

      final session = await FFmpegKit.executeWithArguments(arguments);
      final code = await session.getReturnCode();
      final file = File(output);
      if (ReturnCode.isSuccess(code) &&
          await file.exists() &&
          await file.length() > 0) {
        return true;
      }
      if (await file.exists()) await file.delete();
      if (!inputSeek) {
        final text = await session.getOutput() ?? '';
        final tail = text.length > 400
            ? text.substring(text.length - 400)
            : text;
        avEditorLog(
          'thumbnail ffmpeg failed timeMs=$timeMs code=${code?.getValue()} $tail',
        );
      }
    }
    return false;
  }

  String? _scale(int maxWidth, int maxHeight) {
    if (maxWidth > 0 && maxHeight > 0) {
      return 'scale=$maxWidth:$maxHeight:force_original_aspect_ratio=decrease';
    }
    if (maxHeight > 0) return 'scale=-2:$maxHeight';
    if (maxWidth > 0) return 'scale=$maxWidth:-2';
    return null;
  }

  int _qscale(int quality) {
    final q = quality.clamp(1, 100);
    return (31 - ((q - 1) * 29 / 99)).round().clamp(2, 31);
  }
}

import 'dart:async';
import 'dart:io';
import 'dart:math';

import 'package:aveditor/models/media_asset.dart';
import 'package:aveditor/models/video_project.dart';
import 'package:aveditor/models/voice_ducking.dart';
import 'package:aveditor/services/music_storage_service.dart';
import 'package:aveditor/services/video_probe_service.dart';
import 'package:aveditor/utils/av_editor_log.dart';
import 'package:ffmpeg_kit_flutter_new_min_gpl/ffmpeg_kit.dart';
import 'package:ffmpeg_kit_flutter_new_min_gpl/ffmpeg_session.dart';
import 'package:ffmpeg_kit_flutter_new_min_gpl/return_code.dart';

/// One audible stretch of the export: [path] from [sourceStartMs], played at
/// [speed] for [durationMs], placed at [timelineStartMs]. Fades are already resolved
/// (AudioEnvelope / ProjectMusic rules), so the curve matches the preview.
class AudioMixInput {
  const AudioMixInput({
    required this.path,
    required this.sourceStartMs,
    required this.durationMs,
    required this.timelineStartMs,
    required this.volume,
    required this.fadeInMs,
    required this.fadeOutMs,
    this.speed = 1,
    this.ducking = VoiceDucking.none,
  });

  final String path;
  final int sourceStartMs;
  final int durationMs;
  final int timelineStartMs;
  final double volume;
  final int fadeInMs;
  final int fadeOutMs;
  final double speed;

  /// Lowers it under voices, in timeline time.
  final VoiceDucking ducking;

  /// Length read from the file.
  int get sourceDurationMs => (durationMs * speed).round();
}

/// Adds the audio track to a picture-only export (the Android engine encodes
/// video, transitions and text but no sound). Clip audio and music are mixed
/// with the same volume and cubic ease-out fades as the preview; the video
/// stream is copied untouched.
class ExportAudioMixdown {
  const ExportAudioMixdown({this.probeService = const VideoProbeService()});

  final VideoProbeService probeService;

  static const sampleRate = 44100;

  /// Clip audio (back to back, like the packed timeline) and music clips that
  /// can be heard. Silent, muted and image clips are left out.
  Future<List<AudioMixInput>> inputsFor(
    VideoProject project, {
    required int totalMs,
  }) async {
    final inputs = <AudioMixInput>[];
    final hasAudio = <String, bool>{};
    var cursorMs = 0;
    for (final segment in project.segments) {
      final startMs = cursorMs;
      final durationMs = segment.duration.inMilliseconds;
      cursorMs += durationMs;
      if (durationMs <= 0 || segment.volume <= 0) continue;
      if (project.assetById(segment.mediaId)?.kind == MediaAssetKind.image) {
        continue;
      }
      final path = project.pathForSegment(segment);
      if (path == null) continue;
      final audible = hasAudio[path] ??= await probeService.hasAudioStream(
        path,
      );
      if (!audible) continue;
      inputs.add(
        AudioMixInput(
          path: path,
          sourceStartMs: segment.start.inMilliseconds,
          durationMs: durationMs,
          timelineStartMs: startMs,
          volume: segment.volume,
          fadeInMs: segment.effectiveFadeIn.inMilliseconds,
          fadeOutMs: segment.effectiveFadeOut.inMilliseconds,
          speed: segment.speed,
        ),
      );
    }
    for (final clip in project.musicTracks) {
      final startMs = clip.timelineStart.inMilliseconds;
      final durationMs = clip.clipDuration.inMilliseconds
          .clamp(0, totalMs - startMs)
          .toInt();
      if (durationMs <= 0 || clip.volume <= 0) continue;
      final path = MusicStorageService.musicPath(project.projectDir, clip);
      if (!await File(path).exists()) continue;
      inputs.add(
        AudioMixInput(
          path: path,
          sourceStartMs: clip.sourceOffset.inMilliseconds,
          durationMs: durationMs,
          timelineStartMs: startMs,
          volume: clip.volume,
          fadeInMs: clip.effectiveFadeIn.inMilliseconds,
          fadeOutMs: clip.effectiveFadeOut.inMilliseconds,
          ducking: VoiceDucking.forClip(clip, project.musicTracks),
        ),
      );
    }
    return inputs;
  }

  /// Writes [videoPath]'s picture plus the mixed [inputs] to [outputPath].
  Future<void> mux({
    required String videoPath,
    required String outputPath,
    required List<AudioMixInput> inputs,
    required int totalMs,
    void Function(double progress)? onProgress,
  }) async {
    final arguments = buildArguments(
      videoPath: videoPath,
      outputPath: outputPath,
      inputs: inputs,
      totalMs: totalMs,
    );
    avEditorLog('export audio mixdown ${arguments.join(' ')}');
    final done = Completer<FFmpegSession>();
    await FFmpegKit.executeWithArgumentsAsync(
      arguments,
      (session) {
        if (!done.isCompleted) done.complete(session);
      },
      null,
      (statistics) {
        if (onProgress == null || totalMs <= 0) return;
        final fraction = statistics.getTime() / totalMs;
        if (fraction.isNaN) return;
        onProgress(fraction.clamp(0.0, 1.0));
      },
    );
    final session = await done.future;
    if (ReturnCode.isSuccess(await session.getReturnCode())) return;
    final logs = await session.getAllLogsAsString();
    throw StateError('export audio mixdown failed: $logs');
  }

  /// ffmpeg arguments: input 0 is the picture, then one input per [inputs].
  static List<String> buildArguments({
    required String videoPath,
    required String outputPath,
    required List<AudioMixInput> inputs,
    required int totalMs,
  }) {
    final graph = <String>[];
    final labels = <String>[];
    for (var i = 0; i < inputs.length; i++) {
      final input = inputs[i];
      final label = '[a$i]';
      graph.add(
        '[${i + 1}:a]'
        'atrim=start=${_seconds(input.sourceStartMs)}'
        ':duration=${_seconds(input.sourceDurationMs)},'
        'asetpts=PTS-STARTPTS,'
        '${tempoFilters(input)}'
        'aresample=$sampleRate,'
        'aformat=sample_fmts=fltp:channel_layouts=stereo,'
        "volume='${gainExpression(input)}':eval=frame,"
        'adelay=delays=${input.timelineStartMs}:all=1'
        '$label',
      );
      labels.add(label);
    }
    final total = _seconds(totalMs);
    // Pad with silence to the full length (text / black tail), then cut there.
    final mix = labels.length == 1
        ? labels.single
        : '${labels.join()}amix=inputs=${labels.length}'
              ':normalize=0:duration=longest,';
    graph.add('${mix}apad,atrim=end=$total[aout]');
    return [
      '-y',
      '-i',
      videoPath,
      for (final input in inputs) ...['-i', input.path],
      '-filter_complex',
      graph.join(';'),
      '-map',
      '0:v:0',
      '-map',
      '[aout]',
      '-c:v',
      'copy',
      '-c:a',
      'aac',
      '-b:a',
      '192k',
      '-t',
      total,
      outputPath,
    ];
  }

  /// Speed change that keeps the pitch. atempo sounds clean only up to 2x, so
  /// faster clips go through it in equal steps. Empty at normal speed.
  static String tempoFilters(AudioMixInput input) {
    if (input.speed == 1) return '';
    return '${atempo(input.speed)},'
        'atrim=end=${_seconds(input.durationMs)},';
  }

  /// The ffmpeg filter behind [tempoFilters].
  static String atempo(double speed) {
    final steps = speed <= 2 ? 1 : (log(speed) / ln2).ceil();
    final step = pow(speed, 1 / steps).toStringAsFixed(6);
    return List.filled(steps, 'atempo=$step').join(',');
  }

  /// level × min(fade-in, fade-out), each `1 - (1 - x)^3` (AudioEnvelope),
  /// × the ducking under voices.
  static String gainExpression(AudioMixInput input) {
    final level = input.volume.clamp(0.0, 1.0).toStringAsFixed(4);
    final d = _seconds(input.durationMs);
    final terms = <String>[];
    if (input.fadeInMs > 0) {
      final fi = _seconds(input.fadeInMs);
      terms.add('if(lt(t,$fi),1-pow(1-t/$fi,3),1)');
    }
    if (input.fadeOutMs > 0) {
      final fo = _seconds(input.fadeOutMs);
      terms.add('if(gt(t,$d-$fo),1-pow(1-max(0,$d-t)/$fo,3),1)');
    }
    final own = switch (terms.length) {
      0 => level,
      1 => '$level*${terms.single}',
      _ => '$level*min(${terms[0]},${terms[1]})',
    };
    final ducking = _duckingExpression(input);
    return ducking == null ? own : '$own*$ducking';
  }

  /// [VoiceDucking.gainAt] in ffmpeg's words, with t from the clip's start.
  /// The stretches never touch, so their depths can be added up.
  static String? _duckingExpression(AudioMixInput input) {
    final depths = <String>[];
    for (final (start, end) in input.ducking.spans) {
      final from =
          (start - VoiceDucking.fadeDown).inMilliseconds -
          input.timelineStartMs;
      final to =
          (end + VoiceDucking.fadeUp).inMilliseconds - input.timelineStartMs;
      if (to <= 0 || from >= input.durationMs) continue;
      final down = _seconds(VoiceDucking.fadeDown.inMilliseconds);
      final up = _seconds(VoiceDucking.fadeUp.inMilliseconds);
      depths.add(
        'clip(min((t-(${_seconds(from)}))/$down,(${_seconds(to)}-t)/$up),0,1)',
      );
    }
    if (depths.isEmpty) return null;
    return '(1-${1 - VoiceDucking.level}*(${depths.join('+')}))';
  }

  static String _seconds(int ms) => (ms / 1000).toStringAsFixed(3);
}

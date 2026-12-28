import 'dart:async';
import 'dart:io';

import 'package:aveditor/models/clip_segment.dart';
import 'package:aveditor/models/video_project.dart';
import 'package:aveditor/services/export_service.dart';
import 'package:aveditor/services/native_video_engine.dart';
import 'package:aveditor/utils/video_cut_plan.dart';
import 'package:ffmpeg_kit_flutter_new_min_gpl/ffmpeg_kit.dart';
import 'package:ffmpeg_kit_flutter_new_min_gpl/ffmpeg_session.dart';
import 'package:ffmpeg_kit_flutter_new_min_gpl/return_code.dart';
import 'package:path/path.dart' as p;
import 'package:path_provider/path_provider.dart';
import 'package:uuid/uuid.dart';

/// What a cut writes: the part itself, or only its sound.
enum VideoCutKind { video, sound }

/// The person stopped the cut.
class VideoCutCancelled implements Exception {
  const VideoCutCancelled();
}

/// Writes parts of a video to a file, without a project.
class VideoCutService {
  VideoCutService({this.exporter = const ExportService()});

  final ExportService exporter;

  /// Sound files: AAC, which phones, messengers and editors all open.
  static const soundExtension = '.m4a';
  static const videoExtension = '.mp4';

  int? _soundSession;
  var _cancelled = false;

  /// Writes [parts] of [path], joined, as a file named [baseName] and returns
  /// where it is. Throws [VideoCutCancelled] after [cancel].
  Future<String> cut(
    VideoCutKind kind, {
    required String path,
    required List<CutPart> parts,
    required String baseName,
    void Function(double progress)? onProgress,
  }) async {
    _cancelled = false;
    try {
      final file = switch (kind) {
        VideoCutKind.video => await _video(path, parts, onProgress),
        VideoCutKind.sound => await _sound(path, parts, onProgress),
      };
      if (_cancelled) {
        await File(file).delete().catchError((_) => File(file));
        throw const VideoCutCancelled();
      }
      // The name is what other apps show when the file is shared.
      final named = p.join(p.dirname(file), '$baseName${p.extension(file)}');
      return (await File(file).rename(named)).path;
    } catch (_) {
      if (_cancelled) throw const VideoCutCancelled();
      rethrow;
    }
  }

  Future<void> cancel() async {
    _cancelled = true;
    final session = _soundSession;
    if (session != null) {
      await FFmpegKit.cancel(session);
      return;
    }
    await NativeVideoEngine.instance.cancelExport();
  }

  Future<String> _video(
    String path,
    List<CutPart> parts,
    void Function(double progress)? onProgress,
  ) => exporter.exportToFile(
    VideoProject(
      id: const Uuid().v4(),
      sourcePath: path,
      duration: cutLength(parts),
      segments: [
        for (final part in parts) ClipSegment(start: part.start, end: part.end),
      ],
    ),
    keepSource: true,
    onProgress: onProgress,
  );

  Future<String> _sound(
    String path,
    List<CutPart> parts,
    void Function(double progress)? onProgress,
  ) async {
    final dir = await getTemporaryDirectory();
    final output = p.join(
      dir.path,
      'aveditor_sound_${DateTime.now().millisecondsSinceEpoch}$soundExtension',
    );
    final length = cutLength(parts);
    final done = Completer<FFmpegSession>();
    final session = await FFmpegKit.executeWithArgumentsAsync(
      soundArguments(path: path, output: output, parts: parts),
      done.complete,
      null,
      (statistics) {
        final fraction = statistics.getTime() / length.inMilliseconds;
        if (fraction.isFinite) onProgress?.call(fraction.clamp(0.0, 1.0));
      },
    );
    _soundSession = session.getSessionId();
    try {
      final ended = await done.future;
      if (ReturnCode.isSuccess(await ended.getReturnCode())) return output;
      final logs = await ended.getAllLogsAsString();
      throw StateError('sound extract failed: $logs');
    } finally {
      _soundSession = null;
    }
  }

  /// Each part is an input of its own that seeks before opening the file: one
  /// late in a long video starts at once.
  /// Only the first sound track: iPhones add a second, spatial one.
  static List<String> soundArguments({
    required String path,
    required String output,
    required List<CutPart> parts,
  }) => [
    '-y',
    for (final part in parts) ...[
      '-ss',
      _seconds(part.start),
      '-t',
      _seconds(part.end - part.start),
      '-i',
      path,
    ],
    if (parts.length == 1) ...[
      '-map',
      '0:a:0',
    ] else ...[
      '-filter_complex',
      '${[for (var i = 0; i < parts.length; i++) '[$i:a:0]'].join()}'
          'concat=n=${parts.length}:v=0:a=1[out]',
      '-map',
      '[out]',
    ],
    '-vn',
    '-c:a',
    'aac',
    '-b:a',
    '192k',
    output,
  ];

  static String _seconds(Duration d) =>
      (d.inMilliseconds / 1000).toStringAsFixed(3);
}

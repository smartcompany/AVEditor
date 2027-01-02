import 'package:aveditor/models/project_music.dart';
import 'package:aveditor/models/video_project.dart';
import 'package:aveditor/services/media_concat_service.dart';
import 'package:aveditor/services/native_video_engine.dart';
import 'package:flutter/foundation.dart';

/// What a finished video actually holds, for `export_completed`: picks a
/// user only tried in a panel don't count. Lists are unique and sorted.
/// Local music is logged as `local` only — never the user's file name.
Map<String, Object?> exportUsageProps(VideoProject project) {
  final texts = project.overlays.where((o) => o.isText).toList();
  List<String> sorted(Iterable<String> values) =>
      values.toSet().toList()..sort();
  final speeds = sorted(
    project.segments.where((s) => s.speed != 1).map((s) => '${s.speed}x'),
  );
  return {
    'transitions': sorted(
      project.segments.map((s) => s.transitionId).whereType<String>(),
    ),
    'text_looks': sorted(texts.map((o) => o.packItemId ?? 'basic')),
    'texts': texts.length,
    'stickers': project.overlays.where((o) => o.isSticker).length,
    'effects': sorted(
      project.overlays.map((o) => o.effect?.id).whereType<String>(),
    ),
    if (project.look case final look?) 'look': look.id,
    'music': sorted(project.musicTracks.map(_musicKey)),
    'ending': project.endsWithEnding,
    'ratio': project.canvas.name,
    if (speeds.isNotEmpty) 'speeds': speeds,
  };
}

/// What an export reads, for `export_started` and `export_failed`: how many
/// files and formats, and the heaviest of them.
Future<Map<String, Object?>> exportSourceProps(VideoProject project) async {
  final paths = {
    for (final segment in project.segments)
      project.pathForSegment(segment) ?? project.primaryVideoPath,
  };
  final videos = paths.where((path) => !MediaConcatService.isImagePath(path));
  final counts = {
    'segments': project.segments.length,
    'source_videos': videos.length,
    'source_photos': paths.length - videos.length,
  };
  try {
    final infos = [
      for (final path in videos) await NativeVideoEngine.instance.probe(path),
    ];
    if (infos.isEmpty) return counts;
    final largest = infos.reduce(
      (a, b) => b.width * b.height > a.width * a.height ? b : a,
    );
    final formats = infos.map((info) => info.format).nonNulls.toSet().length;
    final rates = infos.map((info) => info.fps).nonNulls;
    return {
      ...counts,
      'source_largest': '${largest.width}x${largest.height}',
      if (rates.isNotEmpty)
        'source_fps': rates.reduce((a, b) => a > b ? a : b).round(),
      if (formats > 0) 'source_formats': formats,
    };
  } catch (error) {
    // Only for the log: the export itself reports an unreadable file.
    debugPrint('[export] source props failed: $error');
    return counts;
  }
}

String _musicKey(ProjectMusic music) {
  final id = music.externalId;
  if (music.source == MusicSource.local || id == null || id.isEmpty) {
    return 'local';
  }
  return '${music.source.name}:$id';
}

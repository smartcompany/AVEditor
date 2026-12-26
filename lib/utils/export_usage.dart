import 'package:aveditor/models/project_music.dart';
import 'package:aveditor/models/video_project.dart';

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

String _musicKey(ProjectMusic music) {
  final id = music.externalId;
  if (music.source == MusicSource.local || id == null || id.isEmpty) {
    return 'local';
  }
  return '${music.source.name}:$id';
}

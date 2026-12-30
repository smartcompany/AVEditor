import 'dart:math' as math;

import 'package:aveditor/models/clip_segment.dart';
import 'package:aveditor/models/video_project.dart';
import 'package:aveditor/services/auto_cut/ai_cut_footage.dart';
import 'package:aveditor/services/auto_cut/auto_cut_plan.dart';
import 'package:aveditor/services/scene_clip_service.dart';
import 'package:uuid/uuid.dart';

/// Longest timeline the all-in-one takes. What the AI gets does not grow with
/// it, but past this its pictures lie too far apart to find the good moments.
const allInOneMaxSource = Duration(hours: 1);

/// A photo's time in the video the AI gets, and so its longest in the
/// finished one.
const allInOnePhotoLength = Duration(seconds: 4);

/// Longest stretch one overview picture stands for.
const _stretch = Duration(seconds: 10);

/// Pictures in one sent video.
final _maxPictures =
    SceneClipService.maxDuration.inMicroseconds ~/
    SceneClipService.frameSpacing.inMicroseconds;

/// The clips of [project] the AI may use, each with its place on the timeline
/// clock of its own clip ([AutoCutFootage.mediaId] is the clip's id), so
/// speed, crop and what was cut away stay as the user left them. The bundled
/// ending and the closing of an earlier run are not among them.
List<AutoCutFootage> allInOneFootage(VideoProject project) => [
  for (final segment in project.segments)
    if (project.assetById(segment.mediaId) case final asset?
        when !asset.isEnding &&
            !project.allInOneIds.contains(asset.id) &&
            segment.duration > Duration.zero)
      AutoCutFootage(
        mediaId: segment.id,
        isImage: asset.isImage,
        start: Duration.zero,
        end: segment.duration,
      ),
];

/// Stretches from all over the videos of [footage], for the AI to look over
/// before it sees some of them closely. Every video has one, unless there are
/// more videos than pictures.
List<AiCutPiece> overviewStretches(List<AutoCutFootage> footage) {
  final videos = footage.where((file) => !file.isImage).toList();
  final total = videos.fold(Duration.zero, (sum, file) => sum + file.length);
  if (total <= Duration.zero) return const [];
  final stride = math.max(
    _stretch.inMicroseconds,
    (total.inMicroseconds / _maxPictures).ceil(),
  );
  final all = <AiCutPiece>[];
  for (final file in videos) {
    final whole = file.length.inMicroseconds;
    final count = math.max(1, (whole / stride).round());
    final share = whole ~/ count;
    final length = math.min(share, _stretch.inMicroseconds);
    for (var i = 0; i < count; i++) {
      final start =
          file.start +
          Duration(microseconds: share * i + (share - length) ~/ 2);
      all.add(
        AiCutPiece(
          file: file,
          start: start,
          end: start + Duration(microseconds: length),
        ),
      );
    }
  }
  if (all.length <= _maxPictures) return all;
  return [
    for (var i = 0; i < _maxPictures; i++) all[i * all.length ~/ _maxPictures],
  ];
}

/// Time left for videos next to the photos the AI gets of [footage].
Duration videoRoom(List<AutoCutFootage> footage) =>
    SceneClipService.maxDuration -
    _photos(footage).fold(Duration.zero, (sum, photo) => sum + photo.length);

List<AiCutPiece> _photos(List<AutoCutFootage> footage) => [
  for (final piece in _evenPieces(footage))
    if (piece.file.isImage) piece,
];

List<AiCutPiece> _evenPieces(List<AutoCutFootage> footage) => aiCutPieces(
  footage,
  limit: SceneClipService.maxDuration,
  photoLength: allInOnePhotoLength,
);

/// How many of [stretches] fit into [room].
int wantedStretches(List<AiCutPiece> stretches, Duration room) {
  final longest = stretches.fold(
    Duration.zero,
    (most, piece) => piece.length > most ? piece.length : most,
  );
  if (longest <= Duration.zero) return 0;
  return math.min(
    stretches.length,
    room.inMicroseconds ~/ longest.inMicroseconds,
  );
}

/// What the AI gets to see closely, in timeline order and never more than
/// [SceneClipService.maxDuration]. Everything when it fits. Otherwise the
/// [moments] (indexes into [stretches]) it chose from the overview and, while
/// there is room, others from all over; without an overview (null) even parts
/// of everything.
List<AiCutPiece> closeUpPieces(
  List<AutoCutFootage> footage, {
  required List<AiCutPiece> stretches,
  required List<int>? moments,
}) {
  if (moments == null) return _evenPieces(footage);
  final chosen = <int>{};
  var left = videoRoom(footage);
  void take(int index) {
    if (index < 0 || index >= stretches.length || chosen.contains(index)) {
      return;
    }
    final length = stretches[index].length;
    if (length > left) return;
    chosen.add(index);
    left -= length;
  }

  moments.forEach(take);
  final rest = [
    for (var i = 0; i < stretches.length; i++)
      if (!chosen.contains(i)) i,
  ];
  // Every so-manieth of the rest first, then what lies between.
  for (var step = 8; step > 0; step ~/= 2) {
    for (var i = 0; i < rest.length; i += step) {
      take(rest[i]);
    }
  }

  final byFile = <String, List<AiCutPiece>>{};
  for (final index in chosen.toList()..sort()) {
    final piece = stretches[index];
    final parts = byFile.putIfAbsent(piece.file.mediaId, () => []);
    // Next to each other: one part, so that no sentence is cut in two.
    if (parts.isNotEmpty && parts.last.end == piece.start) {
      parts.add(
        AiCutPiece(
          file: piece.file,
          start: parts.removeLast().start,
          end: piece.end,
        ),
      );
    } else {
      parts.add(piece);
    }
  }
  for (final photo in _photos(footage)) {
    byFile[photo.file.mediaId] = [photo];
  }
  return [for (final file in footage) ...?byFile[file.mediaId]];
}

/// The part of [segment] from [from] to [to] of its time on the timeline.
ClipSegment partOf(
  ClipSegment segment,
  Duration from,
  Duration to, {
  required bool isImage,
}) => segment.copyWith(
  id: const Uuid().v4(),
  start: isImage ? Duration.zero : segment.sourceAt(from),
  end: isImage ? to - from : segment.sourceAt(to),
);

/// [project] with only [segments] on its timeline, for the services that read
/// one.
VideoProject projectOf(VideoProject project, List<ClipSegment> segments) =>
    VideoProject(
      id: project.id,
      sourcePath: project.sourcePath,
      duration: segments.fold(Duration.zero, (sum, s) => sum + s.duration),
      mediaAssets: project.mediaAssets,
      segments: segments,
    );

/// One clip per overview picture, each as long as a picture is shown and
/// with the middle of its stretch in its own middle.
List<ClipSegment> overviewClips(
  VideoProject project,
  List<AiCutPiece> stretches,
) {
  final byId = {for (final s in project.segments) s.id: s};
  const shown = SceneClipService.frameSpacing;
  return [
    for (final piece in stretches)
      if (byId[piece.file.mediaId] case final segment?)
        () {
          final middle = piece.start + piece.length ~/ 2;
          final half = piece.length < shown ? piece.length ~/ 2 : shown ~/ 2;
          final part = partOf(
            segment,
            middle - half,
            middle + half,
            isImage: false,
          );
          // Shorter than a picture is shown: played slower.
          return part.copyWith(
            speed: part.sourceDuration.inMicroseconds / shown.inMicroseconds,
          );
        }(),
  ];
}

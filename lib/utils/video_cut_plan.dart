import 'package:aveditor/utils/timeline_math.dart';

/// What the cut page makes of one video.
enum VideoCutMode {
  /// The picked part, as one video.
  keep,

  /// Everything but the picked part, joined into one video.
  remove,

  /// Every piece between the split points, each a video of its own.
  split,
}

/// A stretch of the source video.
typedef CutPart = ({Duration start, Duration end});

/// Shortest video a split may make.
const minCutPiece = minTrimDuration;

/// Most files one split writes: a slip of the finger on a long video must not
/// fill the album.
const maxCutPieces = 100;

Duration cutLength(Iterable<CutPart> parts) =>
    parts.fold(Duration.zero, (sum, part) => sum + (part.end - part.start));

/// What is left of a video of [duration] without [removed].
List<CutPart> partsWithout(CutPart removed, Duration duration) => [
  if (removed.start > Duration.zero) (start: Duration.zero, end: removed.start),
  if (removed.end < duration) (start: removed.end, end: duration),
];

/// The pieces between [points] (sorted, inside the video).
List<CutPart> piecesAt(List<Duration> points, Duration duration) {
  final edges = [Duration.zero, ...points, duration];
  return [
    for (var i = 0; i + 1 < edges.length; i++)
      (start: edges[i], end: edges[i + 1]),
  ];
}

/// Split points every [every]. A rest too short for a piece stays with the
/// last one: a "one minute" recording is often a few frames longer.
List<Duration> pointsEvery(Duration every, Duration duration) => [
  for (var at = every; duration - at >= minCutPiece; at += every) at,
];

/// [points] with [at] added; null when that leaves a piece too short or too
/// many of them.
List<Duration>? withPoint(
  List<Duration> points,
  Duration at,
  Duration duration,
) {
  if (points.length + 2 > maxCutPieces) return null;
  final near = [
    Duration.zero,
    ...points,
    duration,
  ].any((edge) => (edge - at).abs() < minCutPiece);
  return near ? null : ([...points, at]..sort());
}

/// Fewest whole seconds between split points that stay within [maxCutPieces].
int minSplitSeconds(Duration duration) =>
    (duration.inMilliseconds / 1000 / maxCutPieces).ceil();

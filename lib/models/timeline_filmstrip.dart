import 'package:aveditor/models/timeline_filmstrip_frame.dart';

/// Every decoded filmstrip frame, ordered so the one nearest to a time is
/// found without looking at all of them.
class TimelineFilmstrip {
  TimelineFilmstrip(Iterable<TimelineFilmstripFrame> frames)
    : frames = _sorted(frames) {
    for (final frame in this.frames) {
      (_byMedia[frame.mediaId] ??= []).add(frame);
    }
  }

  static final empty = TimelineFilmstrip(const []);

  /// In source time order.
  final List<TimelineFilmstripFrame> frames;

  final _byMedia = <String?, List<TimelineFilmstripFrame>>{};

  static List<TimelineFilmstripFrame> _sorted(
    Iterable<TimelineFilmstripFrame> frames,
  ) => frames.toList()..sort((a, b) => a.sourceTime.compareTo(b.sourceTime));

  TimelineFilmstrip withAdded(Iterable<TimelineFilmstripFrame> more) =>
      TimelineFilmstrip([...frames, ...more]);

  /// Frame of [mediaId] closest to [time]. Frames inside [start]..[end] win
  /// over closer ones outside, so a clip doesn't show what was cut away.
  ///
  /// Never another clip's frame, but untagged ones are allowed while the
  /// media has none of its own (legacy strip).
  TimelineFilmstripFrame? nearest(
    Duration time, {
    String? mediaId,
    Duration? start,
    Duration? end,
  }) {
    final list = mediaId == null
        ? frames
        : _byMedia[mediaId] ?? _byMedia[null] ?? const [];
    if (list.isEmpty) return null;
    if (start != null && end != null) {
      final from = _firstAtOrAfter(list, start);
      final to = _firstAtOrAfter(list, end);
      if (from < to) return _nearestIn(list, time, from, to);
    }
    return _nearestIn(list, time, 0, list.length);
  }

  static TimelineFilmstripFrame _nearestIn(
    List<TimelineFilmstripFrame> list,
    Duration time,
    int from,
    int to,
  ) {
    final after = _firstAtOrAfter(list, time).clamp(from, to - 1);
    if (after == from) return list[after];
    final before = list[after - 1];
    return time - before.sourceTime <= (list[after].sourceTime - time).abs()
        ? before
        : list[after];
  }

  static int _firstAtOrAfter(List<TimelineFilmstripFrame> list, Duration time) {
    var low = 0;
    var high = list.length;
    while (low < high) {
      final mid = (low + high) >> 1;
      if (list[mid].sourceTime < time) {
        low = mid + 1;
      } else {
        high = mid;
      }
    }
    return low;
  }
}

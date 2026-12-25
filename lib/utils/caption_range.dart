/// Part of the timeline AI captions are made for, in sequence time.
class CaptionRange {
  const CaptionRange(this.start, this.end);

  final Duration start;
  final Duration end;

  Duration get length => end - start;

  @override
  bool operator ==(Object other) =>
      other is CaptionRange && other.start == start && other.end == end;

  @override
  int get hashCode => Object.hash(start, end);

  @override
  String toString() => 'CaptionRange($start, $end)';
}

/// Whether one run can cover a range. A part of a range that fits must fit
/// too.
typedef CaptionRangeFits = bool Function(CaptionRange range);

/// [range], shortened to the longest part that [fits]. It keeps its start,
/// or its end with [keepEnd].
CaptionRange fitCaptionRange(
  CaptionRange range,
  CaptionRangeFits fits, {
  bool keepEnd = false,
}) {
  if (fits(range)) return range;
  CaptionRange ofLength(int ms) {
    final length = Duration(milliseconds: ms);
    return keepEnd
        ? CaptionRange(range.end - length, range.end)
        : CaptionRange(range.start, range.start + length);
  }

  var low = 0;
  var high = range.length.inMilliseconds;
  while (high - low > 1) {
    final mid = (low + high) >> 1;
    if (fits(ofLength(mid))) {
      low = mid;
    } else {
      high = mid;
    }
  }
  return ofLength(low);
}

/// What is picked before the user chooses: all of it, or when one run can't
/// cover that, as much as it can from [here] (the last part near the end).
CaptionRange defaultCaptionRange({
  required Duration total,
  required Duration here,
  required CaptionRangeFits fits,
}) {
  final whole = CaptionRange(Duration.zero, total);
  if (fits(whole)) return whole;
  final last = fitCaptionRange(whole, fits, keepEnd: true);
  if (here >= last.start) return last;
  return fitCaptionRange(CaptionRange(here, total), fits);
}

/// [range] moved by [delta] without leaving 0..[total].
CaptionRange shiftCaptionRange(
  CaptionRange range,
  Duration delta,
  Duration total,
) {
  var start = range.start + delta;
  final latest = total - range.length;
  if (start > latest) start = latest;
  if (start < Duration.zero) start = Duration.zero;
  return CaptionRange(start, start + range.length);
}

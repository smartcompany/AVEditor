import 'dart:math' as math;

/// What one moment of a video looks like (see `AutoCutAnalyzer`).
class FootageSample {
  const FootageSample({
    required this.at,
    required this.sharpness,
    required this.exposure,
    required this.cameraMove,
    required this.action,
    required this.sceneBreak,
  });

  /// Time in the source file.
  final Duration at;

  /// Fine detail against the sharpest moment of the same video, 0–1.
  final double sharpness;

  /// 1 = well lit, 0 = black or blown out.
  final double exposure;

  /// How fast the whole picture shifts, 0 = still, 1 = whipping around.
  final double cameraMove;

  /// Movement left after the camera's own: people, water, cars. 0–1.
  final double action;

  /// The picture is a different scene than at the previous sample.
  final bool sceneBreak;
}

/// One picked photo or video, in the order the user picked it.
class AutoCutFootage {
  const AutoCutFootage({
    required this.mediaId,
    required this.isImage,
    required this.start,
    required this.end,
    this.samples = const [],
  });

  final String mediaId;
  final bool isImage;

  /// Part that may be used (the whole file unless trimmed in the gallery).
  final Duration start;
  final Duration end;

  /// Empty for photos and for videos whose frames could not be read.
  final List<FootageSample> samples;

  Duration get length => end - start;
}

/// Part of one media file on the finished timeline.
class AutoCutClip {
  const AutoCutClip({
    required this.mediaId,
    required this.start,
    required this.end,
  });

  final String mediaId;
  final Duration start;
  final Duration end;

  Duration get length => end - start;
}

/// Length an auto cut aims for when there is more footage than that.
const kAutoCutTargetLength = Duration(seconds: 30);

/// Many picks shorten each clip rather than running past this.
const kAutoCutMaxLength = Duration(seconds: 60);

/// The editor does not keep shorter clips.
const kAutoCutMinClip = Duration(seconds: 1);

/// Picks which part of each file is used and for how long.
///
/// Files stay in pick order and each one is used at least once. With a [beat],
/// every cut falls on a multiple of it. [seed] 0 gives the best-scoring parts;
/// other seeds trade a little quality for a different selection.
List<AutoCutClip> planAutoCut({
  required List<AutoCutFootage> footage,
  required Duration clipLength,
  required Duration? beat,
  int seed = 0,
}) {
  final usable = [
    for (final f in footage)
      if (f.isImage || f.length >= kAutoCutMinClip) f,
  ];
  if (usable.isEmpty) return const [];

  final slot = _slotLength(clipLength, beat, usable.length).inMicroseconds;
  final starts = _pickStarts(
    usable,
    slot,
    noise: seed == 0 ? null : math.Random(seed),
  );
  final clips = <AutoCutClip>[];
  var cursor = 0; // timeline position in µs

  for (var i = 0; i < usable.length; i++) {
    final file = usable[i];
    var free = file.start.inMicroseconds;
    for (var part = 0; part < starts[i].length; part++) {
      final limit = part + 1 < starts[i].length
          ? starts[i][part + 1]
          : file.end.inMicroseconds;
      final length = _lengthOnBeat(
        cursor: cursor,
        wanted: slot,
        available: file.isImage ? slot * 2 : limit - free,
        beat: beat?.inMicroseconds,
      );
      // A clip that had to grow to reach the beat starts a little earlier.
      final start = file.isImage
          ? 0
          : math.max(free, math.min(starts[i][part], limit - length));
      clips.add(
        AutoCutClip(
          mediaId: file.mediaId,
          start: Duration(microseconds: start),
          end: Duration(microseconds: start + length),
        ),
      );
      free = start + length;
      cursor += length;
    }
  }
  return _toMilliseconds(clips);
}

/// Whole number of beats (1, 2, 4, 8) closest to [wanted], shortened when
/// [files] of them would run past [kAutoCutMaxLength].
Duration _slotLength(Duration wanted, Duration? beat, int files) {
  final perFile = kAutoCutMaxLength ~/ files;
  final limit = perFile < kAutoCutMinClip ? kAutoCutMinClip : perFile;
  if (beat == null) return wanted < limit ? wanted : limit;

  Duration? best;
  var bestDistance = double.infinity;
  for (final beats in const [1, 2, 4, 8]) {
    final length = beat * beats;
    if (length < kAutoCutMinClip) continue;
    if (best != null && length > limit) break;
    final distance = (math.log(
      length.inMicroseconds / wanted.inMicroseconds,
    )).abs();
    if (distance >= bestDistance) continue;
    best = length;
    bestDistance = distance;
  }
  return best!;
}

/// Extra parts of a video must look nearly as good as its best one. Filling
/// the target length with blurred or black footage is worse than stopping.
const _extraPartTolerance = 0.45;

/// Start times of the parts to use, per file and in time order: the best part
/// of every file, then further good parts until the target length.
List<List<int>> _pickStarts(
  List<AutoCutFootage> files,
  int slot, {
  required math.Random? noise,
}) {
  final picked = <List<int>>[];
  final bestScores = <double>[];
  final candidates = <List<({int start, double score})>>[];
  for (final file in files) {
    final options = file.isImage
        ? [(start: 0, score: 0.0)]
        : _candidates(file, slot, noise);
    final best = options.reduce((a, b) => b.score > a.score ? b : a);
    picked.add([best.start]);
    bestScores.add(best.score);
    candidates.add(file.isImage ? const [] : options);
  }

  final wanted = kAutoCutTargetLength.inMicroseconds ~/ slot;
  for (var total = files.length; total < wanted; total++) {
    var bestFile = -1;
    var bestStart = 0;
    var bestScore = double.negativeInfinity;
    for (var i = 0; i < files.length; i++) {
      final roomy = files[i].length.inMicroseconds / (wanted + 1);
      for (final option in candidates[i]) {
        if (option.score < bestScores[i] - _extraPartTolerance) continue;
        var nearest = double.infinity;
        for (final start in picked[i]) {
          nearest = math.min(nearest, (option.start - start).abs() - slot + .0);
        }
        // Two parts that touch would play on as one clip.
        if (nearest < slot / 4) continue;
        final score =
            option.score -
            bestScores[i] -
            0.15 * picked[i].length +
            0.3 * math.min(1, nearest / roomy);
        if (score <= bestScore) continue;
        bestFile = i;
        bestStart = option.start;
        bestScore = score;
      }
    }
    if (bestFile < 0) break;
    picked[bestFile].add(bestStart);
  }
  for (final starts in picked) {
    starts.sort();
  }
  return picked;
}

/// Length from [cursor] to the beat nearest the [wanted] end that the file
/// can still fill. A file too short to reach any beat plays whole, and the
/// next clip lands back on the grid.
int _lengthOnBeat({
  required int cursor,
  required int wanted,
  required int available,
  required int? beat,
}) {
  final most = math.min(wanted, available);
  if (beat == null) return most;
  final minimum = kAutoCutMinClip.inMicroseconds;
  var end = ((cursor + wanted) / beat).round() * beat;
  while (end - cursor > available) {
    end -= beat;
  }
  if (end - cursor >= minimum) return end - cursor;
  return available < minimum ? available : math.max(minimum, most);
}

/// Every place in [file] a part of [slot] could start, with how good it looks.
List<({int start, double score})> _candidates(
  AutoCutFootage file,
  int slot,
  math.Random? noise,
) {
  final from = file.start.inMicroseconds;
  final last = file.end.inMicroseconds - slot;
  if (last <= from) return [(start: from, score: 0)];
  // Fine steps in short videos, at most a few hundred places in long ones.
  final step = math.max(200000, (last - from) ~/ 400);
  final middle = (from + last) / 2;
  return [
    for (var start = from; start <= last; start += step)
      (
        start: start,
        score:
            _score(file, start, start + slot) -
            // Close calls go to the middle: phones shake at both ends.
            0.1 * (start - middle).abs() / (last - from) +
            (noise == null ? 0 : noise.nextDouble() * 0.4),
      ),
  ];
}

double _score(AutoCutFootage file, int start, int end) {
  var sum = 0.0;
  var count = 0;
  var breaks = 0;
  FootageSample? nearest;
  final middle = (start + end) ~/ 2;
  for (final s in file.samples) {
    final at = s.at.inMicroseconds;
    if (nearest == null ||
        (at - middle).abs() < (nearest.at.inMicroseconds - middle).abs()) {
      nearest = s;
    }
    if (at < start || at > end) continue;
    sum += _quality(s);
    count++;
    if (s.sceneBreak && at > start) breaks++;
  }
  // Long videos are sampled more thinly than one clip.
  if (count == 0) return nearest == null ? 0 : _quality(nearest);
  return sum / count - 0.5 * breaks;
}

double _quality(FootageSample s) =>
    s.sharpness + 0.8 * s.exposure + 0.5 * s.action - 1.2 * s.cameraMove;

/// Whole milliseconds (what a project stores), rounded on the running total
/// so the error never adds up and late cuts stay on the beat.
List<AutoCutClip> _toMilliseconds(List<AutoCutClip> clips) {
  var exact = 0;
  var placed = 0;
  return [
    for (final clip in clips)
      () {
        exact += clip.length.inMicroseconds;
        final length = exact ~/ 1000 - placed;
        placed += length;
        final start = clip.start.inMilliseconds;
        return AutoCutClip(
          mediaId: clip.mediaId,
          start: Duration(milliseconds: start),
          end: Duration(milliseconds: start + length),
        );
      }(),
  ];
}

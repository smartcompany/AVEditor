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
/// every cut falls on a multiple of it, but the whole stays about as long as
/// without: the user was told that length before the music was known. [seed] 0 gives the best-scoring parts;
/// other seeds trade a little quality for a different selection.
///
/// A cut shorter than [repeatTo] shows its clips again until it is that long;
/// null leaves it short.
List<AutoCutClip> planAutoCut({
  required List<AutoCutFootage> footage,
  required Duration clipLength,
  required Duration? beat,
  int seed = 0,
  Duration? repeatTo,
}) {
  final usable = [
    for (final f in footage)
      if (f.isImage || f.length >= kAutoCutMinClip) f,
  ];
  if (usable.isEmpty) return const [];

  final slot = _slotLength(clipLength, usable.length).inMicroseconds;
  final grid = beat == null ? null : _cutGrid(clipLength, beat).inMicroseconds;
  final starts = _pickStarts(
    usable,
    slot,
    atLeast: repeatTo,
    noise: seed == 0 ? null : math.Random(seed),
  );
  final clips = <AutoCutClip>[];
  var cursor = 0; // timeline position in µs
  var ideal = 0; // the same if no cut had to wait for a beat

  for (var i = 0; i < usable.length; i++) {
    final file = usable[i];
    var free = file.start.inMicroseconds;
    for (var part = 0; part < starts[i].length; part++) {
      final limit = part + 1 < starts[i].length
          ? starts[i][part + 1]
          : file.end.inMicroseconds;
      final available = file.isImage ? slot * 2 : limit - free;
      ideal += math.min(slot, available);
      final length = _lengthOnBeat(
        cursor: cursor,
        end: ideal,
        available: available,
        beat: grid,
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
  if (repeatTo != null) {
    _repeatClips(
      clips,
      until: math.min(
        repeatTo.inMicroseconds,
        kAutoCutMaxLength.inMicroseconds,
      ),
      beat: grid,
      order: math.Random(seed),
    );
  }
  return _toMilliseconds(clips);
}

/// [clips], chosen by the AI, moved onto the music's [beat] as [planAutoCut]
/// does: a clip gets a little longer or shorter at its end, as far as its
/// file in [footage] goes. Order and starts stay.
///
/// When they are shorter than [repeatTo], other good parts of [footage]
/// follow, then all of them again, until it is that long.
List<AutoCutClip> fitToBeat(
  List<AutoCutClip> clips, {
  required List<AutoCutFootage> footage,
  required Duration clipLength,
  required Duration? beat,
  required Duration? repeatTo,
}) {
  final files = {for (final file in footage) file.mediaId: file};
  final grid = beat == null ? null : _cutGrid(clipLength, beat).inMicroseconds;
  final fitted = <AutoCutClip>[];
  var cursor = 0;
  var ideal = 0;
  void add(AutoCutClip clip) {
    final file = files[clip.mediaId];
    if (file == null) return;
    ideal += clip.length.inMicroseconds;
    final length = _lengthOnBeat(
      cursor: cursor,
      end: ideal,
      available: file.isImage
          ? clip.length.inMicroseconds * 2
          : (file.end - clip.start).inMicroseconds,
      beat: grid,
    );
    fitted.add(
      AutoCutClip(
        mediaId: clip.mediaId,
        start: clip.start,
        end: clip.start + Duration(microseconds: length),
      ),
    );
    cursor += length;
  }

  clips.forEach(add);
  if (repeatTo != null) {
    final until = math.min(
      repeatTo.inMicroseconds,
      kAutoCutMaxLength.inMicroseconds,
    );
    final others = planAutoCut(
      footage: footage,
      clipLength: clipLength,
      beat: null,
    );
    for (final other in others) {
      if (cursor >= until) break;
      final photo = files[other.mediaId]?.isImage ?? false;
      if (fitted.any((clip) => _showsAgain(clip, other, photo: photo))) {
        continue;
      }
      add(other);
    }
    _repeatClips(fitted, until: until, beat: grid, order: math.Random(0));
  }
  return _toMilliseconds(fitted);
}

/// Whether [next] shows a moment that [shown] already had. A photo always
/// does.
bool _showsAgain(AutoCutClip shown, AutoCutClip next, {required bool photo}) {
  if (shown.mediaId != next.mediaId) return false;
  return photo || (next.start < shown.end && shown.start < next.end);
}

/// More showings of one moment than this look stuck, not lively.
const _mostShowings = 6;

/// Adds rounds of [clips] in a new order each time, never the same moment
/// twice in a row while there is another one.
void _repeatClips(
  List<AutoCutClip> clips, {
  required int until,
  required int? beat,
  required math.Random order,
}) {
  final once = [...clips];
  var cursor = clips.fold(0, (sum, clip) => sum + clip.length.inMicroseconds);
  for (var showing = 1; showing < _mostShowings; showing++) {
    final round = [...once]..shuffle(order);
    if (round.length > 1 && round.first == clips.last) {
      round.add(round.removeAt(0));
    }
    for (final clip in round) {
      if (cursor >= until) return;
      final length = _lengthOnBeat(
        cursor: cursor,
        end: cursor + clip.length.inMicroseconds,
        available: clip.length.inMicroseconds,
        beat: beat,
      );
      // The same object while unchanged, so the check above can tell.
      clips.add(
        length == clip.length.inMicroseconds
            ? clip
            : AutoCutClip(
                mediaId: clip.mediaId,
                start: clip.start,
                end: clip.start + Duration(microseconds: length),
              ),
      );
      cursor += length;
    }
  }
}

/// [wanted], shortened when [files] of them would run past
/// [kAutoCutMaxLength].
Duration _slotLength(Duration wanted, int files) {
  final perFile = kAutoCutMaxLength ~/ files;
  final limit = perFile < kAutoCutMinClip ? kAutoCutMinClip : perFile;
  return wanted < limit ? wanted : limit;
}

/// Cuts fall on every second beat, so they keep to one side of the bar. Above
/// 120 bpm two beats are under [kAutoCutMinClip]; short clips then use every
/// beat, which keeps a fast theme fast.
Duration _cutGrid(Duration wanted, Duration beat) =>
    beat * 2 < kAutoCutMinClip && wanted < beat * 4 ? beat : beat * 2;

/// Extra parts of a video must look nearly as good as its best one. Filling
/// the target length with blurred or black footage is worse than stopping.
const _extraPartTolerance = 0.45;

/// While a cut is still shorter than it has to be, another so-so moment beats
/// showing the same good one over and over.
const _fillPartTolerance = 1.0;

/// Start times of the parts to use, per file and in time order: the best part
/// of every file, then further good parts until the target length.
List<List<int>> _pickStarts(
  List<AutoCutFootage> files,
  int slot, {
  required Duration? atLeast,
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
    final short = atLeast != null && total * slot < atLeast.inMicroseconds;
    final tolerance = short ? _fillPartTolerance : _extraPartTolerance;
    var bestFile = -1;
    var bestStart = 0;
    var bestScore = double.negativeInfinity;
    for (var i = 0; i < files.length; i++) {
      final roomy = files[i].length.inMicroseconds / (wanted + 1);
      for (final option in candidates[i]) {
        if (option.score < bestScores[i] - tolerance) continue;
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

/// Length from [cursor] to the beat nearest [end] that the file can still
/// fill. A file too short to reach any beat plays whole, and the next clip
/// lands back on the grid.
int _lengthOnBeat({
  required int cursor,
  required int end,
  required int available,
  required int? beat,
}) {
  final minimum = kAutoCutMinClip.inMicroseconds;
  if (available < minimum) return available;
  final exact = (end - cursor).clamp(minimum, available);
  if (beat == null) return exact;
  var cut = (end / beat).round() * beat;
  while (cut - cursor < minimum) {
    cut += beat;
  }
  while (cut - cursor > available) {
    cut -= beat;
  }
  return cut - cursor >= minimum ? cut - cursor : exact;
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
            footageScore(file, start, start + slot) -
            // Close calls go to the middle: phones shake at both ends.
            0.1 * (start - middle).abs() / (last - from) +
            (noise == null ? 0 : noise.nextDouble() * 0.4),
      ),
  ];
}

/// How good [file] looks from [start] to [end] (µs); higher is better.
double footageScore(AutoCutFootage file, int start, int end) {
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

import 'dart:math' as math;
import 'dart:typed_data';

/// Steady pulse of a music track: beats at `first + n × period`.
class BeatGrid {
  const BeatGrid({required this.first, required this.period});

  /// First strong beat of a bar where the music is properly going (quiet
  /// intros skipped). Clips last 2, 4 or 8 beats, so cuts counted from a weak
  /// beat would all miss the hits.
  final Duration first;
  final Duration period;

  /// Length of one envelope value handed to [detect].
  static const hop = Duration(milliseconds: 10);

  static const _minPeriod = 40.0; // 150 bpm, in hops
  static const _maxPeriod = 91.0; // 66 bpm
  static const _periodStep = 0.03;

  /// Part of the track that is measured: enough beats for an exact tempo.
  static const _windowHops = 6000;

  /// Finds the pulse in a loudness [envelope] (one value per [hop]), or null
  /// when the track is too short or has no steady beat.
  ///
  /// Catalog music keeps one tempo, so this fits a single period and phase to
  /// the note onsets instead of following each beat, which wobbled by ~80 ms.
  static BeatGrid? detect(List<double> envelope) {
    if (envelope.length < 1000) return null;
    final onsets = _onsets(envelope);
    final start = _musicStart(envelope);
    final end = math.min(onsets.length, start + _windowHops);
    if (end - start < 800) return null;
    final part = Float64List.sublistView(onsets, start, end);

    var mean = 0.0;
    for (final v in part) {
      mean += v;
    }
    mean /= part.length;
    if (mean <= 0) return null;

    var bestValue = 0.0;
    var bestScore = 0.0;
    var bestPeriod = 0.0;
    var bestPhase = 0;
    for (var p = _minPeriod; p < _maxPeriod; p += _periodStep) {
      // Listeners tap closest to ~115 bpm; breaks ties with half/double time.
      final octaves = math.log(p / 52) / math.ln2 / 0.9;
      final weight = math.exp(-0.5 * octaves * octaves);
      for (var phase = 0; phase < p; phase++) {
        var sum = 0.0;
        var count = 0;
        for (var at = phase.toDouble(); at < part.length - 1; at += p) {
          sum += part[at.round()];
          count++;
        }
        final score = sum / count;
        if (score * weight <= bestValue) continue;
        bestValue = score * weight;
        bestScore = score;
        bestPeriod = p;
        bestPhase = phase;
      }
    }
    // Random phases score about the mean; real beats several times that.
    if (bestScore < mean * 2.5) return null;
    Duration hops(double n) =>
        Duration(microseconds: (n * hop.inMicroseconds).round());
    return BeatGrid(
      first: hops(
        start +
            bestPhase +
            _strongBeat(part, bestPhase, bestPeriod) * bestPeriod,
      ),
      period: hops(bestPeriod),
    );
  }

  /// Which of the first four beats starts the bar: the loudest hits, over the
  /// whole window.
  static int _strongBeat(Float64List onsets, int phase, double period) {
    final sums = List.filled(4, 0.0);
    final counts = List.filled(4, 0);
    var beat = 0;
    for (var at = phase.toDouble(); at < onsets.length - 1; at += period) {
      sums[beat % 4] += onsets[at.round()];
      counts[beat % 4]++;
      beat++;
    }
    var best = 0;
    for (var i = 1; i < 4; i++) {
      if (sums[i] / counts[i] > sums[best] / counts[best]) best = i;
    }
    return best;
  }

  /// How much louder each moment is than just before it, against its
  /// surroundings, lightly smoothed.
  static Float64List _onsets(List<double> envelope) {
    final n = envelope.length;
    final log = Float64List(n);
    for (var i = 0; i < n; i++) {
      log[i] = math.log(envelope[i] + 0.03);
    }
    final rise = Float64List(n);
    for (var i = 4; i < n; i++) {
      final before = (log[i - 4] + log[i - 3] + log[i - 2]) / 3;
      rise[i] = math.max(0, log[i] - before);
    }
    const half = 75;
    final sums = Float64List(n + 1);
    for (var i = 0; i < n; i++) {
      sums[i + 1] = sums[i] + rise[i];
    }
    final sharp = Float64List(n);
    for (var i = 0; i < n; i++) {
      final from = math.max(0, i - half);
      final to = math.min(n, i + half + 1);
      sharp[i] = math.max(0, rise[i] - (sums[to] - sums[from]) / (to - from));
    }
    final out = Float64List(n);
    for (var i = 1; i < n - 1; i++) {
      out[i] = 0.5 * sharp[i - 1] + sharp[i] + 0.5 * sharp[i + 1];
    }
    return out;
  }

  /// Where the track first holds a second at most of its usual loudness.
  static int _musicStart(List<double> envelope) {
    const second = 100;
    final seconds = <double>[];
    for (var i = 0; i + second <= envelope.length; i += second) {
      var sum = 0.0;
      for (var j = i; j < i + second; j++) {
        sum += envelope[j];
      }
      seconds.add(sum / second);
    }
    final sorted = [...seconds]..sort();
    final usual = sorted[sorted.length ~/ 2];
    final at = seconds.indexWhere((v) => v >= usual * 0.7);
    // A track that only opens up late still starts within its first third.
    return math.min(at, seconds.length ~/ 3) * second;
  }
}

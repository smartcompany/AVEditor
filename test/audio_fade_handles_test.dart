import 'package:aveditor/widgets/timeline_widget.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  test('short middle cut keeps distinct fade-in and fade-out knobs', () {
    // ~30px bar after a 3-way split at default zoom — old inset (18*2+8)
    // rejected hit-testing entirely and collapsed knobs.
    const left = 100.0;
    const right = 130.0;
    final xs = audioFadeHandleXs(
      left: left,
      right: right,
      fadeIn: Duration.zero,
      fadeOut: Duration.zero,
      duration: const Duration(seconds: 2),
    );

    expect(xs.inX, lessThan(xs.outX));
    expect(xs.inX, greaterThanOrEqualTo(left));
    expect(xs.outX, lessThanOrEqualTo(right));
    expect(audioFadeHandleInset(right - left), lessThan(18));
  });

  test('wide clip keeps ideal edge inset', () {
    expect(audioFadeHandleInset(120), 18);
    final xs = audioFadeHandleXs(
      left: 0,
      right: 200,
      fadeIn: Duration.zero,
      fadeOut: Duration.zero,
      duration: const Duration(seconds: 5),
    );
    expect(xs.inX, 18);
    expect(xs.outX, 182);
  });

  // Crashlytics 1.0.10: double.clamp threw while painting the music track.
  test('NaN or infinite edges never throw', () {
    for (final edges in [
      (double.nan, 200.0),
      (0.0, double.nan),
      (0.0, double.infinity),
      (double.negativeInfinity, double.infinity),
    ]) {
      expect(
        () => audioFadeHandleXs(
          left: edges.$1,
          right: edges.$2,
          fadeIn: const Duration(seconds: 1),
          fadeOut: const Duration(seconds: 1),
          duration: const Duration(seconds: 3),
        ),
        returnsNormally,
      );
    }
  });

  test('fades longer than the clip and odd widths never throw', () {
    for (var right = 20.0; right < 400; right += 0.37) {
      final xs = audioFadeHandleXs(
        left: 1234.5678,
        right: 1234.5678 + right,
        fadeIn: const Duration(seconds: 9),
        fadeOut: const Duration(seconds: 9),
        duration: const Duration(milliseconds: 1500),
      );
      expect(xs.inX, lessThanOrEqualTo(xs.outX));
    }
  });
}

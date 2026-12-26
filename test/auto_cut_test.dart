import 'dart:math' as math;
import 'dart:typed_data';

import 'package:aveditor/services/auto_cut/auto_cut_analyzer.dart';
import 'package:aveditor/services/auto_cut/auto_cut_plan.dart';
import 'package:aveditor/services/auto_cut/beat_grid.dart';
import 'package:flutter_test/flutter_test.dart';

const _s = Duration(seconds: 1);
Duration _ms(int ms) => Duration(milliseconds: ms);

AutoCutFootage _video(String id, Duration length, {double? goodAt}) =>
    AutoCutFootage(
      mediaId: id,
      isImage: false,
      start: Duration.zero,
      end: length,
      samples: goodAt == null
          ? const []
          : [
              for (var t = 0.25; t < length.inSeconds; t += 0.5)
                FootageSample(
                  at: _s * t,
                  sharpness: (t - goodAt).abs() < 1.5 ? 1 : 0.2,
                  exposure: 1,
                  cameraMove: (t - goodAt).abs() < 1.5 ? 0 : 0.6,
                  action: 0.2,
                  sceneBreak: false,
                ),
            ],
    );

AutoCutFootage _photo(String id) => AutoCutFootage(
  mediaId: id,
  isImage: true,
  start: Duration.zero,
  end: _s * 3,
);

/// Decaying hits every [periodMs] over a noise floor, from [fromMs] on.
List<double> _drum({
  required double periodMs,
  required int seconds,
  int fromMs = 0,
}) {
  final noise = math.Random(1);
  final out = List.generate(
    seconds * 100,
    (_) => 0.02 + noise.nextDouble() * .02,
  );
  for (var t = fromMs.toDouble(); t < seconds * 1000 - 200; t += periodMs) {
    for (var i = 0; i < 15; i++) {
      final at = (t / 10).round() + i;
      out[at] = math.max(out[at], math.exp(-i / 5));
    }
  }
  return out;
}

void main() {
  group('BeatGrid', () {
    test('finds the tempo and stays on the beat a minute later', () {
      for (final bpm in [72, 95, 120, 140]) {
        final period = 60000 / bpm;
        final grid = BeatGrid.detect(_drum(periodMs: period, seconds: 90))!;
        // Half or double time still lands on hits.
        final ratio = grid.period.inMicroseconds / 1000 / period;
        final nearest = [
          0.5,
          1,
          2,
        ].reduce((a, b) => (ratio - a).abs() < (ratio - b).abs() ? a : b);
        expect(ratio, closeTo(nearest, 0.002), reason: '$bpm bpm');
        if (nearest < 1) continue;
        final late =
            (grid.first + grid.period * 80).inMicroseconds / 1000 / period;
        expect((late - late.round()).abs() * period, lessThan(45));
      }
    });

    test('skips a quiet intro', () {
      final grid = BeatGrid.detect(
        _drum(periodMs: 500, seconds: 90, fromMs: 8000),
      )!;
      expect(grid.first.inMilliseconds, greaterThanOrEqualTo(7900));
    });

    test('starts on the strong beat of the bar', () {
      // Soft hits on every beat, loud ones on beats 3, 7, 11…
      final soft = [
        for (final v in _drum(periodMs: 500, seconds: 60)) v * 0.15,
      ];
      final loud = _drum(periodMs: 2000, seconds: 60, fromMs: 1000);
      final grid = BeatGrid.detect([
        for (var i = 0; i < soft.length; i++) math.max(soft[i], loud[i]),
      ])!;
      expect(grid.period.inMilliseconds, closeTo(500, 2));
      expect(
        (grid.first.inMilliseconds - 1000) % 2000,
        anyOf(lessThan(30), greaterThan(1970)),
      );
    });

    test('noise and short files have no beat', () {
      final r = math.Random(3);
      expect(
        BeatGrid.detect(List.generate(9000, (_) => r.nextDouble())),
        isNull,
      );
      expect(BeatGrid.detect(List.filled(500, 1)), isNull);
    });
  });

  group('planAutoCut', () {
    const beat = Duration(microseconds: 483871); // 124 bpm

    void expectOnBeat(List<AutoCutClip> clips) {
      var at = Duration.zero;
      for (final c in clips) {
        at += c.length;
        final beats = at.inMicroseconds / beat.inMicroseconds;
        expect((beats - beats.round()).abs() * 484, lessThan(1.5));
      }
    }

    test('every cut is on a beat and every file is used in order', () {
      final clips = planAutoCut(
        footage: [_video('a', _s * 20), _photo('b'), _video('c', _s * 9)],
        clipLength: _ms(2400),
        beat: beat,
      );
      expectOnBeat(clips);
      final order = [for (final c in clips) c.mediaId];
      expect(order.toSet().toList(), ['a', 'b', 'c']);
      expect([...order]..sort(), order);
      expect(order.where((id) => id == 'b'), hasLength(1));
    });

    test('uses the good part', () {
      final clips = planAutoCut(
        footage: [
          _video('a', _s * 12, goodAt: 9),
          for (var i = 0; i < 14; i++) _photo('p$i'),
        ],
        clipLength: _ms(2400),
        beat: beat,
      );
      final middle = clips.first.start + clips.first.length ~/ 2;
      expect(middle.inMilliseconds, closeTo(9000, 900));
    });

    test('does not fill up with bad footage', () {
      // Good only around 9 s: nothing from the shaky rest.
      final clips = planAutoCut(
        footage: [_video('a', _s * 30, goodAt: 9)],
        clipLength: _ms(2400),
        beat: beat,
      );
      expect(clips, hasLength(1));
    });

    test('one long video: parts in order, not overlapping, about 30 s', () {
      final clips = planAutoCut(
        footage: [_video('a', _s * 180)],
        clipLength: _ms(2400),
        beat: beat,
      );
      expectOnBeat(clips);
      for (var i = 1; i < clips.length; i++) {
        expect(clips[i].start, greaterThanOrEqualTo(clips[i - 1].end));
      }
      final total = clips.fold(Duration.zero, (t, c) => t + c.length);
      expect(total.inSeconds, inInclusiveRange(24, 36));
    });

    test('clips stay inside the file and are never under a second', () {
      final r = math.Random(5);
      for (var round = 0; round < 300; round++) {
        final files = [
          for (var i = 0; i <= r.nextInt(12); i++)
            r.nextInt(4) == 0
                ? _photo('$i')
                : _video('$i', _ms(1000 + r.nextInt(30000)), goodAt: 3),
        ];
        for (final b in [null, _ms(400 + r.nextInt(510))]) {
          final clips = planAutoCut(
            footage: files,
            clipLength: _ms([1400, 2400, 3200][r.nextInt(3)]),
            beat: b,
            seed: r.nextInt(4),
          );
          expect({for (final c in clips) c.mediaId}, hasLength(files.length));
          for (final c in clips) {
            final file = files.firstWhere((f) => f.mediaId == c.mediaId);
            expect(c.start, greaterThanOrEqualTo(Duration.zero));
            expect(c.length, greaterThanOrEqualTo(_ms(999)));
            if (!file.isImage) {
              expect(c.end, lessThanOrEqualTo(file.end + _ms(1)));
            }
          }
        }
      }
    });

    test('about as long as told before the music was known', () {
      for (final files in [3, 6, 12]) {
        for (final clip in [1900, 2400, 3200, 4000]) {
          Duration total(Duration? beat) => planAutoCut(
            footage: [
              for (var i = 0; i < files; i++) _video('$i', _s * (6 + i % 3)),
            ],
            clipLength: _ms(clip),
            beat: beat,
          ).fold(Duration.zero, (t, c) => t + c.length);
          for (var bpm = 70; bpm <= 170; bpm += 5) {
            expect(
              (total(_s * 60 ~/ bpm) - total(null)).inMilliseconds.abs(),
              lessThan(1500),
              reason: '$files files, $clip ms, $bpm bpm',
            );
          }
        }
      }
    });

    test('a fast theme stays fast with fast music', () {
      final clips = planAutoCut(
        footage: [_video('a', _s * 60)],
        clipLength: _ms(1200),
        beat: beat,
      );
      expectOnBeat(clips);
      expect(clips.first.length, lessThan(_ms(1500)));
    });

    test('many picks shorten the clips', () {
      final clips = planAutoCut(
        footage: [for (var i = 0; i < 40; i++) _video('$i', _s * 10)],
        clipLength: _ms(3200),
        beat: _ms(500),
      );
      final total = clips.fold(Duration.zero, (t, c) => t + c.length);
      expect(total, lessThanOrEqualTo(kAutoCutMaxLength));
    });

    test('another seed picks other parts; seed 0 is repeatable', () {
      List<Duration> starts(int seed) => [
        for (final c in planAutoCut(
          footage: [_video('a', _s * 120), _video('b', _s * 60)],
          clipLength: _ms(2400),
          beat: beat,
          seed: seed,
        ))
          c.start,
      ];
      expect(starts(0), starts(0));
      expect(starts(1), isNot(starts(0)));
      expect(starts(2), isNot(starts(1)));
    });

    group('repeating short footage', () {
      List<AutoCutClip> plan(
        List<AutoCutFootage> footage, {
        Duration? repeatTo,
        Duration? beat = const Duration(microseconds: 483871),
        int seed = 0,
      }) => planAutoCut(
        footage: footage,
        clipLength: _ms(1400),
        beat: beat,
        seed: seed,
        repeatTo: repeatTo,
      );
      Duration total(List<AutoCutClip> clips) =>
          clips.fold(Duration.zero, (t, c) => t + c.length);
      final short = [_video('a', _s * 3), _photo('b'), _video('c', _s * 2)];

      test('fills up on the beat, no moment twice in a row', () {
        for (var seed = 0; seed < 40; seed++) {
          final once = plan(short, seed: seed);
          final clips = plan(short, repeatTo: _s * 15, seed: seed);
          expect(total(once), lessThan(_s * 9));
          // Whole clips only, so it may run over by up to one.
          expect(total(clips).inSeconds, inInclusiveRange(13, 17));
          expectOnBeat(clips);
          expect(
            [for (final c in clips.take(once.length)) (c.mediaId, c.start)],
            [for (final c in once) (c.mediaId, c.start)],
          );
          for (var i = 1; i < clips.length; i++) {
            expect((
              clips[i].mediaId,
              clips[i].start,
            ), isNot((clips[i - 1].mediaId, clips[i - 1].start)));
          }
        }
      });

      test('one moment is shown at most six times', () {
        final clips = plan([_video('a', _ms(1500))], repeatTo: _s * 15);
        expect(clips, hasLength(6));
      });

      test('long footage and no beat', () {
        final long = [_video('a', _s * 120)];
        expect(plan(long, repeatTo: _s * 15), hasLength(plan(long).length));
        expect(
          total(plan(short, repeatTo: _s * 15, beat: null)),
          greaterThanOrEqualTo(_s * 13),
        );
      });
    });

    test('files under a second are left out', () {
      expect(
        planAutoCut(
          footage: [_video('a', _ms(600))],
          clipLength: _ms(2400),
          beat: beat,
        ),
        isEmpty,
      );
    });
  });

  group('ratePairs', () {
    LumaFrame frame(int Function(int x, int y) at) {
      final v = Uint8List(96 * 54);
      for (var y = 0; y < 54; y++) {
        for (var x = 0; x < 96; x++) {
          v[y * 96 + x] = at(x, y);
        }
      }
      return LumaFrame(96, 54, v);
    }

    final r = math.Random(2);
    final texture = List.generate(200 * 200, (_) => 60 + r.nextInt(140));
    int tex(int x, int y) => texture[y * 200 + x];

    test('tells camera shake, blur, darkness and scene changes apart', () {
      final still = frame(tex);
      final moved = frame((x, y) => tex(x + 6, y + 3));
      final blurred = frame((x, y) {
        var sum = 0;
        for (var dy = 0; dy < 4; dy++) {
          for (var dx = 0; dx < 4; dx++) {
            sum += tex(x + dx, y + dy);
          }
        }
        return sum ~/ 16;
      });
      final dark = frame((x, y) => 5);
      final rated = ratePairs([
        (at: 0, a: still, b: still),
        (at: 1, a: still, b: moved),
        (at: 2, a: blurred, b: blurred),
        (at: 3, a: dark, b: dark),
      ]);
      expect(rated[0].cameraMove, 0);
      expect(rated[1].cameraMove, greaterThan(0.7));
      expect(rated[2].sharpness, lessThan(0.5));
      expect(rated[3].exposure, 0);
      expect(rated[3].sceneBreak, isTrue);
      expect(rated[1].sceneBreak, isFalse);
    });
  });
}

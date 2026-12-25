import 'package:aveditor/models/text_fx.dart';
import 'package:aveditor/utils/text_fx_eval.dart';
import 'package:flutter_test/flutter_test.dart';

TextFx _fx(Map<String, dynamic> json) => TextFx.fromJson(json)!;

void main() {
  test('hash matches the dashboard implementation', () {
    // Same numbers are asserted in server/lib/text-fx.test (parity).
    expect(fxHash32(0), 3232319850);
    expect(fxHash32(1), 663891101);
    expect(fxHash32(123456789), 2974685137);
    expect(fxRandom(3, 5, 0, 2), closeTo(0.1721074507, 1e-9));
  });

  test('a too-new engine or an empty fx is ignored', () {
    expect(TextFx.fromJson({'engine': kTextFxEngine + 1, 'hold': {}}), isNull);
    expect(TextFx.fromJson({'engine': 1}), isNull);
    expect(TextFx.fromJson('nope'), isNull);
  });

  test('intro starts hidden and settles, outro ends hidden', () {
    final fx = _fx({
      'intro': {
        'durationMs': 400,
        'unit': 'all',
        'keys': [
          {'t': 0, 'opacity': 0, 'scale': 3},
          {'t': 1, 'ease': 'out'},
        ],
      },
      'outro': {
        'durationMs': 400,
        'unit': 'glyph',
        'radial': 2,
        'keys': [
          {'t': 0},
          {'t': 1, 'opacity': 0, 'r': 1},
        ],
      },
    });
    TextFxFrame at(int ms) => evaluateTextFx(
          fx: fx,
          text: 'Hi',
          elapsedMs: ms,
          spanMs: 3000,
          fontSize: 100,
        );

    final start = at(0);
    expect(start.entrance.glyphs.every((g) => g.opacity == 0), isTrue);
    expect(start.entrance.layerScale, 3);

    final rest = at(1500);
    expect(rest.entrance.glyphs.every((g) => g.opacity == 1), isTrue);
    expect(rest.entrance.layerScale, 1);

    final mid = at(2800);
    expect(mid.entrance.glyphs.first.radial, greaterThan(0));

    final end = at(3000);
    for (final g in end.entrance.glyphs) {
      expect(g.opacity, closeTo(0, 1e-9));
      expect(g.radial, closeTo(200, 1e-6));
    }
  });

  test('rest shows the settled look without particles', () {
    final fx = _fx({
      'intro': {
        'durationMs': 500,
        'keys': [
          {'t': 0, 'opacity': 0},
          {'t': 1},
        ],
      },
      'particles': [
        {'count': 10, 'lifeMs': 800},
      ],
    });
    final rest = evaluateTextFx(
      fx: fx,
      text: 'Hey',
      elapsedMs: 0,
      spanMs: 3000,
      fontSize: 80,
      rest: true,
    );
    expect(rest.entrance.glyphs.every((g) => g.opacity == 1), isTrue);
    expect(rest.front, isEmpty);
  });

  test('intro and outro shrink to fit a short title', () {
    final fx = _fx({
      'intro': {
        'durationMs': 1000,
        'keys': [
          {'t': 0, 'opacity': 0},
          {'t': 1},
        ],
      },
      'outro': {
        'durationMs': 1000,
        'keys': [
          {'t': 0},
          {'t': 1, 'opacity': 0},
        ],
      },
    });
    final timing = TextFxTiming.of(fx, 1000, text: 'x');
    expect(timing.introMs + timing.outroMs, lessThanOrEqualTo(900));
    expect(timing.introMs, timing.outroMs);
  });

  test('glyphs reveal in order with stagger', () {
    final fx = _fx({
      'intro': {
        'durationMs': 1000,
        'overlap': 0,
        'keys': [
          {'t': 0, 'opacity': 0},
          {'t': 1},
        ],
      },
    });
    final f = evaluateTextFx(
      fx: fx,
      text: 'ABCD',
      elapsedMs: 300,
      spanMs: 5000,
      fontSize: 50,
    );
    final ops = f.entrance.glyphs.map((g) => g.opacity).toList();
    expect(ops[0], 1);
    expect(ops[1], closeTo(0.2, 1e-9));
    expect(ops[2], 0);
    expect(ops[3], 0);
  });

  test('units: words and lines', () {
    final words = fxUnitsOf(['a', 'b', ' ', 'c'], FxUnit.word);
    expect(words.units, [0, 0, 0, 1]);
    expect(words.count, 2);
    final lines = fxUnitsOf(['a', '\n', 'b'], FxUnit.line);
    expect(lines.units, [0, 0, 1]);
    expect(lines.count, 2);
  });

  test('a burst is deterministic, travels and dies with its life', () {
    final fx = _fx({
      'particles': [
        {
          'trigger': 'intro',
          'count': 8,
          'speed': [2, 2],
          'lifeMs': [500, 500],
          'colors': ['#FF0000'],
        },
      ],
    });
    TextFxFrame at(int ms) => evaluateTextFx(
          fx: fx,
          text: 'Boom',
          elapsedMs: ms,
          spanMs: 3000,
          fontSize: 100,
        );
    final a = at(250);
    final b = at(250);
    expect(a.front, hasLength(8));
    expect(a.front.first.dx, b.front.first.dx);
    final p = a.front.first;
    // 2 em/s for 0.25 s at 100 px/em.
    expect(
      (p.dx * p.dx + p.dy * p.dy),
      closeTo(50 * 50, 1),
    );
    expect(p.color, 0xFFFF0000);
    // Same numbers as the dashboard evaluator (server/lib/text-fx.ts).
    expect(p.dx, closeTo(-39.457296, 1e-5));
    expect(p.dy, closeTo(30.710288, 1e-5));
    expect(a.front[3].rotation, closeTo(4.628492, 1e-5));
    expect(at(600).front, isEmpty);
  });

  test('hold bursts repeat and stop at the outro', () {
    final fx = _fx({
      'outro': {
        'durationMs': 500,
        'keys': [
          {'t': 0},
          {'t': 1, 'opacity': 0},
        ],
      },
      'particles': [
        {
          'trigger': 'hold',
          'repeatMs': 400,
          'count': 3,
          'lifeMs': [300, 300],
        },
      ],
    });
    expect(fx.animatesWhileHolding, isTrue);
    int countAt(int ms) => evaluateTextFx(
          fx: fx,
          text: 'x',
          elapsedMs: ms,
          spanMs: 3000,
          fontSize: 40,
        ).front.length;
    expect(countAt(100), 3);
    expect(countAt(350), 0);
    expect(countAt(500), 3);
    // Outro starts at 2500: no burst begins after that.
    expect(countAt(2850), 0);
  });

  test('export spans include intro particle tails and image intros', () {
    final fx = _fx({
      'intro': {
        'durationMs': 400,
        'keys': [
          {'t': 0, 'opacity': 0},
          {'t': 1},
        ],
      },
      'particles': [
        {'atMs': 200, 'lifeMs': [300, 900]},
      ],
      'images': [
        {
          'url': 'text_packs/fx/stamp.png',
          'outro': {
            'durationMs': 700,
            'keys': [
              {'t': 0},
              {'t': 1, 'opacity': 0},
            ],
          },
        },
      ],
    });
    final timing = TextFxTiming.of(fx, 4000, text: 'x');
    expect(textFxIntroSpanMs(fx, timing), 1100);
    expect(textFxOutroSpanMs(fx, timing), 700);
    expect(fx.imageUrls, ['text_packs/fx/stamp.png']);
  });
}

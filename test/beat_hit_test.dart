import 'package:aveditor/models/beat_hit.dart';
import 'package:aveditor/models/text_overlay.dart';
import 'package:flutter_test/flutter_test.dart';

/// Like the server's (lib/beat-hits.ts), with fewer poses.
final _zoom = BeatMotionShape.tryParse({
  'kind': 'zoom',
  'frames': [
    [0, 1, 0, 0, 0],
    [50, 1.1, 0, 0, 0],
    [380, 1, 0, 0, 0],
  ],
})!;
final _flash = BeatMotionShape.tryParse({
  'kind': 'flash',
  'frames': [
    [0, 1, 0, 0, 0.8],
    [300, 1, 0, 0, 0],
  ],
})!;
final _shake = BeatMotionShape.tryParse({
  'kind': 'shake',
  'frames': [
    [0, 1.06, 0, 0.015, 0],
    [25, 1.056, 0.02, -0.01, 0],
    [70, 1.05, -0.02, 0.014, 0],
    [420, 1, 0, 0, 0],
  ],
})!;

BeatHit _hit(int ms, BeatMotionShape motion, [double strength = 1]) => BeatHit(
  at: Duration(milliseconds: ms),
  motion: motion,
  strength: strength,
);

void main() {
  test('still before and after a hit', () {
    for (final kind in [_zoom, _flash, _shake]) {
      final hits = [_hit(1000, kind)];
      final over = const Duration(seconds: 1) + kind.length;
      expect(
        BeatPose.at(hits, const Duration(milliseconds: 999)).isStill,
        true,
      );
      expect(BeatPose.at(hits, over).isStill, true);
      final during = BeatPose.at(hits, const Duration(milliseconds: 1030));
      expect(during.isStill, false, reason: kind.kind);
    }
  });

  test('the picture always covers the frame', () {
    final mixes = [
      [_hit(0, _shake, 2)],
      [_hit(0, _shake, 2), _hit(60, _shake, 2)],
      [_hit(0, _zoom), _hit(100, _shake, 0.6)],
    ];
    for (final hits in mixes) {
      for (var ms = 0; ms < 600; ms++) {
        final pose = BeatPose.at(hits, Duration(milliseconds: ms));
        final spare = (pose.scale - 1) / 2;
        expect(pose.dx.abs(), lessThanOrEqualTo(spare), reason: '$ms ms');
        expect(pose.dy.abs(), lessThanOrEqualTo(spare), reason: '$ms ms');
        expect(pose.white, inInclusiveRange(0, 1));
      }
    }
  });

  test(
    'the exporters get the same poses, in time order, still at both ends',
    () {
      final hits = [_hit(1500, _shake), _hit(500, _zoom), _hit(600, _flash)];
      final track = beatPoseTrack(hits);
      expect(track.length % 5, 0);
      final rows = [
        for (var i = 0; i < track.length; i += 5) track.sublist(i, i + 5),
      ];
      for (var i = 1; i < rows.length; i++) {
        expect(rows[i][0], greaterThan(rows[i - 1][0]));
      }
      expect(rows.first.sublist(1), [1, 0, 0, 0]);
      expect(rows.last.sublist(1), [1, 0, 0, 0]);
      // Two that overlap are one stretch, the later one another.
      final gaps = [
        for (var i = 1; i < rows.length; i++)
          if (rows[i][0] - rows[i - 1][0] > 20) rows[i - 1],
      ];
      expect(gaps.single.first, closeTo(900, 0.01));
      expect(beatPoseTrack(const []), isEmpty);
    },
  );

  test('a timeline bar keeps its hits and hides those outside of it', () {
    final bar = TextOverlay(
      id: 'hits',
      text: '',
      kind: OverlayKind.effect,
      start: const Duration(seconds: 1),
      end: const Duration(seconds: 3),
      beatHits: [_hit(500, _zoom), _hit(2000, _flash, 0.6), _hit(3000, _shake)],
    );
    final read = TextOverlay.fromJson(bar.toJson());
    expect(read.isBeatHits, true);
    expect(read.beatHits.length, 3);
    final shown = beatHitsIn([read]);
    expect(shown.single.at, const Duration(seconds: 2));
    expect(shown.single.motion.kind, 'flash');
    expect(
      BeatPose.at(shown, const Duration(milliseconds: 2150)).white,
      closeTo(0.24, 1e-9),
    );
    expect(shown.single.strength, 0.6);
  });

  test('a shift larger than the picture is closer is stopped', () {
    final slide = BeatMotionShape.tryParse({
      'kind': 'slide',
      'frames': [
        [0, 1.1, 0.4, -0.4, 0],
        [100, 1, 0, 0, 0],
      ],
    })!;
    final pose = BeatPose.at([_hit(0, slide)], Duration.zero);
    expect(pose.dx, closeTo(0.05, 1e-9));
    expect(pose.dy, closeTo(-0.05, 1e-9));
  });

  test('skips what it cannot use', () {
    Object? shape(List<Object> frames) =>
        BeatMotionShape.tryParse({'kind': 'x', 'frames': frames});
    expect(shape([]), isNull);
    expect(
      shape([
        [0, 1, 0, 0],
        [100, 1, 0, 0],
      ]),
      isNull,
    );
    expect(
      shape([
        [0, 1, 0, 0, 0],
        [0, 1, 0, 0, 0],
      ]),
      isNull,
    );
    final marks = BeatHitMark.parseList([
      {'atMs': 100, 'kind': 'zoom', 'strength': 1},
      {'atMs': -1, 'kind': 'zoom', 'strength': 1},
      {'atMs': 100, 'kind': 'flash', 'strength': 9},
    ]);
    expect(marks.single.kind, 'zoom');
    expect(BeatHitMark.parseList(null), isEmpty);
  });
}

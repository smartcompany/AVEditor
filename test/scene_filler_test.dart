import 'package:aveditor/models/auto_cut_timeline.dart';
import 'package:aveditor/services/auto_cut/auto_cut_plan.dart';
import 'package:aveditor/services/auto_cut/scene_filler.dart';
import 'package:flutter_test/flutter_test.dart';

const _s = Duration(seconds: 1);

AutoCutFootage _video(String id, Duration length) =>
    AutoCutFootage(mediaId: id, isImage: false, start: _s, end: _s + length);

AutoCutFootage _photo(String id) => AutoCutFootage(
  mediaId: id,
  isImage: true,
  start: Duration.zero,
  end: _s * 3,
);

/// 2 2 1 1 1 1 2 2 = 12 s.
final _scenes = [
  for (final s in [2, 2, 1, 1, 1, 1, 2, 2]) _s * s,
];

Duration _shown(FilledScene part) => part.clip.length * (1 / part.speed);

bool _overlap(AutoCutClip a, AutoCutClip b) =>
    a.mediaId == b.mediaId && a.start < b.end && b.start < a.end;

void main() {
  test('the cuts stay where they were put, whatever is picked', () {
    for (final footage in [
      [_video('a', _s * 120)],
      [_video('a', _s * 5)],
      [_video('a', _s * 1.2)],
      [_photo('p')],
      [_video('a', _s * 1.5), _photo('p'), _video('b', _s * 40)],
    ]) {
      for (final seed in [0, 1, 2]) {
        final filled = fillScenes(
          footage: footage,
          scenes: _scenes,
          seed: seed,
        );
        var at = Duration.zero;
        final cuts = {
          for (final part in filled) (at += _shown(part)).inMilliseconds,
        };
        var cut = Duration.zero;
        for (final scene in _scenes) {
          cut += scene;
          expect(cuts.any((c) => (c - cut.inMilliseconds).abs() <= 12), isTrue);
        }
        for (final part in filled) {
          final file = footage.firstWhere(
            (f) => f.mediaId == part.clip.mediaId,
          );
          if (file.isImage) continue;
          expect(part.clip.start, greaterThanOrEqualTo(file.start));
          expect(part.clip.end, lessThanOrEqualTo(file.end));
          expect(part.speed, inInclusiveRange(0.5, 1));
        }
      }
    }
  });

  test('a long video: parts in time order, none twice', () {
    final clips = [
      for (final part in fillScenes(
        footage: [_video('a', _s * 60)],
        scenes: _scenes,
      ))
        part.clip,
    ];
    expect(clips, hasLength(8));
    for (var i = 1; i < clips.length; i++) {
      expect(clips[i].start, greaterThan(clips[i - 1].end));
    }
    // All of it is looked at, not only the beginning.
    expect(clips.last.end, greaterThan(_s * 35));
  });

  test('short footage is shown again, never the same moment in a row', () {
    final filled = fillScenes(footage: [_video('a', _s * 6)], scenes: _scenes);
    expect(filled, hasLength(8));
    for (var i = 1; i < filled.length; i++) {
      expect(filled[i].clip.start, isNot(filled[i - 1].clip.start));
    }
  });

  test('every file is shown, in pick order; the edit starts over for more', () {
    final footage = [
      for (var i = 0; i < 12; i++)
        i.isEven ? _photo('$i') : _video('$i', _s * 4),
    ];
    final filled = fillScenes(footage: footage, scenes: _scenes);
    expect(filled.map((p) => p.clip.mediaId), [
      for (var i = 0; i < 12; i++) '$i',
    ]);
    expect(filled[8].scene, 0);
    // Too many even for the longest video: some from all over.
    final many = fillScenes(
      footage: [for (var i = 0; i < 200; i++) _photo('$i')],
      scenes: _scenes,
    );
    final total = many.fold(Duration.zero, (sum, p) => sum + _shown(p));
    expect(total, lessThanOrEqualTo(kAutoCutMaxLength));
    expect(int.parse(many.last.clip.mediaId), greaterThan(180));
  });

  test('moments the AI picked come first, then others', () {
    final picked = [
      AutoCutClip(mediaId: 'a', start: _s * 20, end: _s * 22),
      AutoCutClip(mediaId: 'b', start: _s * 3, end: _s * 5),
      AutoCutClip(mediaId: 'a', start: _s * 5, end: _s * 8),
    ];
    final filled = fillScenes(
      footage: [_video('a', _s * 30), _video('b', _s * 10)],
      scenes: _scenes,
      picked: picked,
    );
    expect(filled, hasLength(8));
    expect(filled.take(3).map((p) => p.clip.mediaId), ['a', 'b', 'a']);
    expect(filled[0].clip.start, _s * 20);
    // Three seconds in a scene of one: the middle.
    expect((filled[2].clip.start, filled[2].clip.end), (_s * 6, _s * 7));
    for (final (i, part) in filled.indexed) {
      for (final other in filled.skip(i + 1)) {
        expect(_overlap(part.clip, other.clip), isFalse);
      }
    }
  });

  test('reads the edit the server sends', () {
    Map<String, Object?> json() => {
      'music': {'id': 'mixkit-836', 'title': 'M', 'artist': 'A', 'startMs': 12},
      'scenes': [
        {'ms': 2000, 'transitionId': 'flash', 'transitionMs': 400},
        {'ms': 1000},
      ],
      'effects': [
        {'effectId': 'confetti', 'startMs': 500, 'endMs': 2500},
        {'effectId': 'later version'},
      ],
      'hits': [
        {'atMs': 1500, 'kind': 'shake', 'strength': 1.5},
        {'atMs': 1500, 'kind': 'shake', 'strength': 9},
      ],
    };
    final timeline = AutoCutTimeline.tryParse(json())!;
    expect(timeline.length, _s * 3);
    expect(timeline.music.id, 'mixkit-836');
    expect(timeline.scenes.first.transitionId, 'flash');
    expect(timeline.scenes.last.transitionId, isNull);
    expect(timeline.effects.single.effectId, 'confetti');
    expect(timeline.hits.single.at, const Duration(milliseconds: 1500));
    expect(AutoCutTimeline.tryParse(json()..remove('hits'))!.hits, isEmpty);
    expect(AutoCutTimeline.tryParse(null), isNull);
    expect(AutoCutTimeline.tryParse(json()..remove('music')), isNull);
    expect(AutoCutTimeline.tryParse(json()..['scenes'] = <Object>[]), isNull);
  });
}

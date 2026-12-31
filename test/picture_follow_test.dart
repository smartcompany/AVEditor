import 'package:aveditor/models/beat_hit.dart';
import 'package:aveditor/models/clip_segment.dart';
import 'package:aveditor/models/project_music.dart';
import 'package:aveditor/models/text_overlay.dart';
import 'package:aveditor/utils/clip_segment_ops.dart';
import 'package:aveditor/utils/picture_follow.dart';
import 'package:flutter_test/flutter_test.dart';

Duration ms(int v) => Duration(milliseconds: v);

ClipSegment clip(String id, int length, {double speed = 1}) => ClipSegment(
  id: id,
  mediaId: id,
  start: ms(1000),
  end: ms(1000 + length),
  speed: speed,
);

TextOverlay text(String id, int start, int end, {int lane = 0}) =>
    TextOverlay(id: id, text: id, start: ms(start), end: ms(end), lane: lane);

ProjectMusic sound(String file, int start, int length, {String? reads}) =>
    ProjectMusic(
      id: file,
      title: file,
      fileName: file,
      timelineStart: ms(start),
      clipDuration: ms(length),
      narratedOverlayId: reads,
      lane: file.startsWith('song') ? 1 : 0,
    );

final _motion = BeatMotionShape.tryParse({
  'kind': 'kick',
  'frames': [
    [0, 1.2, 0, 0, 0],
    [300, 1, 0, 0, 0],
  ],
})!;

Map<String, (int, int)> spans(PictureCompanions c) => {
  for (final o in c.overlays)
    o.id: (o.start.inMilliseconds, o.end.inMilliseconds),
  for (final m in c.tracks)
    m.id: (m.timelineStart.inMilliseconds, m.timelineEnd.inMilliseconds),
};

void main() {
  final a = clip('a', 4000), b = clip('b', 3000), c = clip('c', 5000);
  final before = [a, b, c]; // 0–4, 4–7, 7–12
  final overlays = [
    text('ta', 500, 3500),
    text('tb', 4000, 7000),
    text('tc', 7200, 9000),
    text('title', 0, 12000, lane: 1),
  ];
  final tracks = [
    sound('narration_a', 500, 2000, reads: 'ta'),
    sound('narration_b', 4000, 2500, reads: 'tb'),
    sound('narration_c', 7300, 1500, reads: 'tc'),
    sound('recording_c', 10000, 1000),
    sound('song', 0, 12000),
  ];
  Map<String, (int, int)> follow(List<ClipSegment> after) => spans(
    followPicture(
      before: before,
      after: after,
      overlays: overlays,
      tracks: tracks,
    ),
  );
  const same = {
    'ta': (500, 3500),
    'tb': (4000, 7000),
    'tc': (7200, 9000),
    'title': (0, 12000),
    'narration_a': (500, 2500),
    'narration_b': (4000, 6500),
    'narration_c': (7300, 8800),
    'recording_c': (10000, 11000),
    'song': (0, 12000),
  };

  test('a deleted clip takes its text and voice, later ones move up', () {
    expect(follow([a, c]), {
      'ta': (500, 3500),
      'tc': (4200, 6000),
      'title': (0, 9000),
      'narration_a': (500, 2500),
      'narration_c': (4300, 5800),
      'recording_c': (7000, 8000),
      'song': (0, 9000),
    });
  });

  test('nothing changes with the same clips or with none left', () {
    expect(follow([a, b, c]), same);
    expect(follow(const []), same);
  });

  test('a trimmed end pulls later ones up, a longer one pushes them', () {
    final short = follow([a, b.copyWith(end: ms(3000)), c]);
    expect(short['tb'], (4000, 6000));
    expect(short['tc'], (6200, 8000));
    expect(short['narration_c'], (6300, 7800));
    final long = follow([a, b.copyWith(end: ms(5000)), c]);
    expect(long['tb'], (4000, 7000));
    expect(long['tc'], (8200, 10000));
  });

  test('a trimmed start keeps texts on their picture', () {
    final cut = follow([a.copyWith(start: ms(2000)), b, c]);
    expect(cut['ta'], (0, 2500));
    expect(cut['narration_a'], (0, 2000));
    expect(cut['tb'], (3000, 6000));
    // All but a blink of it is gone.
    final gone = follow([a.copyWith(start: ms(4200)), b, c]);
    expect(gone.containsKey('ta'), isFalse);
    expect(gone.containsKey('narration_a'), isFalse);
    // More of the start shows: the text stays on its frame.
    expect(follow([a.copyWith(start: ms(500)), b, c])['ta'], (1000, 4000));
  });

  test('a trim counts in the speed of the clip', () {
    final fast = clip('a', 8000, speed: 2);
    final moved = spans(
      followPicture(
        before: [fast, b],
        after: [
          fast.copyWith(start: ms(3000)),
          b,
        ],
        overlays: [text('t', 2000, 4000), text('u', 4500, 6000)],
        tracks: const [],
      ),
    );
    expect(moved, {'t': (1000, 3000), 'u': (3500, 5000)});
  });

  test('a new order takes texts along, a title over all stays', () {
    expect(follow([c, a, b]), {
      'tc': (200, 2000),
      'ta': (5500, 8500),
      'tb': (9000, 12000),
      'title': (0, 12000),
      'narration_c': (300, 1800),
      'recording_c': (3000, 4000),
      'narration_a': (5500, 7500),
      'narration_b': (9000, 11500),
      'song': (0, 12000),
    });
  });

  test('music ends with a shorter picture, unless it was longer before', () {
    ProjectMusic piece(String id, int start, int length, {int fade = 0}) =>
        ProjectMusic(
          id: id,
          title: id,
          fileName: 'song',
          timelineStart: ms(start),
          clipDuration: ms(length),
          fadeOut: ms(fade),
        );
    List<(String, int, int)> fit(List<ProjectMusic> tracks, int after) => [
      for (final m in fitMusicToPicture(
        tracks,
        before: ms(12000),
        after: ms(after),
      ))
        (m.id, m.timelineEnd.inMilliseconds, m.fadeOut.inMilliseconds),
    ];
    final looped = [piece('1', 0, 8000), piece('2', 8000, 4000, fade: 1500)];
    expect(fit(looped, 10000), [('1', 8000, 0), ('2', 10000, 1500)]);
    // The repeat is not needed any more: the first one fades instead.
    expect(fit(looped, 8000), [('1', 8000, 1500)]);
    expect(fit(looped, 5000), [('1', 5000, 1500)]);
    expect(fit(looped, 14000), [('1', 8000, 0), ('2', 12000, 1500)]);
    expect(fit([piece('long', 0, 15000)], 9000), [('long', 15000, 0)]);
    expect(fit([piece('short', 0, 5000)], 9000), [('short', 5000, 0)]);
  });

  test('the user is asked about what goes with a deleted clip', () {
    TextOverlay ai(TextOverlay o) => o.copyWith(madeByAi: true);
    final sticker = TextOverlay(
      id: 's',
      text: '',
      kind: OverlayKind.sticker,
      start: ms(7000),
      end: ms(9000),
    );
    GoneKind? told(List<TextOverlay> texts, List<ProjectMusic> sounds) =>
        goneKind(
          (overlays: texts, tracks: sounds),
          followPicture(
            before: before,
            after: [a, c],
            overlays: texts,
            tracks: sounds,
          ),
        );
    final [ta, tb, tc, title] = overlays;
    final voice = tracks[1];
    final song = tracks.last;
    expect(told([ta, title], [tracks.first, song]), isNull);
    expect(told([ai(tb)], [song]), GoneKind.captions);
    expect(told([ai(tb), ta], [voice]), GoneKind.captionsVoice);
    expect(told([ai(tb), tc], const []), GoneKind.captions);
    expect(told([tb], [voice]), GoneKind.textsVoice);
    expect(told([ta, tc, title], tracks), GoneKind.voice);
    expect(told([sticker], const []), isNull);
    expect(TextOverlay.fromJson(ai(tb).toJson()).madeByAi, isTrue);
    expect(TextOverlay.fromJson(tb.toJson()).madeByAi, isFalse);
    expect(ai(tb).duplicate().madeByAi, isTrue);
  });

  test('beat hits stay with the music', () {
    final hits = TextOverlay(
      id: 'hits',
      text: '',
      kind: OverlayKind.effect,
      start: ms(0),
      end: ms(12000),
      beatHits: [BeatHit(at: ms(5000), motion: _motion, strength: 1)],
    );
    final moved = followPicture(
      before: before,
      after: [a, c],
      overlays: [hits],
      tracks: const [],
    );
    expect(spans(moved), {'hits': (0, 12000)});
  });

  test('voices share a lane only while they do not meet', () {
    final moved = followPicture(
      before: before,
      after: [
        a.copyWith(end: ms(2500)),
        b,
        c,
      ],
      overlays: overlays,
      tracks: tracks,
    );
    for (final x in moved.tracks) {
      for (final y in moved.tracks) {
        if (x.id == y.id || x.lane != y.lane) continue;
        expect(musicRangesOverlap(x, y), isFalse, reason: '${x.id} ${y.id}');
      }
    }
  });

  test('voices go with a clip that changed speed or was copied', () {
    ProjectMusic voice(List<ProjectMusic> all, String id) =>
        all.firstWhere((m) => m.id == id);
    final slow = changeClipSpeed(before, overlays, segmentId: 'a', speed: 0.5);
    final moved = voicesFollowing(
      tracks,
      before: overlays,
      after: slow.overlays,
      move: (v) => retimedForSpeed(v.timelineStart, ms(0), ms(4000), ms(8000)),
    );
    expect(voice(moved, 'narration_a').timelineStart, ms(1000));
    expect(voice(moved, 'narration_c').timelineStart, ms(11300));
    expect(voice(moved, 'recording_c').timelineStart, ms(14000));
    expect(voice(moved, 'song').timelineStart, ms(0));
  });
}

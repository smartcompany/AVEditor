import 'package:aveditor/models/canvas_ratio.dart';
import 'package:aveditor/models/applied_transition.dart';
import 'package:aveditor/models/auto_cut_theme.dart';
import 'package:aveditor/models/clip_segment.dart';
import 'package:aveditor/models/media_asset.dart';
import 'package:aveditor/models/project_music.dart';
import 'package:aveditor/models/text_overlay.dart';
import 'package:aveditor/models/video_project.dart';
import 'package:aveditor/services/all_in_one/all_in_one_footage.dart';
import 'package:aveditor/services/all_in_one/all_in_one_layout.dart';
import 'package:aveditor/services/all_in_one/all_in_one_plan.dart';
import 'package:aveditor/services/all_in_one/all_in_one_service.dart';
import 'package:aveditor/services/all_in_one/all_in_one_texts.dart';
import 'package:aveditor/services/auto_caption_service.dart';
import 'package:aveditor/services/auto_cut/ai_cut_footage.dart';
import 'package:aveditor/services/auto_cut/ai_cut_service.dart'
    show AiTextPlace;
import 'package:aveditor/services/scene_clip_service.dart';
import 'package:aveditor/utils/caption_range.dart';
import 'package:aveditor/widgets/overlay_fonts.dart';
import 'package:flutter/painting.dart';
import 'package:flutter_test/flutter_test.dart';

const _s = Duration(seconds: 1);
Duration _at(double seconds) => _s * seconds;

ClipSegment _clip(
  String id,
  double seconds, {
  double from = 0,
  double speed = 1,
  double volume = 1,
  String? transition,
}) => ClipSegment(
  id: id,
  mediaId: id.startsWith('p')
      ? 'photo'
      : id == 'ending'
      ? 'ending'
      : 'video',
  start: _at(from),
  end: _at(from + seconds * speed),
  speed: speed,
  volume: volume,
  transition: transition == null
      ? null
      : AppliedTransition(id: transition, version: 1, duration: _at(0.5)),
);

VideoProject _project(
  List<ClipSegment> segments, {
  List<TextOverlay>? overlays,
  List<ProjectMusic>? music,
  Set<String>? made,
}) => VideoProject(
  id: 'x',
  sourcePath: '/tmp/x/media/v.mp4',
  duration: segments.fold(Duration.zero, (sum, s) => sum + s.duration),
  mediaAssets: [
    MediaAsset(
      id: 'video',
      fileName: 'media/v.mp4',
      kind: MediaAssetKind.video,
      duration: _s * 7200,
    ),
    MediaAsset(
      id: 'photo',
      fileName: 'media/p.jpg',
      kind: MediaAssetKind.image,
      duration: _s * 3,
    ),
    MediaAsset(
      id: 'ending',
      fileName: 'media/e.mp4',
      kind: MediaAssetKind.video,
      duration: _s * 2,
      isEnding: true,
    ),
  ],
  segments: segments,
  overlays: overlays,
  musicTracks: music,
  allInOneIds: made,
);

List<SentClip> _sent(VideoProject project) => sentClips(
  project,
  closeUpPieces(allInOneFootage(project), stretches: const [], moments: null),
);

AllInOneShot _shot(
  int clip,
  double start,
  double end, {
  bool scene = false,
  String? transition,
}) => AllInOneShot(
  clip: clip,
  start: _at(start),
  end: _at(end),
  newScene: scene,
  transition: transition,
);

CaptionCue _cue(double start, double end, [String text = 'a']) =>
    CaptionCue(start: _at(start), end: _at(end), text: text);

Duration _total(Iterable<AiCutPiece> pieces) =>
    pieces.fold(Duration.zero, (sum, piece) => sum + piece.length);

void main() {
  group('what the AI gets', () {
    test('short footage whole, in place, without the ending', () {
      final sent = _sent(
        _project([
          _clip('a', 30, from: 5, speed: 2),
          _clip('p', 3),
          _clip('ending', 2),
        ]),
      );
      expect(sent.map((c) => c.from.id), ['a', 'p']);
      expect(sent.last.range, CaptionRange(_s * 30, _s * 34));
      final part = sent.first.part(_s * 10, _s * 20);
      expect((part.start, part.end, part.speed), (_s * 25, _s * 45, 2));
      expect(part.duration, _s * 10);
    });

    test('an hour is looked over from start to end, 90 pictures', () {
      final project = _project([_clip('a', 3600)]);
      final stretches = overviewStretches(allInOneFootage(project));
      expect(stretches, hasLength(90));
      expect(stretches.first.start, lessThan(_s * 40));
      expect(stretches.last.end, greaterThan(_s * 3560));
      expect(stretches.every((p) => p.length == _s * 10), isTrue);
      final clips = overviewClips(project, stretches);
      expect(clips.map((c) => c.duration).toSet(), {
        SceneClipService.frameSpacing,
      });
      final samples = SceneClipService.samples(projectOf(project, clips));
      expect(samples, hasLength(90));
      expect(
        (samples[45].sourceTime -
                (stretches[45].start + stretches[45].length ~/ 2))
            .abs(),
        lessThanOrEqualTo(_s),
      );
    });

    test('the chosen moments, then others, in three minutes', () {
      final footage = allInOneFootage(
        _project([_clip('a', 3000), _clip('p', 3), _clip('b', 600)]),
      );
      final stretches = overviewStretches(footage);
      final wanted = wantedStretches(stretches, videoRoom(footage));
      expect(wanted, 17);
      final few = closeUpPieces(
        footage,
        stretches: stretches,
        moments: [stretches.length - 1, 3, 4, 999, -1],
      );
      expect(_total(few), lessThanOrEqualTo(_s * 180));
      expect(_total(few), greaterThan(_s * 165));
      expect(few.any((p) => p.start <= stretches[3].start), isTrue);
      expect(few.last.end, stretches.last.end);
      expect(few.where((p) => p.file.isImage), hasLength(1));
      // In the order of the timeline.
      expect(few.map((p) => p.file.mediaId).toSet().toList(), ['a', 'p', 'b']);
    });

    test('neighbours become one part', () {
      final footage = allInOneFootage(_project([_clip('a', 600)]));
      final stretches = overviewStretches(footage);
      final pieces = closeUpPieces(
        footage,
        stretches: stretches,
        moments: [for (var i = 10; i < 28; i++) i],
      );
      expect(pieces, hasLength(1));
      expect(pieces.single.length, _s * 180);
    });

    test('many short clips each have a picture', () {
      final footage = allInOneFootage(
        _project([for (var i = 0; i < 80; i++) _clip('v$i', 3)]),
      );
      expect(overviewStretches(footage), hasLength(80));
      final more = allInOneFootage(
        _project([for (var i = 0; i < 200; i++) _clip('v$i', 1.5)]),
      );
      expect(overviewStretches(more), hasLength(90));
    });
  });

  group('the finished cut', () {
    final project = _project([
      _clip('a', 20, transition: 'mine'),
      _clip('b', 20),
      _clip('ending', 2),
    ]);
    final shots = placeShots([
      _shot(0, 2, 8),
      _shot(0, 12, 20),
      _shot(1, 20, 26, scene: true),
      _shot(1, 30, 34, scene: true),
      _shot(7, 1, 3),
    ], _sent(project));

    test('shots follow each other', () {
      expect(shots.map((s) => s.at), [Duration.zero, _s * 6, _s * 14, _s * 20]);
      expect(shots.last.segment.start, _s * 10);
      expect(shots.last.end, _s * 24);
    });

    test('speech moves along, half-cut words go', () {
      final heard = placeSpeech([
        _cue(1, 3), // half of it left
        _cue(7.5, 11), // only its first word
        _cue(18, 22), // over two shots
        _cue(27, 29), // cut away
      ], shots);
      expect(heard.map((c) => (c.start, c.end)), [
        (Duration.zero, _s),
        (_s * 12, _s * 16),
      ]);
    });

    test('captions keep out of speech and wait for the voice', () {
      final talk = [CaptionRange(_s * 6, _s * 9)];
      final captions = [
        _cue(2, 5),
        _cue(4, 7),
        _cue(13.5, 15),
        _cue(20, 23),
        _cue(28, 29),
      ];
      final plain = placeCaptions(
        captions,
        shots: shots,
        talk: talk,
        total: _s * 24,
      );
      expect(plain.keys, isNot(contains(4)));
      for (final range in plain.values) {
        expect(range.start < talk.first.end && range.end > _s * 6, isFalse);
      }
      final read = placeCaptions(
        captions,
        shots: shots,
        talk: talk,
        total: _s * 24,
        spoken: (_) => _at(3.5),
      );
      // The second has no room before the talk and is too late after it.
      expect(read.keys, [0, 2, 3]);
      expect(read[0]!.length, greaterThanOrEqualTo(_at(3.5)));
      // The title has the screen to itself for a moment.
      final later = placeCaptions(
        captions,
        shots: shots,
        talk: const [],
        from: _at(1.5),
        total: _s * 24,
      );
      expect(later[0]!.start, _at(1.5));
      expect(read[2]!.start, greaterThan(_s * 9));
      expect(read[3]!.start, greaterThanOrEqualTo(read[2]!.end));
    });

    test('transitions: the own one stays, new scenes take turns', () {
      final segments = finishedSegments(
        shots,
        speech: [_cue(7, 9)],
        transitions: [
          AppliedTransition(id: 'one', version: 1, duration: _s),
          AppliedTransition(id: 'two', version: 1, duration: _s),
        ],
        music: true,
        narration: true,
      );
      expect(segments.map((s) => s.transition?.id), [
        null,
        'mine',
        'one',
        null,
      ]);
      final chosen = finishedSegments(
        placeShots([
          _shot(0, 0, 3),
          _shot(0, 3, 6, scene: true, transition: 'two'),
          // One the app cannot use: the next in turn.
          _shot(0, 6, 9, scene: true, transition: 'gone'),
        ], _sent(_project([_clip('a', 9)]))),
        speech: const [],
        transitions: [
          AppliedTransition(id: 'one', version: 1, duration: _s),
          AppliedTransition(id: 'two', version: 1, duration: _s),
        ],
        music: true,
        narration: false,
      );
      expect(chosen.map((s) => s.transition?.id), ['two', 'one', null]);
      // Only where somebody speaks the clip is heard.
      expect(segments.map((s) => s.volume), [0, 1, 0, 0]);
      final quiet = finishedSegments(
        shots,
        speech: const [],
        transitions: const [],
        music: false,
        narration: true,
      );
      expect(quiet.map((s) => s.volume).toSet(), {0.3});
    });

    test('an effect stays over what is left under it', () {
      CaptionRange? place(double start, double end) =>
          placeStretch(_at(start), _at(end), shots);
      expect(place(3, 6), CaptionRange(_s, _s * 4));
      // Over a part that was cut away.
      expect(place(6, 14), CaptionRange(_s * 4, _s * 8));
      expect(place(0, 5), CaptionRange(Duration.zero, _s * 3));
      expect(place(33, 39), CaptionRange(_s * 23, _s * 24));
      expect(place(8.5, 11), isNull);
    });

    test("the user's things move with the cut", () {
      final mover = TimelineMover(project, shots, tail: {2: _s * 24});
      expect(
        mover.move(Duration.zero, _s * 42),
        CaptionRange(Duration.zero, _s * 26),
      );
      expect(mover.move(_s * 13, _s * 16), CaptionRange(_s * 7, _s * 10));
      expect(mover.move(_s * 9, _s * 11), isNull);
      expect(mover.move(_s * 40, _s * 42), CaptionRange(_s * 24, _s * 26));
      final song = mover.music(
        ProjectMusic(title: 's', fileName: 's.mp3', clipDuration: _s * 42),
      );
      expect(song!.clipDuration, _s * 26);
    });
  });

  test('a short song starts again', () {
    final parts = loopMusic(
      ProjectMusic(title: 's', fileName: 's.mp3', fileDuration: _s * 50),
      _s * 120,
      from: _s * 10,
      volume: 0.5,
      fadeOut: _s,
    );
    expect(parts.map((m) => m.timelineStart), [
      Duration.zero,
      _s * 40,
      _s * 90,
    ]);
    expect(parts.last.timelineEnd, _s * 120);
    expect(parts.map((m) => m.fadeOut), [Duration.zero, Duration.zero, _s]);
    expect(parts.map((m) => m.id).toSet(), hasLength(3));
  });

  test('texts: captions never lie on a title that stays', () {
    final texts = AllInOneTexts(
      fontId: null,
      frameHeight: 1920,
      total: _s * 30,
    );
    final title = texts.title('제주 여행', pack: null, stays: true);
    expect(title.end, _s * 30);
    expect(texts.title('제주', pack: null, stays: false).end, _s * 5);
    double top(TextOverlay t) => t.offset.dy - t.boxHeight / 1920;
    double bottom(TextOverlay t) => t.offset.dy + t.boxHeight / 1920;
    TextOverlay line(AiTextPlace place) => texts
        .captions(
          [('바다가 보여요', CaptionRange(_s, _s * 3))],
          place: place,
          title: title,
        )
        .single;
    expect(top(line(AiTextPlace.top)), greaterThan(bottom(title)));
    expect(line(AiTextPlace.center).offset.dy, 0);
    expect(bottom(line(AiTextPlace.bottom)), closeTo(0.84, 0.01));
    final last = texts.closing(
      '바람도 음악도 좋았던 해적선의 밤',
      CaptionRange(_s * 30, _s * 34),
    );
    expect((last.start, last.end, last.offset.dy), (_s * 30, _s * 34, 0));
    expect(last.boxWidth, lessThan(1080 * 0.9));
    final word = texts.soundWord('철썩', at: _s * 29, onLeft: true, pack: null);
    expect(word.offset.dx, lessThan(0));
    expect(word.end, _s * 30);
    expect((word.animationId, word.animationDurationMs), ('pop', null));

    // With a look of its own; an unknown movement or font is left out.
    final json = {
      'pack': 'effect_retro',
      // The others are downloaded.
      'font': OverlayFonts.defaultId,
      'animation': 'impact',
      'animationMs': 450,
      'size': 1.3,
      'y': -0.2,
      'tilt': 0.06,
    };
    final loud = texts.soundWord(
      '쾅',
      at: _s,
      onLeft: true,
      pack: null,
      look: SoundWordLook.tryParse(json),
    );
    expect(
      (loud.fontFamily, loud.animationId, loud.animationDurationMs),
      (OverlayFonts.defaultId, 'impact', 450),
    );
    expect((loud.offset.dy, loud.rotation), (-0.2, -0.06));
    expect(loud.fontSize, greaterThan(word.fontSize));
    expect(SoundWordLook.tryParse({...json, 'animation': 'spin'}), isNull);
    expect(SoundWordLook.tryParse({...json, 'font': 'jua'})!.fontId, 'jua');
    expect(SoundWordLook.tryParse({...json, 'font': 'x'})!.fontId, isNull);
    expect(SoundWordLook.tryParse(null), isNull);
  });

  test('effects and movements of an answer', () {
    final theme = AutoCutTheme.tryParse({
      'id': 'one',
      'titles': {'en': 'One'},
      'emoji': 'x',
      'colors': ['#000000', '#FFFFFF'],
      'musicGenre': 'happy',
      'clipMs': 2000,
      'transitionIds': <String>[],
      'transitionMs': 300,
      'transitionEvery': 1,
    })!;
    AllInOnePlan read(Map<String, Object> more) => AllInOnePlan.tryParse(
      {
        'theme': 'one',
        'shots': [
          {'clip': 0, 'start': 0, 'end': 9},
        ],
        ...more,
      },
      themes: [theme],
    )!;
    final plan = read({
      'effects': [
        {'effect': 'bokeh', 'start': 1.5, 'end': 4},
        {'effect': 'bokeh', 'start': 4, 'end': 4},
      ],
      'hits': [
        {'kind': 'zoom', 'at': 2, 'strength': 0.6},
        {'kind': 'zoom', 'at': 'x', 'strength': 1},
      ],
    });
    final effect = plan.effects.single;
    expect(
      (effect.effectId, effect.start, effect.end),
      ('bokeh', _at(1.5), _s * 4),
    );
    final hit = plan.hits.single;
    expect((hit.kind, hit.at, hit.strength), ('zoom', _s * 2, 0.6));
    PlannedClosing? closing(Object? json) => read({'closing': ?json}).closing;
    final words = closing({
      'text': '좋은 하루',
      'background': 'bg_motion_blob',
      'transition': 'dissolve',
    })!;
    expect(
      (words.text, words.backgroundId, words.transitionId),
      ('좋은 하루', 'bg_motion_blob', 'dissolve'),
    );
    expect(words.color, isNull);
    expect(
      closing({
        'text': '좋은 하루',
        'background': 'bg_motion_blob',
        'color': '#4A2F33',
      })!.color,
      const Color(0xFF4A2F33),
    );
    expect(closing({'text': ' ', 'background': 'bg_motion_blob'}), isNull);
    expect(closing(null), isNull);
    // A server from before this sends neither.
    final old = read(const {});
    expect([...old.effects, ...old.hits], isEmpty);
  });

  test('what it made is remembered with the project', () {
    final project = _project([_clip('a', 10)]);
    AllInOneEdit(
      themeId: 't',
      assets: [
        MediaAsset(
          id: 'back',
          fileName: 'media/b.jpg',
          kind: MediaAssetKind.image,
        ),
      ],
      segments: [
        _clip('n', 5),
        ClipSegment(id: 'last', mediaId: 'back', start: _s * 0, end: _s * 4),
      ],
      overlays: const [],
      audio: const [],
      look: null,
      madeIds: {'n', 'last', 'back'},
      captionCount: 0,
      hasCaptionList: false,
      missesMusic: false,
      missesVoice: false,
      missesSpeech: false,
      canvas: CanvasRatio.vertical,
    ).applyTo(project);
    expect(project.duration, _s * 9);
    expect(project.canvas, CanvasRatio.vertical);
    final again = VideoProject.fromJson(
      project.toJson(),
      sourcePath: project.sourcePath,
    );
    expect(again.allInOneIds, {'n', 'last', 'back'});
    expect(again.copyWith().allInOneIds, again.allInOneIds);
    // Its closing is not footage for the next run.
    expect(allInOneFootage(again).map((f) => f.mediaId), ['n']);
  });
}

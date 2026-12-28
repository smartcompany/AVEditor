import 'package:aveditor/models/auto_cut_theme.dart';
import 'package:aveditor/models/clip_segment.dart';
import 'package:aveditor/models/text_overlay.dart';
import 'package:aveditor/services/ai_retry_pass.dart';
import 'package:aveditor/services/ai_run_payment.dart';
import 'package:aveditor/services/auto_cut/ai_cut_footage.dart';
import 'package:aveditor/services/auto_cut/ai_cut_service.dart';
import 'package:aveditor/services/auto_cut/ai_cut_texts.dart';
import 'package:aveditor/services/auto_cut/auto_cut_plan.dart';
import 'package:aveditor/services/first_free_run.dart';
import 'package:aveditor/utils/caption_placement.dart';
import 'package:aveditor/utils/platform_helper.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';

const _s = Duration(seconds: 1);

AutoCutFootage _video(String id, Duration length, {Duration from = _s}) =>
    AutoCutFootage(
      mediaId: id,
      isImage: false,
      start: from,
      end: from + length,
    );

AutoCutFootage _photo(String id) => AutoCutFootage(
  mediaId: id,
  isImage: true,
  start: Duration.zero,
  end: _s * 3,
);

List<AiCutPiece> _pieces(List<AutoCutFootage> footage) =>
    aiCutPieces(footage, limit: _s * 180, photoLength: _s * 2);

Duration _total(Iterable<AiCutPiece> pieces) =>
    pieces.fold(Duration.zero, (sum, p) => sum + p.length);

final _theme = AutoCutTheme.tryParse({
  'id': 'food',
  'titles': {'en': 'Food'},
  'emoji': '🍜',
  'colors': ['#000000', '#FFFFFF'],
  'musicGenre': 'cooking',
  'clipMs': 2200,
  'transitionIds': ['slideup'],
  'transitionMs': 600,
  'transitionEvery': 1,
})!;

void main() {
  group('what the AI gets', () {
    test('everything, when it fits', () {
      final pieces = _pieces([_video('a', _s * 40), _photo('p')]);
      expect(pieces.map((p) => p.file.mediaId), ['a', 'p']);
      expect(pieces.first.start, _s);
      expect(_total(pieces), _s * 42);
    });

    test('never more than the limit, however much is picked', () {
      for (final footage in [
        [_video('a', _s * 3600)],
        [for (var i = 0; i < 100; i++) _video('$i', _s * 60)],
        [for (var i = 0; i < 300; i++) _photo('$i')],
        [
          for (var i = 0; i < 80; i++) _photo('p$i'),
          _video('a', _s * 900),
          _video('b', _s * 5),
        ],
      ]) {
        final total = _total(_pieces(footage));
        expect(total, lessThanOrEqualTo(_s * 180));
        expect(total, greaterThan(_s * 170));
      }
    });

    test('short videos whole, long ones from all over', () {
      final pieces = _pieces([_video('long', _s * 1800), _video('b', _s * 6)]);
      expect(pieces.last.length, _s * 6);
      final long = pieces.where((p) => p.file.mediaId == 'long').toList();
      expect(long.length, greaterThan(10));
      expect(long.first.start, lessThan(_s * 120));
      expect(long.last.end, greaterThan(_s * 1680));
      for (var i = 1; i < long.length; i++) {
        expect(long[i].start, greaterThan(long[i - 1].end));
      }
    });
  });

  group('the AI\'s answer', () {
    final pieces = _pieces([
      _video('a', _s * 10),
      _photo('p'),
      _video('b', _s * 8),
    ]);
    AiCutPlan? read(Object? shots, {Object? theme = 'food'}) =>
        AiCutPlan.tryParse(
          {'theme': theme, 'title': ' 라면 ', 'titleAt': 'top', 'shots': shots},
          pieces: pieces,
          themes: [_theme],
        );

    test('times lead back into the files', () {
      final plan = read([
        {'clip': 2, 'start': 14, 'end': 17, 'text': '', 'textAt': 'top'},
        {'clip': 1, 'start': 10, 'end': 12, 'text': '와'},
        {'clip': 0, 'start': 0, 'end': 99},
      ])!;
      expect(plan.title, '라면');
      expect(plan.titleAt, AiTextPlace.top);
      final [b, p, a] = plan.shots;
      // The file's used part starts at 1 s.
      expect((b.clip.mediaId, b.clip.start, b.clip.end), ('b', _s * 3, _s * 6));
      expect(b.text, isNull);
      expect(
        (p.clip.mediaId, p.clip.start, p.clip.end),
        ('p', Duration.zero, _s * 2),
      );
      expect(p.text, '와');
      // Never past the end of the file.
      expect((a.clip.start, a.clip.end), (_s, _s * 11));
    });

    test('nonsense is left out', () {
      expect(read('x'), isNull);
      expect(read([]), isNull);
      expect(
        read([
          {'clip': 9, 'start': 0, 'end': 3},
          4,
        ]),
        isNull,
      );
      expect(
        read([
          {'clip': 0, 'start': 0, 'end': 3},
        ], theme: 'unknown'),
        isNull,
      );
    });
  });

  test('cuts fall on the beat, starts and order stay', () {
    const beat = Duration(milliseconds: 500);
    final fitted = fitToBeat(
      [
        AutoCutClip(mediaId: 'b', start: _s * 4, end: _s * 6.3),
        AutoCutClip(mediaId: 'p', start: Duration.zero, end: _s * 1.8),
        AutoCutClip(mediaId: 'a', start: _s * 2, end: _s * 5.4),
      ],
      footage: [_video('a', _s * 10), _photo('p'), _video('b', _s * 8)],
      clipLength: _s * 2.2,
      beat: beat,
      repeatTo: null,
    );
    expect(fitted.map((c) => c.mediaId), ['b', 'p', 'a']);
    expect(fitted.first.start, _s * 4);
    var at = 0;
    for (final clip in fitted) {
      at += clip.length.inMilliseconds;
      expect(at % 1000, 0);
    }
    expect(at, closeTo(7500, 1000));
  });

  group('a short pick is filled up', () {
    List<AutoCutClip> fill(
      List<AutoCutClip> clips,
      List<AutoCutFootage> footage,
    ) => fitToBeat(
      clips,
      footage: footage,
      clipLength: _s * 2.4,
      beat: const Duration(milliseconds: 500),
      repeatTo: _s * 15,
    );
    Duration total(List<AutoCutClip> clips) =>
        clips.fold(Duration.zero, (sum, c) => sum + c.length);
    final picked = [
      AutoCutClip(mediaId: 'a', start: _s * 9, end: _s * 11),
      AutoCutClip(mediaId: 'a', start: _s * 2, end: _s * 4),
      AutoCutClip(mediaId: 'a', start: _s * 5, end: _s * 7),
    ];

    test('with parts not shown yet, while there are any', () {
      final clips = fill(picked, [_video('a', _s * 60)]);
      expect(total(clips), greaterThanOrEqualTo(_s * 15));
      expect(clips.take(3).map((c) => c.start), picked.map((c) => c.start));
      for (final (i, a) in clips.indexed) {
        for (final b in clips.skip(i + 1)) {
          expect(a.start < b.end && b.start < a.end, isFalse);
        }
      }
    });

    test('then by showing them again', () {
      final clips = fill(picked, [_video('a', _s * 13)]);
      expect(total(clips), greaterThanOrEqualTo(_s * 15));
      expect(total(clips), lessThan(_s * 18));
      expect(clips.take(3).map((c) => c.start), picked.map((c) => c.start));
    });

    test('one long enough stays as it is', () {
      final long = [
        for (var i = 0; i < 6; i++)
          AutoCutClip(mediaId: 'a', start: _s * (i * 5), end: _s * (i * 5 + 3)),
      ];
      expect(fill(long, [_video('a', _s * 60)]), hasLength(6));
    });
  });

  test('texts stay in the frame and out of each other\'s way', () {
    AiCutShot shot(int seconds, String? text, AiTextPlace at) => AiCutShot(
      clip: AutoCutClip(mediaId: 'a', start: Duration.zero, end: _s * seconds),
      text: text,
      textAt: at,
    );
    for (final place in AiTextPlace.values) {
      final shots = [
        shot(2, null, AiTextPlace.top),
        shot(1, '너무 짧은 장면', AiTextPlace.top),
        shot(3, '국물이 정말 끝내줘요 여러분', AiTextPlace.top),
        shot(3, '또 올게요', AiTextPlace.bottom),
      ];
      final texts = aiCutTexts(
        AiCutPlan(
          theme: _theme,
          title: '비 오는 날엔 역시 뜨끈한 라면',
          titleAt: place,
          titlePackId: null,
          fontId: null,
          shots: shots,
        ),
        [
          for (final s in shots)
            ClipSegment(start: s.clip.start, end: s.clip.end),
        ],
        titlePack: null,
        frameHeight: kOverlayFrameHeight,
      );
      // The second shot is over before the title is gone.
      expect(texts, hasLength(3));
      expect(texts.first.text, contains('\n'));
      expect((texts[1].start, texts[1].end), (_s * 3, _s * 6));
      expect((texts[2].start, texts[2].end), (_s * 6, _s * 9));
      for (final (i, text) in texts.indexed) {
        expect(text.boxWidth, lessThanOrEqualTo(kOverlayFrameWidth * 0.9));
        final half = text.boxHeight / kOverlayFrameHeight;
        expect(text.offset.dy - half, greaterThan(-0.8));
        expect(text.offset.dy + half, lessThan(0.9));
        if (i > 0) expect(text.start, greaterThanOrEqualTo(texts[i - 1].end));
      }
    }
  });

  test('a title breaks at a space near its middle', () {
    expect(breakInMiddle('비 오는 날엔 라면'), '비 오는\n날엔 라면');
    expect(breakInMiddle('京都の秋散歩'), '京都の\n秋散歩');
  });

  group('paying', () {
    setUp(() {
      SharedPreferences.setMockInitialValues({});
      PlatformHelper.debugSupportsAds = true;
    });
    tearDown(() => PlatformHelper.debugSupportsAds = null);

    test('its free run is not the captions\' one', () async {
      await FirstFreeRun.captions.use();
      await AiRetryPass.captions.grant();
      expect(
        await FreeAiRun.next(FirstFreeRun.autoCut, AiRetryPass.autoCut),
        FreeAiRun.first,
      );
      await FirstFreeRun.autoCut.use();
      expect(
        await FreeAiRun.next(FirstFreeRun.autoCut, AiRetryPass.autoCut),
        isNull,
      );
    });

    test('a failed run costs nothing the next time', () async {
      Future<bool> keep(AutoCaptionPayment payment) => keepAiRun(
        payment: payment,
        ad: AiRunAd.none(),
        firstRun: FirstFreeRun.autoCut,
        pass: AiRetryPass.autoCut,
      );
      expect(await keep(AutoCaptionPayment.free), isFalse);
      expect(await FirstFreeRun.autoCut.has(), isTrue);
      // The server gives credits back.
      expect(await keep(AutoCaptionPayment.credits), isFalse);
      expect(await AiRetryPass.autoCut.has(), isFalse);
      expect(await keep(AutoCaptionPayment.ad), isTrue);
      expect(await AiRetryPass.autoCut.has(), isTrue);
      // The retry itself may fail once more.
      expect(await keep(AutoCaptionPayment.pass), isTrue);
      expect(await keep(AutoCaptionPayment.pass), isFalse);
    });
  });
}

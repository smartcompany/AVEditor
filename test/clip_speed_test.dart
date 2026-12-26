import 'package:aveditor/models/clip_segment.dart';
import 'package:aveditor/models/text_overlay.dart';
import 'package:aveditor/services/composition_segments.dart';
import 'package:aveditor/services/export_audio_mixdown.dart';
import 'package:aveditor/utils/clip_segment_ops.dart';
import 'package:aveditor/widgets/clip_speed_bar.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

Duration ms(int v) => Duration(milliseconds: v);

ClipSegment clip(int start, int end, {double speed = 1, String media = 'a'}) =>
    ClipSegment(mediaId: media, start: ms(start), end: ms(end), speed: speed);

TextOverlay text(int start, int end) =>
    TextOverlay(text: 't', start: ms(start), end: ms(end));

AudioMixInput audio(double speed) => AudioMixInput(
  path: 'a.mp4',
  sourceStartMs: 1000,
  durationMs: 2000,
  timelineStartMs: 0,
  volume: 1,
  fadeInMs: 0,
  fadeOutMs: 0,
  speed: speed,
);

void main() {
  test('length on the timeline follows the speed', () {
    expect(clip(1000, 7000).duration, ms(6000));
    expect(clip(1000, 7000, speed: 2).duration, ms(3000));
    expect(clip(1000, 7000, speed: 0.5).duration, ms(12000));
    expect(clip(1000, 7000, speed: 2).sourceDuration, ms(6000));
  });

  test('timeline and media time convert both ways', () {
    final segments = [clip(0, 4000), clip(1000, 7000, speed: 3, media: 'b')];
    // 1 s into the 3x clip shows 3 s further into its file.
    expect(exportTimeToSourceTime(segments, ms(5000)), ms(4000));
    expect(segments[1].localAt(ms(4000)), ms(1000));
    for (final speed in kClipSpeeds) {
      final c = clip(500, 5501, speed: speed);
      for (var t = 0; t < c.duration.inMilliseconds; t += 7) {
        final source = c.sourceAt(ms(t));
        expect(source >= c.start && source < c.end, isTrue);
        expect(c.localAt(source).inMilliseconds, closeTo(t, 1));
      }
    }
  });

  test('speed is saved, and old projects load at normal speed', () {
    final fast = clip(0, 4000, speed: 1.5);
    expect(ClipSegment.fromJson(fast.toJson()).speed, 1.5);
    final normal = clip(0, 4000).toJson();
    expect(normal.containsKey('speed'), isFalse);
    expect(ClipSegment.fromJson(normal).speed, 1);
  });

  test('splitting a fast clip keeps the speed and the total length', () {
    final parts = splitSegmentsAtSequenceTime([
      clip(0, 10000, speed: 2),
    ], ms(2000));
    expect(parts.map((p) => p.speed), [2, 2]);
    expect(parts.first.end, ms(4000));
    expect(parts.first.duration, ms(2000));
    expect(parts.last.duration, ms(3000));
  });

  test('a split next to the edge leaves pieces that survive a reload', () {
    for (final speed in kClipSpeeds) {
      final parts = splitSegmentsAtSequenceTime([
        clip(0, 10000, speed: speed),
      ], ms(5));
      expect(collapseMicroSegments(parts), hasLength(2), reason: '$speed');
    }
  });

  test('texts keep to the picture they were placed on', () {
    final segments = [clip(0, 4000), clip(0, 6000, media: 'b'), clip(0, 2000)];
    final changed = changeClipSpeed(
      segments,
      [text(1000, 3000), text(5000, 7000), text(10500, 11500), text(0, 12000)],
      segmentId: segments[1].id,
      speed: 2,
    );
    expect(exportTimelineDuration(changed.segments), ms(9000));
    expect(
      [
        for (final o in changed.overlays)
          (o.start.inMilliseconds, o.end.inMilliseconds),
      ],
      [(1000, 3000), (4500, 5500), (7500, 8500), (0, 9000)],
    );
  });

  test('a duplicate follows its clip and moves the later texts', () {
    final segments = [
      clip(0, 4000),
      clip(1000, 7000, speed: 2).copyWith(
        volume: 0.4,
        transitionId: 'fade',
        transitionDuration: ms(500),
      ),
      clip(0, 2000, media: 'b'),
    ];
    final result = duplicateClip(segments, [
      text(1000, 3000), // before
      text(4500, 7000), // on the clip, to its very end
      text(7000, 8000), // on the next clip
      text(0, 9000), // over everything
    ], segmentId: segments[1].id)!;
    expect(result.segments, hasLength(4));
    expect(result.segments[2], result.copy);
    expect({for (final s in result.segments) s.id}, hasLength(4));
    expect(result.copy.id, isNot(segments[1].id));
    expect(
      (result.copy.start, result.copy.end, result.copy.speed),
      (ms(1000), ms(7000), 2),
    );
    expect(result.copy.volume, 0.4);
    // The transition still leads into clip b.
    expect(result.segments[1].hasTransition, isFalse);
    expect(result.copy.transitionId, 'fade');
    expect(exportTimelineDuration(result.segments), ms(12000));
    expect(
      [
        for (final o in result.overlays)
          (o.start.inMilliseconds, o.end.inMilliseconds),
      ],
      [(1000, 3000), (4500, 7000), (10000, 11000), (0, 12000)],
    );
    expect(duplicateClip(segments, const [], segmentId: 'gone'), isNull);
  });

  test('speeds that leave almost nothing are refused', () {
    expect(canPlayAtSpeed(clip(0, 250), 2), isTrue);
    expect(canPlayAtSpeed(clip(0, 250), 3), isFalse);
  });

  test('the preview rebuilds when only the speed changed', () {
    final a = clip(0, 4000);
    expect(
      timelineCompositionSignature([a.copyWith(speed: 2)]),
      isNot(timelineCompositionSignature([a])),
    );
    // Same file, back to back, different speed: not one run.
    expect(
      timelineCompositionSignature([a.copyWith(speed: 2), clip(4000, 8000)]),
      isNot(timelineCompositionSignature([clip(0, 8000)])),
    );
  });

  test('Android sound: pitch kept, at most 2x per step', () {
    expect(ExportAudioMixdown.tempoFilters(audio(1)), '');
    expect(audio(3).sourceDurationMs, 6000);
    expect(
      ExportAudioMixdown.tempoFilters(audio(2)),
      'atempo=2.000000,atrim=end=2.000,',
    );
    expect(
      ExportAudioMixdown.tempoFilters(audio(3)),
      'atempo=1.732051,atempo=1.732051,atrim=end=2.000,',
    );
    expect(
      ExportAudioMixdown.tempoFilters(audio(0.5)),
      'atempo=0.500000,atrim=end=2.000,',
    );
  });

  testWidgets('speed bar applies a tap and blocks speeds that are too fast', (
    tester,
  ) async {
    final picked = <double>[];
    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: ClipSpeedBar(
            selected: 1,
            isAvailable: (speed) => speed < 3,
            onSelected: picked.add,
            onClose: () {},
          ),
        ),
      ),
    );
    await tester.tap(find.text('2x'));
    await tester.tap(find.text('3x'));
    expect(picked, [2]);
  });
}

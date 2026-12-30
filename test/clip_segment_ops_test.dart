import 'package:aveditor/models/applied_transition.dart';
import 'package:aveditor/models/clip_segment.dart';
import 'package:aveditor/models/text_overlay.dart';
import 'package:aveditor/utils/clip_segment_ops.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  ClipSegment seg(Duration start, Duration end, {String id = 's'}) {
    return ClipSegment(id: id, start: start, end: end);
  }

  test('splitSegmentsAt divides one segment into two', () {
    final result = splitSegmentsAt(
      [seg(Duration.zero, const Duration(seconds: 10), id: 'a')],
      const Duration(seconds: 4),
    );

    expect(result.length, 2);
    expect(result[0].start, Duration.zero);
    expect(result[0].end, const Duration(seconds: 4));
    expect(result[1].start, const Duration(seconds: 4));
    expect(result[1].end, const Duration(seconds: 10));
  });

  test('resolveSplitPoint nudges near segment edges instead of failing', () {
    final segments = [seg(Duration.zero, const Duration(seconds: 10))];

    expect(
      resolveSplitPoint(segments, const Duration(milliseconds: 50)),
      const Duration(milliseconds: 100),
    );
    expect(
      resolveSplitPoint(segments, const Duration(seconds: 9, milliseconds: 950)),
      const Duration(seconds: 9, milliseconds: 900),
    );
  });

  test('resolveSplitPoint allows splitting a one-second segment', () {
    final segments = [
      seg(const Duration(seconds: 164), const Duration(seconds: 165)),
    ];

    expect(
      resolveSplitPoint(
        segments,
        const Duration(seconds: 164, milliseconds: 750),
      ),
      const Duration(seconds: 164, milliseconds: 750),
    );
  });

  test('splitSourceFromSequence maps edited timeline position to source time', () {
    final segments = [
      seg(const Duration(seconds: 156), const Duration(seconds: 184)),
    ];

    expect(
      splitSourceFromSequence(segments, const Duration(seconds: 8)),
      const Duration(seconds: 163, milliseconds: 999),
    );
  });

  test('collapseMicroSegments merges accidental splinters', () {
    final segments = [
      seg(const Duration(seconds: 156), const Duration(seconds: 164, milliseconds: 750)),
      seg(
        const Duration(seconds: 164, milliseconds: 750),
        const Duration(seconds: 164, milliseconds: 800),
      ),
      seg(const Duration(seconds: 164, milliseconds: 800), const Duration(seconds: 184)),
    ];

    final merged = collapseMicroSegments(segments);

    expect(merged.length, 2);
    expect(merged[0].end, const Duration(seconds: 164, milliseconds: 800));
    expect(merged[1].start, const Duration(seconds: 164, milliseconds: 800));
  });

  test('collapseMicroSegments drops invalid segments before merging', () {
    final segments = [
      seg(const Duration(seconds: 167, milliseconds: 450), const Duration(seconds: 113)),
      seg(const Duration(seconds: 113), const Duration(seconds: 144, milliseconds: 550)),
    ];

    final merged = collapseMicroSegments(segments);

    expect(merged.length, 1);
    expect(merged.first.start, const Duration(seconds: 113));
    expect(merged.first.end, const Duration(seconds: 144, milliseconds: 550));
  });

  test('normalizeSegments preserves multi-segment cuts', () {
    final segments = [
      seg(Duration.zero, const Duration(seconds: 10), id: 'a'),
      seg(const Duration(seconds: 10), const Duration(seconds: 25), id: 'b'),
    ];

    final normalized = normalizeSegments(
      List<ClipSegment>.from(segments),
      sourceDuration: const Duration(seconds: 30),
    );

    expect(normalized.length, 2);
    expect(normalized[0].end, const Duration(seconds: 10));
    expect(normalized[1].start, const Duration(seconds: 10));
  });

  test('normalizeSegments keeps drag-reordered list order', () {
    final segments = [
      seg(const Duration(seconds: 10), const Duration(seconds: 25), id: 'b'),
      seg(Duration.zero, const Duration(seconds: 10), id: 'a'),
    ];

    final normalized = normalizeSegments(
      List<ClipSegment>.from(segments),
      sourceDuration: const Duration(seconds: 30),
    );

    expect(normalized.map((s) => s.id), ['b', 'a']);
    expect(
      exportTimeToSourceTime(normalized, const Duration(seconds: 1)),
      const Duration(seconds: 11),
    );
    expect(
      exportTimeToSourceTime(normalized, const Duration(seconds: 16)),
      const Duration(seconds: 1),
    );
  });

  test('swapAdjacentSegments exchanges playback order', () {
    final segments = [
      seg(Duration.zero, const Duration(seconds: 3), id: 'a'),
      seg(const Duration(seconds: 3), const Duration(seconds: 7), id: 'b'),
      seg(const Duration(seconds: 7), const Duration(seconds: 10), id: 'c'),
    ];

    final swapped = swapAdjacentSegments(segments, 0);
    expect(swapped.map((s) => s.id), ['b', 'a', 'c']);
    expect(
      exportTimeToSourceTime(swapped, Duration.zero),
      const Duration(seconds: 3),
    );
  });

  test('moveSegmentToIndex drops on release slots', () {
    final segments = [
      seg(Duration.zero, const Duration(seconds: 3), id: 'a'),
      seg(const Duration(seconds: 3), const Duration(seconds: 7), id: 'b'),
      seg(const Duration(seconds: 7), const Duration(seconds: 10), id: 'c'),
    ];

    expect(
      moveSegmentToIndex(segments, 0, 2).map((s) => s.id),
      ['b', 'a', 'c'],
    );
    expect(
      moveSegmentToIndex(segments, 0, 3).map((s) => s.id),
      ['b', 'c', 'a'],
    );
    expect(
      moveSegmentToIndex(segments, 2, 0).map((s) => s.id),
      ['c', 'a', 'b'],
    );
    expect(segmentReorderWouldMove(1, 1), isFalse);
    expect(segmentReorderWouldMove(1, 2), isFalse);
    expect(segmentReorderWouldMove(1, 0), isTrue);
  });

  test('segment trim limits follow the asset, not source neighbors', () {
    final segments = [
      seg(const Duration(seconds: 5), const Duration(seconds: 10), id: 'b'),
      seg(Duration.zero, const Duration(seconds: 5), id: 'a'),
    ];
    final a = segments[1];
    expect(segmentTrimMinStart(segments, a), Duration.zero);
    expect(
      segmentTrimMaxEnd(
        segments,
        a,
        sourceDuration: const Duration(seconds: 20),
      ),
      const Duration(seconds: 20),
    );
  });

  test('clearing segments before normalize wipes cuts (load footgun)', () {
    // Documents why editor load must normalize a copy, not clear-then-read.
    final segments = [
      seg(Duration.zero, const Duration(seconds: 10), id: 'a'),
      seg(const Duration(seconds: 10), const Duration(seconds: 25), id: 'b'),
    ];
    segments.clear();
    final wiped = normalizeSegments(
      segments,
      sourceDuration: const Duration(seconds: 30),
    );
    expect(wiped.length, 1);
    expect(wiped.first.start, Duration.zero);
    expect(wiped.first.end, const Duration(seconds: 30));
  });

  test('splitSegmentsAt works on a fresh single-segment project', () {
    final segments = [seg(Duration.zero, const Duration(seconds: 72))];
    final sequenceTime = const Duration(seconds: 12, milliseconds: 50);
    final playhead = splitSourceFromSequence(segments, sequenceTime);

    final splitPoint = resolveSplitPoint(segments, playhead);
    final result = splitSegmentsAt(segments, splitPoint);

    expect(result.length, 2);
    expect(result[0].end, splitPoint);
    expect(result[1].start, splitPoint);
  });

  test('deleteSegment removes a middle segment', () {
    final result = deleteSegment(
      [
        seg(Duration.zero, const Duration(seconds: 3), id: 'a'),
        seg(const Duration(seconds: 3), const Duration(seconds: 7), id: 'b'),
        seg(const Duration(seconds: 7), const Duration(seconds: 10), id: 'c'),
      ],
      'b',
    );

    expect(result.length, 2);
    expect(result.map((s) => s.id), ['a', 'c']);
  });

  test('deleteSegment may empty the timeline', () {
    final result = deleteSegment(
      [seg(Duration.zero, const Duration(seconds: 3), id: 'only')],
      'only',
    );
    expect(result, isEmpty);
  });

  test('deleteSegment allows survivors shorter than minTrimDuration', () {
    final result = deleteSegment(
      [
        seg(Duration.zero, const Duration(milliseconds: 400), id: 'short'),
        seg(
          const Duration(milliseconds: 400),
          const Duration(seconds: 3),
          id: 'photo',
        ),
      ],
      'photo',
    );
    expect(result.length, 1);
    expect(result.single.id, 'short');
  });

  test('sourceTimeToExportTime skips deleted gaps', () {
    final segments = [
      seg(Duration.zero, const Duration(seconds: 3)),
      seg(const Duration(seconds: 7), const Duration(seconds: 10)),
    ];

    expect(
      sourceTimeToExportTime(segments, const Duration(seconds: 8)),
      const Duration(seconds: 4),
    );
    expect(sourceTimeToExportTime(segments, const Duration(seconds: 5)), isNull);
  });

  test('sourceTimeToExportTime extends linearly past last kept frame', () {
    final segments = [
      seg(Duration.zero, const Duration(seconds: 3)),
      seg(const Duration(seconds: 7), const Duration(seconds: 10)),
    ];

    expect(
      sourceTimeToExportTime(segments, const Duration(seconds: 12)),
      const Duration(seconds: 8),
    );
  });

  test('overlayKeptRanges clips to kept segments without duplicating layers', () {
    final overlay = TextOverlay(
      text: 'hello',
      start: const Duration(seconds: 1),
      end: const Duration(seconds: 8),
    );
    final segments = [
      seg(Duration.zero, const Duration(seconds: 3)),
      seg(const Duration(seconds: 7), const Duration(seconds: 10)),
    ];

    final ranges = overlayKeptRanges(overlay, segments);

    expect(ranges.length, 2);
    expect(ranges[0].start, const Duration(seconds: 1));
    expect(ranges[0].end, const Duration(seconds: 3));
    expect(ranges[1].start, const Duration(seconds: 7));
    expect(ranges[1].end, const Duration(seconds: 8));
  });

  test('overlayTimelineRanges merges spans across contiguous split points', () {
    final overlay = TextOverlay(
      text: 'hello',
      start: const Duration(seconds: 2),
      end: const Duration(seconds: 8),
    );
    final segments = [
      seg(Duration.zero, const Duration(seconds: 4)),
      seg(const Duration(seconds: 4), const Duration(seconds: 10)),
    ];

    final ranges = overlayTimelineRanges(overlay, segments);

    expect(ranges.length, 1);
    expect(ranges.first.start, const Duration(seconds: 2));
    expect(ranges.first.end, const Duration(seconds: 8));
  });

  test('overlayTimelineSpan stays one bar after a video split', () {
    final overlay = TextOverlay(
      text: 'hello',
      start: const Duration(seconds: 2),
      end: const Duration(seconds: 8),
    );
    final segments = [
      seg(Duration.zero, const Duration(seconds: 4)),
      seg(const Duration(seconds: 4), const Duration(seconds: 10)),
    ];

    final span = overlayTimelineSpan(overlay, segments);

    expect(span, isNotNull);
    expect(span!.start, const Duration(seconds: 2));
    expect(span.end, const Duration(seconds: 8));
  });

  test('overlayTimelineSpan stays one bar when split leaves a micro source gap', () {
    final overlay = TextOverlay(
      text: 'hello',
      start: const Duration(seconds: 2),
      end: const Duration(seconds: 8),
    );
    final segments = [
      seg(Duration.zero, const Duration(seconds: 4, milliseconds: 750)),
      seg(
        const Duration(seconds: 4, milliseconds: 800),
        const Duration(seconds: 10),
      ),
    ];

    final span = overlayTimelineSpan(overlay, segments);

    expect(span, isNotNull);
    expect(span!.start, const Duration(seconds: 2));
    // Export end is slightly shorter because the 50 ms source splinter is not kept.
    expect(span.end, const Duration(seconds: 7, milliseconds: 950));
  });

  test('overlayTimelineSpan falls back when overlay starts before kept video', () {
    final overlay = TextOverlay(
      text: 'hello',
      start: Duration.zero,
      end: const Duration(seconds: 4),
    );
    final segments = [
      seg(const Duration(seconds: 2), const Duration(seconds: 10)),
    ];

    final span = overlayTimelineSpan(overlay, segments);

    expect(span, isNotNull);
    expect(span!.start, Duration.zero);
    expect(span.end, const Duration(seconds: 2));
  });

  test('isOverlayVisibleAt hides text in deleted gaps', () {
    final overlay = TextOverlay(
      text: 'hello',
      start: Duration.zero,
      end: const Duration(seconds: 10),
    );
    final segments = [
      seg(Duration.zero, const Duration(seconds: 3)),
      seg(const Duration(seconds: 7), const Duration(seconds: 10)),
    ];

    expect(
      isOverlayVisibleAt(overlay, segments, const Duration(seconds: 2)),
      isTrue,
    );
    expect(
      isOverlayVisibleAt(overlay, segments, const Duration(seconds: 5)),
      isFalse,
    );
    expect(
      isOverlayVisibleAt(overlay, segments, const Duration(seconds: 8)),
      isTrue,
    );
  });

  test('isOverlayVisibleAt shows text at and past the last frame', () {
    final overlay = TextOverlay(
      text: 'hello',
      start: const Duration(seconds: 9),
      end: const Duration(seconds: 14),
    );
    final segments = [
      seg(Duration.zero, const Duration(seconds: 10)),
    ];

    // Player often parks on the closed end (`t == duration`).
    expect(
      isOverlayVisibleAt(overlay, segments, const Duration(seconds: 10)),
      isTrue,
    );
    // Music/text-only scrub past video EOF.
    expect(
      isOverlayVisibleAt(overlay, segments, const Duration(seconds: 12)),
      isTrue,
    );
  });

  test('a text to the very end stays when the video has stopped there', () {
    final segments = [
      ClipSegment(
        mediaId: 'a',
        start: Duration.zero,
        end: const Duration(seconds: 10),
      ),
    ];
    TextOverlay until(int seconds) => TextOverlay(
      text: 'x',
      start: const Duration(seconds: 2),
      end: Duration(seconds: seconds),
    );
    bool shows(int endsAt, Duration position) =>
        isOverlayVisibleAt(until(endsAt), segments, position);
    expect(shows(10, const Duration(seconds: 10)), isTrue);
    expect(shows(10, const Duration(milliseconds: 10020)), isTrue);
    // Music goes on without the picture: the text is over.
    expect(shows(10, const Duration(milliseconds: 10500)), isFalse);
    // Ends before the video does: gone at its end.
    expect(shows(8, const Duration(seconds: 8)), isFalse);
    expect(shows(8, const Duration(seconds: 10)), isFalse);
  });

  test('isOverlayVisibleAt uses sequence clock for packed media segments', () {
    final overlay = TextOverlay(
      text: 'hello',
      start: Duration.zero,
      end: const Duration(seconds: 3),
    );
    // Local media clocks often start far past 0 in source space.
    final segments = [
      ClipSegment(
        start: const Duration(seconds: 4),
        end: const Duration(seconds: 10),
        mediaId: 'a',
      ),
    ];

    expect(
      isOverlayVisibleAt(overlay, segments, Duration.zero),
      isTrue,
    );
  });

  test('overlayExportSpans emits separate export windows across deleted gaps', () {
    final overlay = TextOverlay(
      text: 'hello',
      start: const Duration(seconds: 1),
      end: const Duration(seconds: 8),
    );
    final segments = [
      seg(Duration.zero, const Duration(seconds: 3)),
      seg(const Duration(seconds: 7), const Duration(seconds: 10)),
    ];

    final spans = overlayExportSpans(overlay, segments);

    expect(spans.length, 2);
    expect(spans[0].start, closeTo(1.0, 0.001));
    expect(spans[0].end, closeTo(3.0, 0.001));
    expect(spans[1].start, closeTo(3.0, 0.001));
    expect(spans[1].end, closeTo(4.0, 0.001));
    expect(spans[0].sourceStartMs, 1000);
    expect(spans[1].sourceStartMs, 7000);
  });

  test('overlayExportSpans keeps one window across a touching cut', () {
    final overlay = TextOverlay(
      text: 'hello',
      start: const Duration(seconds: 1),
      end: const Duration(seconds: 9),
    );
    final segments = [
      seg(Duration.zero, const Duration(seconds: 5)),
      seg(const Duration(seconds: 5), const Duration(seconds: 10)),
    ];

    final spans = overlayExportSpans(overlay, segments);

    expect(spans, hasLength(1));
    expect(spans.single.start, closeTo(1.0, 0.001));
    expect(spans.single.end, closeTo(9.0, 0.001));
    expect(spans.single.sourceStartMs, 1000);
  });

  test('overlayExportSpans keeps titles that straddle or sit past picture EOF', () {
    final segments = [
      seg(Duration.zero, const Duration(seconds: 10)),
    ];
    final straddling = TextOverlay(
      text: 'Hello\nWorld',
      start: const Duration(seconds: 9),
      end: const Duration(seconds: 12),
      packItemId: 'pack_journal',
    );
    final pastEof = TextOverlay(
      text: 'A long time ago',
      start: const Duration(seconds: 11),
      end: const Duration(seconds: 29),
      packItemId: 'tpl_star_wars_crawl',
      animationId: 'crawl',
    );

    final journal = overlayExportSpans(straddling, segments);
    expect(journal, hasLength(1));
    expect(journal.single.start, closeTo(9.0, 0.001));
    expect(journal.single.end, closeTo(12.0, 0.001));

    final crawl = overlayExportSpans(pastEof, segments);
    expect(crawl, hasLength(1));
    expect(crawl.single.start, closeTo(11.0, 0.001));
    expect(crawl.single.end, closeTo(29.0, 0.001));
  });

  test('exportTimeToSourceTime maps packed timeline positions', () {
    final segments = [
      seg(Duration.zero, const Duration(seconds: 3)),
      seg(const Duration(seconds: 7), const Duration(seconds: 10)),
    ];

    expect(
      exportTimeToSourceTime(segments, const Duration(seconds: 4)),
      const Duration(seconds: 8),
    );
    expect(
      timelinePlayheadFromSource(segments, const Duration(seconds: 5)),
      const Duration(seconds: 3),
    );
    expect(
      exportTimeToSourceTime(segments, const Duration(seconds: 8)),
      const Duration(seconds: 12),
    );
  });

  test('trimSegmentEnd shortens and can restore within asset bounds', () {
    final a = seg(Duration.zero, const Duration(seconds: 5), id: 'a');
    final b = seg(const Duration(seconds: 5), const Duration(seconds: 10), id: 'b');
    final segments = [a, b];
    final source = const Duration(seconds: 10);

    final shortened = trimSegmentEnd(
      segments,
      a,
      nextEnd: const Duration(seconds: 3),
      sourceDuration: source,
    )!;
    expect(shortened.end, const Duration(seconds: 3));

    final gapped = [shortened, b];
    final restored = trimSegmentEnd(
      gapped,
      shortened,
      nextEnd: const Duration(seconds: 5),
      sourceDuration: source,
    )!;
    expect(restored.end, const Duration(seconds: 5));

    // No neighbor wall — end may grow up to sourceDuration / asset max.
    final extended = trimSegmentEnd(
      gapped,
      shortened,
      nextEnd: const Duration(seconds: 8),
      sourceDuration: source,
    )!;
    expect(extended.end, const Duration(seconds: 8));
  });

  test('trimSegmentStart shortens and can restore within asset bounds', () {
    final a = seg(Duration.zero, const Duration(seconds: 5), id: 'a');
    final b = seg(const Duration(seconds: 5), const Duration(seconds: 10), id: 'b');
    final segments = [a, b];
    final source = const Duration(seconds: 10);

    final shortened = trimSegmentStart(
      segments,
      b,
      nextStart: const Duration(seconds: 7),
      sourceDuration: source,
    )!;
    expect(shortened.start, const Duration(seconds: 7));

    final gapped = [a, shortened];
    final restored = trimSegmentStart(
      gapped,
      shortened,
      nextStart: const Duration(seconds: 5),
      sourceDuration: source,
    )!;
    expect(restored.start, const Duration(seconds: 5));

    // No neighbor wall — start may move earlier down to zero.
    final extended = trimSegmentStart(
      gapped,
      shortened,
      nextStart: const Duration(seconds: 2),
      sourceDuration: source,
    )!;
    expect(extended.start, const Duration(seconds: 2));
  });

  test('crossing a multi-source cut maps to the next clip local zero', () {
    // Regression for centre-playhead jump: pan past a photo must keep packed
    // UI time. exportTimeToSourceTime at the cut returns the next clip's local
    // 0 — feeding that back as the playhead resets the strip to the start.
    final segments = [
      ClipSegment(
        id: 'photo',
        mediaId: 'img',
        start: Duration.zero,
        end: const Duration(seconds: 3),
      ),
      ClipSegment(
        id: 'vid',
        mediaId: 'v1',
        start: Duration.zero,
        end: const Duration(seconds: 5),
      ),
    ];
    expect(
      exportTimeToSourceTime(segments, const Duration(seconds: 3)),
      Duration.zero,
    );
    expect(
      exportTimeToSourceTime(
        segments,
        const Duration(seconds: 3, milliseconds: 100),
      ),
      const Duration(milliseconds: 100),
    );
  });

  test('splitSegmentsAtSequenceTime picks the packed clip when locals overlap', () {
    final segments = [
      ClipSegment(
        id: 'a',
        mediaId: 'm1',
        start: Duration.zero,
        end: const Duration(seconds: 3),
      ),
      ClipSegment(
        id: 'b',
        mediaId: 'm2',
        start: Duration.zero,
        end: const Duration(seconds: 3),
      ),
    ];
    final split = splitSegmentsAtSequenceTime(
      segments,
      const Duration(seconds: 4),
    );
    expect(split, hasLength(3));
    expect(split[0].mediaId, 'm1');
    expect(split[0].end, const Duration(seconds: 3));
    expect(split[1].mediaId, 'm2');
    expect(split[1].end, const Duration(seconds: 1));
    expect(split[2].mediaId, 'm2');
    expect(split[2].start, const Duration(seconds: 1));
  });

  test('sourceVolumeAtPlayhead keeps gain on later packed clips', () {
    // + append: each clip's start/end are local asset times, playhead is packed.
    final segments = [
      ClipSegment(
        id: 'a',
        mediaId: 'm1',
        start: Duration.zero,
        end: const Duration(seconds: 10),
        volume: 1.0,
      ),
      ClipSegment(
        id: 'b',
        mediaId: 'm2',
        start: Duration.zero,
        end: const Duration(seconds: 5),
        volume: 0.8,
      ),
    ];

    expect(
      sourceVolumeAtPlayhead(segments, const Duration(seconds: 2)),
      closeTo(1.0, 0.001),
    );
    // 12s packed = 2s into second clip — must not resolve to 0.
    expect(
      sourceVolumeAtPlayhead(segments, const Duration(seconds: 12)),
      closeTo(0.8, 0.001),
    );
    expect(
      sourceVolumeAtPlayhead(segments, const Duration(seconds: 14)),
      closeTo(0.8, 0.001),
    );
  });

  test('a moved clip drops its transition; others keep theirs', () {
    const fade = AppliedTransition(
      id: 'fade',
      version: 1,
      duration: Duration(milliseconds: 500),
    );
    ClipSegment seg(String id) => ClipSegment(
          id: id,
          mediaId: id,
          start: Duration.zero,
          end: const Duration(seconds: 2),
          transition: fade,
        );
    final reordered = moveSegmentToIndex([seg('a'), seg('b'), seg('c')], 0, 3);
    final result = dropMovedSegmentTransition(reordered, 'a');
    expect(result.map((s) => s.id), ['b', 'c', 'a']);
    expect(result.firstWhere((s) => s.id == 'a').hasTransition, isFalse);
    expect(result.firstWhere((s) => s.id == 'b').hasTransition, isTrue);
    expect(result.firstWhere((s) => s.id == 'c').hasTransition, isTrue);
  });
}

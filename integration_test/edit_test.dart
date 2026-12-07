import 'package:aveditor/models/media_asset.dart';
import 'package:aveditor/utils/clip_segment_ops.dart';
import 'package:aveditor/utils/timeline_math.dart';
import 'package:flutter_test/flutter_test.dart';

import 'support/fixtures.dart';
import 'support/harness.dart';

/// TEST_CASES.md — C (timeline edits) and D (transitions).
void main() {
  initBinding();
  late Fixtures fixtures;

  setUpAll(() async {
    await ensureFirebase();
    fixtures = await Fixtures.create();
  });

  int totalMs(WidgetTester tester) =>
      exportTimelineDuration(timelineSegments(tester)).inMilliseconds;

  testWidgets('C1 split at the playhead keeps the total length', (
    tester,
  ) async {
    await openEditor(tester, [await fixtures.landscapeVideo()]);
    final before = totalMs(tester);

    await panPlayheadTo(tester, 1500);
    final at = timelinePlayhead(tester).inMilliseconds;
    expect(at, inInclusiveRange(1000, 2000));
    await splitAtPlayhead(tester);

    final parts = timelineSegments(tester);
    expect(parts, hasLength(2));
    expect(totalMs(tester), closeTo(before, 50));
    expect(parts.first.duration.inMilliseconds, closeTo(at, 100));
    // C2 sanity: the parts play in list order, first part first.
    expect(parts.first.start, lessThan(parts.last.start));
  });

  testWidgets('C3 trimming a clip end stops at the minimum length', (
    tester,
  ) async {
    await openEditor(tester, [
      await fixtures.landscapeVideo(),
      await fixtures.shortsVideo(),
    ]);
    final firstMs = timelineSegments(tester).first.duration.inMilliseconds;
    await selectClipAt(tester, firstMs ~/ 2);

    // Grab the selected clip's right edge handle and drag far past its start.
    final playhead = timelinePlayhead(tester).inMilliseconds;
    final edge = Offset(
      timelineX(tester, firstMs, playheadMs: playhead) - 4,
      filmstripY(tester),
    );
    final gesture = await tester.startGesture(edge);
    await tester.pump(const Duration(milliseconds: 50));
    final dx = -firstMs * pxPerMs(tester) * 1.2;
    for (var i = 0; i < 20; i++) {
      await gesture.moveBy(Offset(dx / 20, 0));
      await tester.pump(const Duration(milliseconds: 30));
    }
    await gesture.up();
    await settle(tester, const Duration(milliseconds: 800));

    final trimmed = timelineSegments(tester).first.duration;
    expect(trimmed, lessThan(Duration(milliseconds: firstMs)));
    expect(trimmed, greaterThanOrEqualTo(minTrimDuration));
    expect(timelineSegments(tester), hasLength(2));
  });

  testWidgets('C5 delete then undo restores the clip in place', (tester) async {
    await openEditor(tester, [
      await fixtures.landscapePhoto(),
      await fixtures.shortsVideo(),
      await fixtures.landscapeVideo(),
    ]);
    final before = [for (final s in timelineSegments(tester)) s.id];
    final middleMs =
        kDefaultImageHoldDuration.inMilliseconds +
        timelineSegments(tester)[1].duration.inMilliseconds ~/ 2;

    await selectClipAt(tester, middleMs);
    await deleteSelected(tester);
    expect(timelineSegments(tester), hasLength(2));
    expect(
      timelineSegments(tester).map((s) => s.id),
      isNot(contains(before[1])),
    );

    await undo(tester);
    expect([for (final s in timelineSegments(tester)) s.id], before);
  });

  testWidgets('D1 a transition keeps the total length', (tester) async {
    await openEditor(tester, [
      await fixtures.landscapeVideo(),
      await fixtures.shortsVideo(),
    ]);
    final before = totalMs(tester);
    final id = await applyFirstTransitionAtCut(tester, 0);
    expect(id, isNotEmpty);
    expect(timelineSegments(tester).first.hasTransition, isTrue);
    expect(totalMs(tester), before);
    await screenshot(tester, 'D1_transition_applied');
  });

  testWidgets('D2 moving a clip drops only its own transition', (tester) async {
    await openEditor(tester, [
      await fixtures.landscapeVideo(),
      await fixtures.shortsVideo(),
      await fixtures.squareVideo(),
    ]);
    await applyFirstTransitionAtCut(tester, 0);
    await applyFirstTransitionAtCut(tester, 1);
    final ids = [for (final s in timelineSegments(tester)) s.id];
    expect(timelineSegments(tester)[0].hasTransition, isTrue);
    expect(timelineSegments(tester)[1].hasTransition, isTrue);

    await dragClip(tester, from: 0, to: 1);
    final after = timelineSegments(tester);
    expect([for (final s in after) s.id], [ids[1], ids[0], ids[2]]);
    expect(after.firstWhere((s) => s.id == ids[0]).hasTransition, isFalse);
    expect(after.firstWhere((s) => s.id == ids[1]).hasTransition, isTrue);
  });
}

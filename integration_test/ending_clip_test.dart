import 'package:aveditor/widgets/timeline_widget.dart';
import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';

import 'support/fixtures.dart';
import 'support/harness.dart';

/// TEST_CASES.md N1: the "+ 엔딩" chip after the last clip appends the
/// bundled EasyClip ending as a normal clip, hides itself while the timeline
/// ends with it, and comes back when the ending is deleted.
void main() {
  initBinding();
  late Fixtures fixtures;

  setUpAll(() async {
    await ensureFirebase();
    fixtures = await Fixtures.create();
  });

  final chip = find.byKey(const Key('timeline-add-ending'));

  testWidgets('N1 ending chip adds, hides and returns', (tester) async {
    final id = await createProject([
      await fixtures.solidVideo(
        'end_red_portrait.mp4',
        color: 'red',
        width: 720,
        height: 1280,
      ),
    ]);
    await openSavedProject(tester, id);
    final before = await loadSaved(id);
    final clipMs = before.segments.single.duration.inMilliseconds;

    // The chip rides on the clip end: bring the end near the playhead.
    await panPlayheadTo(tester, clipMs - 300);
    expect(chip, findsOneWidget, reason: 'chip after the last clip');
    await screenshot(tester, 'n1_chip');

    // A selected last clip keeps its whole end handle visible: the chip
    // starts past the cap, not on top of it.
    final chipLeftIdle = tester.getTopLeft(chip).dx;
    await selectClipAt(tester, clipMs - 300);
    await settle(tester, const Duration(milliseconds: 300));
    expect(
      tester.getTopLeft(chip).dx,
      greaterThanOrEqualTo(chipLeftIdle + 20),
      reason: 'chip clears the selected clip end handle',
    );
    await screenshot(tester, 'n1_chip_selected');
    await selectClipAt(tester, clipMs - 300); // deselect
    await settle(tester, const Duration(milliseconds: 300));

    await tester.tap(chip);
    await pumpUntil(
      tester,
      () => timelineMediaIds(tester).length == 2,
      reason: 'ending appended',
    );
    await settle(tester, const Duration(seconds: 2));
    expect(chip, findsNothing, reason: 'chip hidden while ending is last');
    final timeline = tester.widget<TimelineWidget>(find.byType(TimelineWidget));
    expect(
      timeline.selectedSegmentId,
      isNot(timeline.segments.last.id),
      reason: 'adding the ending does not select it',
    );
    await screenshot(tester, 'n1_after_add');

    final after = await loadSaved(id);
    final ending = after.assetById(after.segments.last.mediaId)!;
    expect(ending.isEnding, isTrue);
    expect(after.endsWithEnding, isTrue);
    expect(after.segments.last.duration.inMilliseconds, closeTo(2000, 100));

    // Preview shows the ending (logo + wordmark settle by ~1.5 s in).
    await panPlayheadTo(tester, clipMs + 1600);
    await screenshot(tester, 'n1_ending_preview');

    // Deleting the ending brings the chip back.
    await selectClipAt(tester, clipMs + 1000);
    await deleteSelected(tester);
    await pumpUntil(
      tester,
      () => timelineMediaIds(tester).length == 1,
      reason: 'ending deleted',
    );
    await panPlayheadTo(tester, clipMs - 300);
    expect(chip, findsOneWidget, reason: 'chip back after delete');
  });
}

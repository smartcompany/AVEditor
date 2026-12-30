import 'package:aveditor/l10n/l10n_extensions.dart';
import 'package:aveditor/services/ai_retry_pass.dart';
import 'package:aveditor/services/first_free_run.dart';
import 'package:aveditor/widgets/editor_dock_chrome.dart';
import 'package:aveditor/widgets/trim_range_frame.dart';
import 'package:aveditor/widgets/video_preview.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

import 'support/fixtures.dart';
import 'support/harness.dart';

/// TEST_CASES.md AC10: range, place and style of the captions are set over the
/// video in one screen.
void main() {
  initBinding();
  late Fixtures fixtures;

  setUpAll(() async {
    await ensureFirebase();
    fixtures = await Fixtures.create();
    await AiRetryPass.captions.use();
    await FirstFreeRun.captions.use();
  });

  testWidgets('AC10 pick the part to caption over the video', (tester) async {
    Future<String> clip(String color) => fixtures.solidVideo(
      'range_$color.mp4',
      color: color,
      width: 720,
      height: 1280,
    );
    final id = await createProject([await clip('red'), await clip('blue')]);
    await openSavedProject(tester, id);
    await panPlayheadTo(tester, 0);
    final chip = find.byKey(const Key('timeline-auto-captions'));
    await pumpUntil(tester, () => chip.evaluate().isNotEmpty, reason: 'chip');
    await tester.tap(chip);
    final sceneKind = find.byKey(const Key('caption-kind-scene'));
    await pumpUntil(
      tester,
      () => sceneKind.evaluate().isNotEmpty,
      reason: 'kinds',
    );
    await settle(tester, const Duration(milliseconds: 600));
    await tester.tap(sceneKind);
    final row = find.byKey(const Key('auto-captions-setup'));
    await pumpUntil(tester, () => row.evaluate().isNotEmpty, reason: 'sheet');
    await settle(tester, const Duration(milliseconds: 600));
    String label() => tester
        .widget<Text>(
          find.descendant(of: row, matching: find.byType(Text)).first,
        )
        .data!;
    final whole = label();
    expect(whole, contains('('), reason: 'all of it, with its times');
    await screenshot(tester, 'ac10_sheet_whole');

    await tester.ensureVisible(row);
    await tester.tap(row);
    final bar = find.byKey(const Key('caption-range-bar'));
    await pumpUntil(tester, () => bar.evaluate().isNotEmpty, reason: 'picker');
    await settle(tester, const Duration(milliseconds: 800));
    await screenshot(tester, 'ac10_picker_red');

    // Into the second (blue) clip.
    final box = tester.getRect(bar);
    final strip = TrimRangeFrame.stripWidth(box.width);
    await tester.timedDragFrom(
      Offset(box.left + TrimRangeFrame.handleWidth / 2, box.center.dy),
      Offset(strip * 0.7, 0),
      const Duration(milliseconds: 800),
    );
    await settle(tester, const Duration(seconds: 1));
    await screenshot(tester, 'ac10_picker_blue');

    // The caption itself: up, then another look.
    VideoPreviewWithOverlays preview() => tester.widget(
      find.descendant(
        of: find.byKey(const Key('caption-setup')),
        matching: find.byType(VideoPreviewWithOverlays),
      ),
    );
    final slot = tester.getRect(
      find.descendant(
        of: find.byKey(const Key('caption-setup')),
        matching: find.byType(VideoPreviewWithOverlays),
      ),
    );
    final before = preview().overlays.single.offset.dy;
    Offset caption() => Offset(
      slot.center.dx,
      slot.center.dy + preview().overlays.single.offset.dy * slot.height / 2,
    );
    await tester.timedDragFrom(
      caption(),
      Offset(0, -slot.height * 0.3),
      const Duration(milliseconds: 600),
    );
    await settle(tester, const Duration(milliseconds: 400));
    expect(preview().overlays.single.offset.dy, closeTo(before - 0.6, 0.08));
    await screenshot(tester, 'ac10_moved');
    await tester.tapAt(caption());
    final styles = find.byKey(const Key('caption-style-panel'));
    await pumpUntil(tester, () => styles.evaluate().isNotEmpty, reason: 'tap');
    final tiles = find.descendant(
      of: styles,
      matching: find.byType(EditorDockTile),
    );
    await pumpUntil(
      tester,
      () => tiles.evaluate().length > 3,
      reason: 'tiles',
      timeout: const Duration(seconds: 20),
    );
    await tester.tap(tiles.at(3));
    await settle(tester, const Duration(seconds: 5));
    expect(preview().overlays.single.packItemId, isNotNull);
    expect(preview().overlays.single.offset.dy, closeTo(before - 0.6, 0.08));
    await screenshot(tester, 'ac10_style');

    // Text tools over the templates; custom colors open below the bar.
    final color = find.byKey(const ValueKey('basic-text-color-button'));
    await tester.tap(color);
    await settle(tester, const Duration(milliseconds: 400));
    final list = find.byKey(const ValueKey('basic-text-color-list'));
    await tester.drag(list, const Offset(-600, 0));
    await settle(tester, const Duration(milliseconds: 600));
    await tester.tap(find.bySemanticsLabel(tester.element(list).l10n.textColorCustom));
    await settle(tester, const Duration(milliseconds: 600));
    await screenshot(tester, 'ac10_custom_color');
    await tester.tap(color);
    await settle(tester, const Duration(milliseconds: 400));
    await tester.tap(find.byKey(const ValueKey('basic-text-font-button')));
    await settle(tester, const Duration(milliseconds: 600));
    await screenshot(tester, 'ac10_fonts');
    await tester.tap(find.byKey(const ValueKey('basic-text-font-button')));
    await settle(tester, const Duration(milliseconds: 400));
    await tester.tap(
      find.descendant(of: styles, matching: find.byIcon(Icons.close_rounded)),
    );
    await settle(tester, const Duration(milliseconds: 500));

    await tester.tap(find.byKey(const Key('caption-range-done')));
    await pumpUntil(tester, () => row.evaluate().isNotEmpty, reason: 'again');
    await settle(tester, const Duration(milliseconds: 600));
    expect(label(), isNot(whole));
    expect(label(), isNot(contains('(')));
    await screenshot(tester, 'ac10_sheet_part');

    await tester.tapAt(const Offset(20, 60));
    await settle(tester, const Duration(milliseconds: 800));
    expect(chip, findsOneWidget, reason: 'the timeline is back at the start');
    await screenshot(tester, 'ac10_after');
  });
}

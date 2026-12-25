import 'dart:io';

import 'package:aveditor/models/clip_segment.dart';
import 'package:aveditor/models/project_music.dart';
import 'package:aveditor/models/text_overlay.dart';
import 'package:aveditor/services/auto_caption_pass.dart';
import 'package:aveditor/services/credit_service.dart';
import 'package:aveditor/widgets/editor_dock_chrome.dart';
import 'package:aveditor/widgets/text_studio_panel.dart';
import 'package:flutter/material.dart';
import 'package:path/path.dart' as p;
import 'package:path_provider/path_provider.dart';
import 'package:flutter_test/flutter_test.dart';

import 'support/fixtures.dart';
import 'support/harness.dart';

/// TEST_CASES.md AC1: the "AI 자동 자막" chip sits before the first clip with
/// its whole label, opens its sheet, and simply hides once scrolled away.
/// TB1: "텍스트 전체 편집" chip left of the text lane opens a page that
/// rewrites every text at once; stickers are listed, not editable.
/// TB2: the style button right of a text opens it on the video (text studio);
/// "apply to all" gives the list's other texts its position, size and look.
/// AC2: a photo-only timeline has the chip too (AI scene captions, SC2).
/// AC6: the style button opens the editor's text panel (both tabs) over
/// a caption preview; the picked look shows on the button.
/// AC7: with enough credits the sheet offers "크레딧 N 사용"; paying with
/// credits skips the ad and the server lowers the balance by the cost
/// (skipped until the server with the credits tab is deployed).
/// AC8: a saved free run (an earlier ad gave no captions) shows only
/// "광고 없이 자막 만들기"; a successful run uses it up.
/// AC9: any audio track gets the chip, however quiet (no loudness floor).
/// AC5: a video without sound keeps the chip (scene captions, SC1); a voice
/// recording lane gets its own, speech only.
/// AC3: real recognition — Korean speech becomes plain text clips at the
/// bottom through the server (Gemini). Needs `--dart-define=IT_SPEECH_KO=`
/// (host mp4 path or http URL), `IT_SKIP_CAPTION_AD=true` (a native ad can't
/// be tapped through). Runs against the deployed server.
void main() {
  initBinding();
  late Fixtures fixtures;

  setUpAll(() async {
    await ensureFirebase();
    fixtures = await Fixtures.create();
    // A saved free run would swap the sheet's buttons.
    await AutoCaptionPass.use();
  });

  final chip = find.byKey(const Key('timeline-auto-captions'));
  final pinned = find.byKey(const Key('timeline-auto-captions-pinned'));
  final sheet = find.byKey(const Key('auto-captions-sheet'));

  testWidgets('AC1 chip before first clip, opens sheet, hides on scroll', (
    tester,
  ) async {
    final id = await createProject([
      await fixtures.solidVideo(
        'ac_red_portrait.mp4',
        color: 'red',
        width: 720,
        height: 1280,
      ),
    ]);
    await openSavedProject(tester, id);

    await panPlayheadTo(tester, 0);
    // Shown once the clip's sound is detected (waveform decode).
    await pumpUntil(
      tester,
      () => chip.evaluate().isNotEmpty,
      reason: 'chip for a clip with sound',
    );
    expect(chip, findsOneWidget, reason: 'full chip before the first clip');
    expect(pinned, findsNothing);
    await screenshot(tester, 'ac1_chip');

    // The label must fit: the Text is never wider than the chip allows.
    final label = find.descendant(of: chip, matching: find.byType(Text));
    final labelBox = tester.getRect(label);
    final chipBox = tester.getRect(chip);
    expect(labelBox.right, lessThanOrEqualTo(chipBox.right - 8));
    expect(tester.takeException(), isNull, reason: 'no overflow');

    await tester.tap(chip);
    await pumpUntil(
      tester,
      () => sheet.evaluate().isNotEmpty,
      reason: 'sheet opens from the chip',
    );
    await settle(tester, const Duration(milliseconds: 400));
    await screenshot(tester, 'ac1_sheet');
    // Dismiss without starting.
    await tester.tapAt(const Offset(20, 120));
    await settle(tester, const Duration(milliseconds: 600));
    expect(sheet, findsNothing);

    await panPlayheadTo(tester, 2500);
    expect(chip, findsNothing, reason: 'start scrolled away, no floating pill');
    expect(pinned, findsNothing);
    await screenshot(tester, 'ac1_scrolled');

    await panPlayheadTo(tester, 0);
    expect(chip, findsOneWidget, reason: 'full chip again at the start');
  });

  testWidgets('TB1 edit all text rewrites texts, keeps stickers', (
    tester,
  ) async {
    final id = await createProject(
      [
        await fixtures.solidVideo(
          'tb_blue_portrait.mp4',
          color: 'blue',
          width: 720,
          height: 1280,
        ),
      ],
      edit: (p) => p.overlays.addAll([
        TextOverlay(
          text: '첫 번째 자막',
          start: Duration.zero,
          end: const Duration(milliseconds: 1000),
        ),
        TextOverlay(
          text: 'sticker',
          kind: OverlayKind.sticker,
          start: const Duration(milliseconds: 500),
          end: const Duration(milliseconds: 1500),
          lane: 1,
        ),
        TextOverlay(
          text: '두 번째 자막',
          start: const Duration(milliseconds: 1500),
          end: const Duration(milliseconds: 2500),
        ),
      ]),
    );
    await openSavedProject(tester, id);
    await panPlayheadTo(tester, 0);

    final editAll = find.byKey(const Key('timeline-edit-all-texts'));
    expect(editAll, findsOneWidget, reason: 'chip left of the text lane');
    // Sits under the auto captions chip, in the same column.
    expect(
      tester.getRect(editAll).top,
      greaterThanOrEqualTo(tester.getRect(chip).bottom),
    );
    await screenshot(tester, 'tb1_chip');

    await tester.tap(editAll);
    final page = find.byKey(const Key('text-batch-edit'));
    await pumpUntil(
      tester,
      () => page.evaluate().isNotEmpty,
      reason: 'batch edit page',
    );
    await settle(tester, const Duration(milliseconds: 500));
    final saved0 = await loadSaved(id);
    final first = saved0.overlays.firstWhere((o) => o.text == '첫 번째 자막');
    final second = saved0.overlays.firstWhere((o) => o.text == '두 번째 자막');
    final sticker = saved0.overlays.firstWhere((o) => o.isSticker);
    expect(
      find.byType(TextField),
      findsNWidgets(2),
      reason: 'sticker not editable',
    );
    expect(find.byKey(Key('text-batch-field-${sticker.id}')), findsNothing);
    await screenshot(tester, 'tb1_page');

    await tester.enterText(
      find.byKey(Key('text-batch-field-${first.id}')),
      '고친 첫 자막',
    );
    await tester.enterText(
      find.byKey(Key('text-batch-field-${second.id}')),
      '고친 둘째 자막 문장이 길어졌어요',
    );
    await settle(tester, const Duration(milliseconds: 300));
    await tester.tap(find.byKey(const Key('text-batch-save')));
    await pumpUntil(
      tester,
      () => page.evaluate().isEmpty,
      reason: 'page closes on save',
    );
    await settle(tester, const Duration(seconds: 2));

    final saved = await loadSaved(id);
    final byId = {for (final o in saved.overlays) o.id: o};
    expect(byId[first.id]!.text, '고친 첫 자막');
    expect(byId[second.id]!.text, '고친 둘째 자막 문장이 길어졌어요');
    expect(byId[second.id]!.start, second.start, reason: 'timing untouched');
    expect(byId[second.id]!.color, second.color, reason: 'style untouched');
    expect(
      byId[second.id]!.boxWidth,
      greaterThan(second.boxWidth),
      reason: 'box refits the longer text',
    );
    expect(byId[sticker.id]!.text, 'sticker');
    await screenshot(tester, 'tb1_after');

    // One undo step restores every text.
    await undo(tester);
    await settle(tester, const Duration(seconds: 2));
    final undone = await loadSaved(id);
    final undoneById = {for (final o in undone.overlays) o.id: o};
    expect(undoneById[first.id]!.text, '첫 번째 자막');
    expect(undoneById[second.id]!.text, '두 번째 자막');
  });

  testWidgets('TB2 style button edits a text on the video, applies to all', (
    tester,
  ) async {
    final id = await createProject(
      [
        await fixtures.solidVideo(
          'tb_blue_portrait.mp4',
          color: 'blue',
          width: 720,
          height: 1280,
        ),
      ],
      edit: (p) => p.overlays.addAll([
        TextOverlay(
          text: '첫 번째 자막',
          start: Duration.zero,
          end: const Duration(milliseconds: 1000),
        ),
        TextOverlay(
          text: '두 번째 자막',
          start: const Duration(milliseconds: 1500),
          end: const Duration(milliseconds: 2500),
        ),
      ]),
    );
    await openSavedProject(tester, id);
    await panPlayheadTo(tester, 0);
    final before = await loadSaved(id);
    final first = before.overlays.firstWhere((o) => o.text == '첫 번째 자막');
    final second = before.overlays.firstWhere((o) => o.text == '두 번째 자막');

    await tester.tap(find.byKey(const Key('timeline-edit-all-texts')));
    final page = find.byKey(const Key('text-batch-edit'));
    await pumpUntil(
      tester,
      () => page.evaluate().isNotEmpty,
      reason: 'batch edit page',
    );
    await settle(tester, const Duration(milliseconds: 500));
    final button = find.byKey(Key('text-batch-style-${first.id}'));
    expect(
      tester.getRect(button).left,
      greaterThanOrEqualTo(
        tester
            .getRect(find.byKey(Key('text-batch-field-${first.id}')))
            .right,
      ),
    );
    await tester.enterText(
      find.byKey(Key('text-batch-field-${first.id}')),
      '고친 첫 자막',
    );
    await tester.tap(button);
    // The editor's text studio, on the video, with "apply to all".
    final studio = find.byType(TextStudioPanel);
    await pumpUntil(
      tester,
      () => studio.evaluate().isNotEmpty && page.evaluate().isEmpty,
      reason: 'text studio on the video',
    );
    final tiles = find.descendant(
      of: studio,
      matching: find.byType(EditorDockTile),
    );
    await pumpUntil(
      tester,
      () => tiles.evaluate().length > 2,
      reason: 'effect tiles loaded',
      timeout: const Duration(seconds: 20),
    );
    await tester.tap(tiles.at(2));
    await settle(tester, const Duration(seconds: 3));
    // Same as dragging and pinching the text on the video.
    final panel = tester.widget<TextStudioPanel>(studio);
    expect(panel.overlay.text, '고친 첫 자막', reason: 'typed words kept');
    panel.onChanged(
      panel.overlay.copyWith(
        offset: const Offset(0.1, 0.6),
        fontSize: 80,
        rotation: 0.2,
      ),
    );
    await settle(tester, const Duration(milliseconds: 500));
    await tester.tap(find.byKey(const Key('text-style-apply-all')));
    await settle(tester, const Duration(milliseconds: 500));
    await screenshot(tester, 'tb2_studio');
    await tester.tap(
      find.descendant(of: studio, matching: find.byIcon(Icons.close_rounded)),
    );
    // Back to the list.
    await pumpUntil(
      tester,
      () => page.evaluate().isNotEmpty,
      reason: 'list opens again',
    );
    await settle(tester, const Duration(milliseconds: 800));
    await screenshot(tester, 'tb2_page');
    await tester.tap(find.byType(BackButton));
    await pumpUntil(
      tester,
      () => page.evaluate().isEmpty,
      reason: 'list closes',
    );
    await settle(tester, const Duration(seconds: 2));

    final saved = await loadSaved(id);
    final byId = {for (final o in saved.overlays) o.id: o};
    final edited = byId[first.id]!;
    expect(edited.packItemId, isNotNull);
    expect(edited.text, '고친 첫 자막');
    expect(edited.start, first.start);
    expect(edited.end, first.end);
    final other = byId[second.id]!;
    expect(other.hasSameLookAs(edited), isTrue, reason: 'look applied to all');
    expect(other.offset, edited.offset);
    expect(other.fontSize, edited.fontSize);
    expect(other.rotation, edited.rotation);
    expect(other.text, '두 번째 자막');
    expect(other.start, second.start);
    await screenshot(tester, 'tb2_after');

    // One undo step takes "apply to all" back.
    await undo(tester);
    await settle(tester, const Duration(seconds: 2));
    final undone = (await loadSaved(id)).overlays.firstWhere(
      (o) => o.id == second.id,
    );
    expect(undone.hasSameLookAs(second), isTrue);
    expect(undone.offset, second.offset);
  });

  testWidgets('AC5 silent video and recording lane: a chip each', (
    tester,
  ) async {
    final tone = await fixtures.tone(seconds: 2);
    final id = await createProject(
      [await fixtures.silentVideo()],
      edit: (p) {
        File(tone).copySync('${p.projectDir}/recording_it.m4a');
        p.musicTracks.add(
          ProjectMusic(
            title: 'Voice',
            fileName: 'recording_it.m4a',
            fileDuration: const Duration(seconds: 2),
            clipDuration: const Duration(seconds: 2),
            source: MusicSource.local,
          ),
        );
      },
    );
    await openSavedProject(tester, id);
    await panPlayheadTo(tester, 0);
    final recordingChip = find.byKey(
      const Key('timeline-auto-captions-recording'),
    );
    await pumpUntil(
      tester,
      () => recordingChip.evaluate().isNotEmpty,
      reason: 'chip on the recording lane',
    );
    await settle(tester, const Duration(seconds: 2));
    expect(chip, findsOneWidget, reason: 'scene captions need no sound');
    await screenshot(tester, 'ac5_recording_chip');

    // Tapping it opens the same confirm sheet.
    await tester.tap(recordingChip);
    await pumpUntil(
      tester,
      () => sheet.evaluate().isNotEmpty,
      reason: 'sheet from the recording chip',
    );
    expect(
      find.byKey(const Key('caption-mode')),
      findsNothing,
      reason: 'recordings are speech only',
    );
    await tester.tapAt(const Offset(20, 120));
    await settle(tester, const Duration(milliseconds: 600));
  });

  testWidgets('AC6 caption style picked in the text panel', (tester) async {
    final id = await createProject([
      await fixtures.solidVideo(
        'ac_red_portrait.mp4',
        color: 'red',
        width: 720,
        height: 1280,
      ),
    ]);
    await openSavedProject(tester, id);
    await panPlayheadTo(tester, 0);
    await pumpUntil(
      tester,
      () => chip.evaluate().isNotEmpty,
      reason: 'chip for a clip with sound',
    );
    await tester.tap(chip);
    await pumpUntil(
      tester,
      () => sheet.evaluate().isNotEmpty,
      reason: 'confirm sheet',
    );
    await settle(tester, const Duration(milliseconds: 400));

    // Language always starts at auto-detect, even after AC3 picked 한국어.
    expect(
      tester
          .widget<DropdownButtonFormField<String>>(
            find.byKey(const Key('auto-captions-language')),
          )
          .initialValue,
      'auto',
    );
    final styleButton = find.byKey(const Key('auto-captions-setup'));
    String styleLabel() => tester
        .widget<Text>(
          find.descendant(of: styleButton, matching: find.byType(Text)).last,
        )
        .data!;
    final before = styleLabel();
    await tester.tap(styleButton);
    final openStyle = find.byKey(const Key('caption-setup-style'));
    await pumpUntil(
      tester,
      () => openStyle.evaluate().isNotEmpty,
      reason: 'range and style screen',
    );
    await settle(tester, const Duration(milliseconds: 600));
    await tester.tap(openStyle);
    final picker = find.byKey(const Key('caption-style-panel'));
    await pumpUntil(
      tester,
      () => picker.evaluate().isNotEmpty,
      reason: 'text panel picker',
    );
    final tiles = find.descendant(
      of: picker,
      matching: find.byType(EditorDockTile),
    );
    await pumpUntil(
      tester,
      () => tiles.evaluate().length > 2,
      reason: 'effect tiles loaded',
      timeout: const Duration(seconds: 20),
    );
    // Same tabs as the editor: text effects + text templates.
    expect(
      find.descendant(of: picker, matching: find.byType(EditorDockTabLabel)),
      findsNWidgets(2),
    );
    await screenshot(tester, 'ac6_picker_before');
    await tester.tap(tiles.at(2));
    await settle(tester, const Duration(seconds: 3));
    await screenshot(tester, 'ac6_picker_after');
    // Text templates are offered too.
    await tester.tap(
      find
          .descendant(of: picker, matching: find.byType(EditorDockTabLabel))
          .last,
    );
    await settle(tester, const Duration(seconds: 1));
    await pumpUntil(
      tester,
      () => tiles.evaluate().length > 1,
      reason: 'template tiles',
      timeout: const Duration(seconds: 20),
    );
    await tester.tap(tiles.at(0));
    await settle(tester, const Duration(seconds: 3));
    await screenshot(tester, 'ac6_picker_template');
    await tester.tap(
      find.descendant(of: picker, matching: find.byIcon(Icons.close_rounded)),
    );
    await pumpUntil(
      tester,
      () => picker.evaluate().isEmpty,
      reason: 'picker closes',
    );
    await tester.tap(find.byKey(const Key('caption-range-done')));
    await pumpUntil(
      tester,
      () => sheet.evaluate().isNotEmpty,
      reason: 'sheet again',
    );
    await settle(tester, const Duration(milliseconds: 600));
    expect(styleLabel(), isNot(before), reason: 'picked look on the button');
    await screenshot(tester, 'ac6_sheet');
    // Dismiss without starting (choices are saved only on start).
    await tester.tapAt(const Offset(20, 120));
    await settle(tester, const Duration(milliseconds: 600));
  });

  testWidgets('AC7 auto captions paid with credits', (tester) async {
    const hostPath = String.fromEnvironment('IT_SPEECH_KO');
    if (hostPath.isEmpty) {
      markTestSkipped('IT_SPEECH_KO not set');
      return;
    }
    final tmp = await getTemporaryDirectory();
    final input = File(p.join(tmp.path, 'speech_ko_credits.mp4'));
    if (hostPath.startsWith('http')) {
      final req = await HttpClient().getUrl(Uri.parse(hostPath));
      await (await req.close()).pipe(input.openWrite());
    } else {
      await File(hostPath).copy(input.path);
    }
    final id = await createProject([input.path]);
    await openSavedProject(tester, id);
    await panPlayheadTo(tester, 0);
    await pumpUntil(
      tester,
      () => chip.evaluate().isNotEmpty,
      reason: 'chip for a clip with sound',
    );
    await tester.tap(chip);
    await pumpUntil(
      tester,
      () => sheet.evaluate().isNotEmpty,
      reason: 'confirm sheet',
    );
    await settle(tester, const Duration(milliseconds: 600));

    final credits = CreditService.instance;
    final cost = credits.featureCost('auto_captions');
    // ignore: avoid_print
    print('AC7 cost=$cost balance=${credits.balance}');
    if (cost == 0) {
      markTestSkipped('server has no auto captions cost yet (not deployed)');
      return;
    }
    final payButton = find.byKey(const Key('auto-captions-start-credits'));
    await screenshot(tester, 'ac7_sheet');
    expect(payButton, findsOneWidget, reason: 'credits button always shown');
    if (credits.balance < cost) {
      // Short: tapping explains (plan offer or refill note), no charge.
      await tester.tap(payButton);
      await pumpUntil(
        tester,
        () => find
            .byKey(const Key('auto-captions-credits-short'))
            .evaluate()
            .isNotEmpty,
        reason: 'short on credits dialog',
      );
      await screenshot(tester, 'ac7_short');
      expect(
        find.byKey(const Key('auto-captions-short-close')),
        findsOneWidget,
      );
      // Dismiss the dialog, then the sheet, without starting a run.
      await tester.tapAt(const Offset(20, 120));
      await settle(tester, const Duration(milliseconds: 600));
      await tester.tapAt(const Offset(20, 120));
      await settle(tester, const Duration(milliseconds: 600));
      markTestSkipped('balance ${credits.balance} < cost $cost');
      return;
    }
    final before = credits.balance;
    expect(
      find.byKey(const Key('auto-captions-start')),
      findsOneWidget,
      reason: 'ad stays available',
    );
    await tester.tap(payButton);
    final progress = find.byKey(const Key('auto-captions-progress'));
    await pumpUntil(
      tester,
      () => progress.evaluate().isNotEmpty,
      reason: 'progress dialog',
    );
    await pumpUntil(
      tester,
      () => progress.evaluate().isEmpty,
      reason: 'captions done',
      timeout: const Duration(minutes: 2),
    );
    await settle(tester, const Duration(seconds: 2));
    final saved = await loadSaved(id);
    expect(saved.overlays.where((o) => !o.isSticker), isNotEmpty);
    expect(credits.balance, before - cost, reason: 'charged once');
  });

  testWidgets('AC2 photo-only timeline shows the chip', (tester) async {
    final id = await createProject([await fixtures.portraitPhoto()]);
    await openSavedProject(tester, id);
    await panPlayheadTo(tester, 0);
    expect(chip, findsOneWidget);
    expect(pinned, findsNothing);
  });

  testWidgets('AC3 Korean speech becomes bottom captions', (tester) async {
    // Simulator apps can read host paths: pass the clip with
    // --dart-define=IT_SPEECH_KO=/abs/path/speech_ko.mp4 (or an http URL).
    const hostPath = String.fromEnvironment('IT_SPEECH_KO');
    if (hostPath.isEmpty) {
      markTestSkipped('IT_SPEECH_KO not set');
      return;
    }
    final tmp = await getTemporaryDirectory();
    final input = File(p.join(tmp.path, 'speech_ko.mp4'));
    if (hostPath.startsWith('http')) {
      // Android: the host serves it (emulator reaches the Mac at 10.0.2.2).
      final req = await HttpClient().getUrl(Uri.parse(hostPath));
      final res = await req.close();
      await res.pipe(input.openWrite());
    } else {
      await File(hostPath).copy(input.path);
    }
    final id = await createProject([input.path]);
    await openSavedProject(tester, id);
    await panPlayheadTo(tester, 0);

    await tester.tap(chip);
    await pumpUntil(
      tester,
      () => sheet.evaluate().isNotEmpty,
      reason: 'confirm sheet',
    );
    await settle(tester, const Duration(milliseconds: 400));
    // Pick the spoken language (more accurate than auto-detect).
    await tester.tap(find.byKey(const Key('auto-captions-language')));
    await settle(tester, const Duration(milliseconds: 500));
    await tester.tap(find.text('한국어').last);
    await settle(tester, const Duration(milliseconds: 500));
    await screenshot(tester, 'ac3_options');
    await tester.tap(find.byKey(const Key('auto-captions-start')));
    final progress = find.byKey(const Key('auto-captions-progress'));
    await pumpUntil(
      tester,
      () => progress.evaluate().isNotEmpty,
      reason: 'progress dialog',
    );
    await screenshot(tester, 'ac3_progress');
    await pumpUntil(
      tester,
      () => progress.evaluate().isEmpty,
      reason: 'recognition finished',
      timeout: const Duration(minutes: 2),
    );
    await settle(tester, const Duration(seconds: 2));

    final saved = await loadSaved(id);
    final captions = saved.overlays.where((o) => !o.isSticker).toList();
    expect(captions, isNotEmpty, reason: 'captions added');
    final all = captions.map((o) => o.text).join(' ');
    // ignore: avoid_print
    print('AC3 captions(${captions.length}): $all');
    // ignore: avoid_print
    print(
      'AC3 times: ${captions.map((o) => '${o.start.inMilliseconds}-${o.end.inMilliseconds}').join(', ')} '
      'segments=${saved.segments.map((s) => '${s.start.inMilliseconds}-${s.end.inMilliseconds}').join(',')}',
    );
    expect(all, contains('제주'));
    for (final o in captions) {
      expect(o.offset.dy, greaterThan(0.4), reason: 'placed at the bottom');
      expect(o.end, greaterThan(o.start));
      expect(
        o.end.inMilliseconds,
        lessThanOrEqualTo(14100),
        reason:
            'times ${captions.map((c) => '${c.start.inMilliseconds}-${c.end.inMilliseconds}').join(' ')} '
            'segs ${saved.segments.map((s) => '${s.start.inMilliseconds}-${s.end.inMilliseconds}').join(' ')}',
      );
    }
    await panPlayheadTo(tester, captions.first.start.inMilliseconds + 300);
    await screenshot(tester, 'ac3_caption');
  });

  testWidgets('AC9 quiet sound still gets the chip', (tester) async {
    final id = await createProject([await fixtures.quietVideo()]);
    await openSavedProject(tester, id);
    await panPlayheadTo(tester, 0);
    await pumpUntil(
      tester,
      () => chip.evaluate().isNotEmpty,
      reason: 'any audio track counts, however quiet',
    );
    await screenshot(tester, 'ac9_quiet');
  });

  testWidgets('AC8 saved free run skips the ad and is used up', (tester) async {
    const hostPath = String.fromEnvironment('IT_SPEECH_KO');
    if (hostPath.isEmpty) {
      markTestSkipped('IT_SPEECH_KO not set');
      return;
    }
    final tmp = await getTemporaryDirectory();
    final input = File(p.join(tmp.path, 'speech_ko_pass.mp4'));
    if (hostPath.startsWith('http')) {
      final req = await HttpClient().getUrl(Uri.parse(hostPath));
      await (await req.close()).pipe(input.openWrite());
    } else {
      await File(hostPath).copy(input.path);
    }
    final id = await createProject([input.path]);
    await AutoCaptionPass.grant();
    await openSavedProject(tester, id);
    await panPlayheadTo(tester, 0);
    await pumpUntil(
      tester,
      () => chip.evaluate().isNotEmpty,
      reason: 'chip for a clip with sound',
    );
    await tester.tap(chip);
    await pumpUntil(
      tester,
      () => sheet.evaluate().isNotEmpty,
      reason: 'confirm sheet',
    );
    await settle(tester, const Duration(milliseconds: 600));
    final passButton = find.byKey(const Key('auto-captions-start-pass'));
    expect(passButton, findsOneWidget);
    expect(find.byKey(const Key('auto-captions-start')), findsNothing);
    expect(find.byKey(const Key('auto-captions-start-credits')), findsNothing);
    await screenshot(tester, 'ac8_pass_sheet');
    await tester.tap(passButton);
    final progress = find.byKey(const Key('auto-captions-progress'));
    await pumpUntil(
      tester,
      () => progress.evaluate().isNotEmpty,
      reason: 'progress dialog',
    );
    await pumpUntil(
      tester,
      () => progress.evaluate().isEmpty,
      reason: 'captions done',
      timeout: const Duration(minutes: 2),
    );
    await settle(tester, const Duration(seconds: 2));
    final saved = await loadSaved(id);
    expect(saved.overlays.where((o) => !o.isSticker), isNotEmpty);
    expect(await AutoCaptionPass.has(), isFalse, reason: 'pass used up');
  });

  testWidgets('AC10 clip split mid-speech: captions on both sides', (
    tester,
  ) async {
    const hostPath = String.fromEnvironment('IT_SPEECH_KO');
    if (hostPath.isEmpty) {
      markTestSkipped('IT_SPEECH_KO not set');
      return;
    }
    final tmp = await getTemporaryDirectory();
    final input = File(p.join(tmp.path, 'speech_ko_split.mp4'));
    if (hostPath.startsWith('http')) {
      final req = await HttpClient().getUrl(Uri.parse(hostPath));
      await (await req.close()).pipe(input.openWrite());
    } else {
      await File(hostPath).copy(input.path);
    }
    // One clip cut in two at 7 s (as the split button leaves it).
    final id = await createProject(
      [input.path],
      edit: (proj) {
        final s = proj.segments.single;
        const cut = Duration(seconds: 7);
        proj.segments
          ..clear()
          ..add(s.copyWith(end: cut))
          ..add(ClipSegment(mediaId: s.mediaId, start: cut, end: s.end));
      },
    );
    await openSavedProject(tester, id);
    await panPlayheadTo(tester, 0);
    await pumpUntil(
      tester,
      () => chip.evaluate().isNotEmpty,
      reason: 'chip for a clip with sound',
    );
    await tester.tap(chip);
    await pumpUntil(
      tester,
      () => sheet.evaluate().isNotEmpty,
      reason: 'confirm sheet',
    );
    await settle(tester, const Duration(milliseconds: 600));
    await tester.tap(find.byKey(const Key('auto-captions-start')));
    final progress = find.byKey(const Key('auto-captions-progress'));
    await pumpUntil(
      tester,
      () => progress.evaluate().isNotEmpty,
      reason: 'progress dialog',
    );
    await pumpUntil(
      tester,
      () => progress.evaluate().isEmpty,
      reason: 'captions done',
      timeout: const Duration(minutes: 2),
    );
    await settle(tester, const Duration(seconds: 2));
    final saved = await loadSaved(id);
    final captions = saved.overlays.where((o) => !o.isSticker).toList()
      ..sort((a, b) => a.start.compareTo(b.start));
    // ignore: avoid_print
    print(
      'AC10 segs=${saved.segments.map((s) => '${s.start.inMilliseconds}-${s.end.inMilliseconds}').join(',')} '
      'captions=${captions.map((o) => '${o.start.inMilliseconds}-${o.end.inMilliseconds} ${o.text}').join(' | ')}',
    );
    expect(captions, isNotEmpty);
    expect(
      captions.where((o) => o.start >= const Duration(seconds: 8)),
      isNotEmpty,
      reason: 'speech after the cut gets captions too',
    );
  });
}

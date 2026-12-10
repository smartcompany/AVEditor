import 'dart:io';

import 'package:flutter/widgets.dart';
import 'package:path/path.dart' as p;
import 'package:path_provider/path_provider.dart';
import 'package:flutter_test/flutter_test.dart';

import 'support/fixtures.dart';
import 'support/harness.dart';

/// TEST_CASES.md AC1: the "자동 자막" chip sits before the first clip with
/// its whole label, opens its sheet, and simply hides once scrolled away.
/// AC2: a photo-only timeline has nothing to transcribe, so no chip.
/// AC3: real recognition — Korean speech becomes plain text clips at the
/// bottom through the server (Gemini). Needs `--dart-define=IT_SPEECH_KO=`
/// (host mp4 path or http URL), `IT_SKIP_CAPTION_AD=true` (a native ad can't
/// be tapped through) and, before the route is deployed,
/// `CAPTIONS_BASE_URL=http://localhost:3000` with the server running.
void main() {
  initBinding();
  late Fixtures fixtures;

  setUpAll(() async {
    await ensureFirebase();
    fixtures = await Fixtures.create();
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
    await pumpUntil(tester, () => sheet.evaluate().isNotEmpty,
        reason: 'sheet opens from the chip');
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

  testWidgets('AC2 photo-only timeline shows no chip', (tester) async {
    final id = await createProject([await fixtures.portraitPhoto()]);
    await openSavedProject(tester, id);
    await panPlayheadTo(tester, 0);
    expect(chip, findsNothing);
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
    await pumpUntil(tester, () => sheet.evaluate().isNotEmpty,
        reason: 'confirm sheet');
    await settle(tester, const Duration(milliseconds: 400));
    // Pick the spoken language (more accurate than auto-detect).
    await tester.tap(find.byKey(const Key('auto-captions-language')));
    await settle(tester, const Duration(milliseconds: 500));
    await tester.tap(find.text('한국어').last);
    await settle(tester, const Duration(milliseconds: 500));
    await screenshot(tester, 'ac3_options');
    await tester.tap(find.byKey(const Key('auto-captions-start')));
    final progress = find.byKey(const Key('auto-captions-progress'));
    await pumpUntil(tester, () => progress.evaluate().isNotEmpty,
        reason: 'progress dialog');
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
    print('AC3 times: ${captions.map((o) => '${o.start.inMilliseconds}-${o.end.inMilliseconds}').join(', ')} '
        'segments=${saved.segments.map((s) => '${s.start.inMilliseconds}-${s.end.inMilliseconds}').join(',')}');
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
}

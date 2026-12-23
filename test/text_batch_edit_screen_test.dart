import 'package:aveditor/l10n/app_localizations.dart';
import 'package:aveditor/models/text_overlay.dart';
import 'package:aveditor/screens/text_batch_edit_screen.dart';
import 'package:aveditor/widgets/caption_style_picker.dart';
import 'package:aveditor/widgets/text_studio_panel.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  for (final toAll in [false, true]) {
    testWidgets(
      'style button restyles ${toAll ? 'all texts' : 'one text'}',
      (tester) => _run(tester, toAll: toAll),
    );
  }
}

Future<void> _run(WidgetTester tester, {required bool toAll}) async {
  tester.view.physicalSize = const Size(1170, 2532);
  tester.view.devicePixelRatio = 3;
  addTearDown(tester.view.reset);
  final a = TextOverlay(
    text: 'first',
    start: Duration.zero,
    end: const Duration(seconds: 1),
  );
  final b = TextOverlay(
    text: 'second',
    start: const Duration(seconds: 1),
    end: const Duration(seconds: 2),
  );
  final sticker = TextOverlay(
    text: 'sticker',
    kind: OverlayKind.sticker,
    start: Duration.zero,
    end: const Duration(seconds: 1),
    lane: 1,
  );
  Map<String, TextOverlay>? result;
  await tester.pumpWidget(
    MaterialApp(
      localizationsDelegates: AppLocalizations.localizationsDelegates,
      supportedLocales: AppLocalizations.supportedLocales,
      home: Builder(
        builder: (context) => TextButton(
          onPressed: () async => result = await Navigator.of(context).push(
            MaterialPageRoute<Map<String, TextOverlay>>(
              builder: (_) => TextBatchEditScreen(
                overlays: [a, b, sticker],
                onNarration: null,
              ),
            ),
          ),
          child: const Text('open'),
        ),
      ),
    ),
  );
  Future<void> settle() async {
    for (var i = 0; i < 10; i++) {
      await tester.pump(const Duration(milliseconds: 100));
    }
  }

  await tester.tap(find.text('open'));
  await settle();
  await tester.enterText(find.byKey(Key('text-batch-field-${a.id}')), 'new');
  await tester.tap(find.byKey(Key('text-batch-style-${a.id}')));
  await settle();

  final panel = tester.widget<TextStudioPanel>(find.byType(TextStudioPanel));
  expect(panel.overlay.text, 'new', reason: 'previews the typed words');
  // A scrolling template: sample words and a longer duration.
  panel.onChanged(
    panel.overlay.copyWith(
      color: Colors.red,
      text: 'Hello',
      end: const Duration(seconds: 18),
    ),
  );
  await settle();
  // Ticked: every text at once. Unticked again: only the tapped one.
  final allBox = find.byKey(const Key('text-style-apply-all'));
  await tester.tap(allBox);
  await settle();
  Color look(TextOverlay o) => tester
      .widget<TextStyleButton>(find.byKey(Key('text-batch-style-${o.id}')))
      .overlay
      .color;
  expect(look(b), Colors.red, reason: 'list updates behind the sheet');
  if (!toAll) {
    await tester.tap(allBox);
    await settle();
    expect(look(b), Colors.white);
  }
  final close = find.byIcon(Icons.close_rounded);
  expect(close, findsOneWidget);
  expect(
    tester.getRect(close).left,
    greaterThanOrEqualTo(tester.getRect(allBox).right),
    reason: 'checkbox sits left of the X',
  );
  expect(
    tester.getRect(close).bottom,
    lessThan(tester.getRect(find.byType(TextStudioPanel)).top),
    reason: 'X at the top of the sheet',
  );
  await tester.tap(close);
  await settle();
  await tester.tap(find.byKey(const Key('text-batch-save')));
  await settle();

  expect(result!.keys, [a.id, if (toAll) b.id]);
  expect(result![a.id]!.color, Colors.red);
  expect(result![a.id]!.text, 'new');
  expect(result![a.id]!.end, a.end);
  if (toAll) {
    expect(result![b.id]!.color, Colors.red);
    expect(result![b.id]!.text, 'second');
    expect(result![b.id]!.start, b.start);
    expect(result![b.id]!.end, b.end);
  }

  // Let the style catalog's network timeouts run out.
  await tester.pump(const Duration(minutes: 1));
}

import 'package:aveditor/l10n/app_localizations.dart';
import 'package:aveditor/models/text_overlay.dart';
import 'package:aveditor/screens/text_batch_edit_screen.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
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

  Future<TextBatchEditResult? Function()> open(
    WidgetTester tester, {
    CaptionReview? review,
    List<TextOverlay>? overlays,
  }) async {
    tester.view.physicalSize = const Size(1170, 2532);
    tester.view.devicePixelRatio = 3;
    addTearDown(tester.view.reset);
    TextBatchEditResult? result;
    await tester.pumpWidget(
      MaterialApp(
        localizationsDelegates: AppLocalizations.localizationsDelegates,
        supportedLocales: AppLocalizations.supportedLocales,
        home: Builder(
          builder: (context) => TextButton(
            onPressed: () async => result = await Navigator.of(context).push(
              MaterialPageRoute<TextBatchEditResult>(
                builder: (_) => TextBatchEditScreen(
                  overlays: overlays ?? [a, b, sticker],
                  review: review,
                ),
              ),
            ),
            child: const Text('open'),
          ),
        ),
      ),
    );
    await tester.tap(find.text('open'));
    await tester.pumpAndSettle();
    return () => result;
  }

  testWidgets('save pops with the new words', (tester) async {
    final result = await open(tester);
    await tester.enterText(find.byKey(Key('text-batch-field-${a.id}')), 'new');
    await tester.pump();
    await tester.tap(find.byKey(const Key('text-batch-save')));
    await tester.pumpAndSettle();
    expect(result()!.editId, isNull);
    expect(result()!.changes.keys, [a.id]);
    expect(result()!.changes[a.id]!.text, 'new');
    expect(result()!.changes[a.id]!.end, a.end);
  });

  testWidgets('style button pops to edit that text on the video', (
    tester,
  ) async {
    final result = await open(tester);
    await tester.enterText(find.byKey(Key('text-batch-field-${a.id}')), 'new');
    await tester.pump();
    await tester.tap(find.byKey(Key('text-batch-style-${b.id}')));
    await tester.pumpAndSettle();
    expect(find.byKey(const Key('text-batch-edit')), findsNothing);
    expect(result()!.editId, b.id);
    expect(result()!.applyToAll, isFalse);
    expect(result()!.changes[a.id]!.text, 'new', reason: 'typed words kept');
  });

  testWidgets('the button on top moves all, starting from the first', (
    tester,
  ) async {
    final result = await open(tester);
    await tester.enterText(find.byKey(Key('text-batch-field-${b.id}')), 'new');
    await tester.pump();
    await tester.tap(find.byKey(const Key('text-batch-move-all')));
    await tester.pumpAndSettle();
    expect(result()!.editId, a.id);
    expect(result()!.applyToAll, isTrue);
    expect(result()!.changes[b.id]!.text, 'new', reason: 'typed words kept');
  });

  testWidgets('a single text has nothing to move along', (tester) async {
    await open(tester, overlays: [a, sticker]);
    expect(find.byKey(const Key('text-batch-move-all')), findsNothing);
  });

  for (final written in [true, false]) {
    testWidgets('after captions ${written ? 'AI wrote' : 'of speech'}: '
        'check, then ${written ? 'voice or finish' : 'done'}', (tester) async {
      final result = await open(
        tester,
        review: CaptionReview(doneText: 'Added 2', offerNarration: written),
      );
      expect(find.text('Check captions'), findsOneWidget);
      expect(find.textContaining('Added 2'), findsOneWidget);
      expect(find.byKey(const Key('text-batch-save')), findsNothing);
      expect(
        find.byKey(const Key('text-batch-narration')),
        written ? findsOneWidget : findsNothing,
      );
      await tester.enterText(
        find.byKey(Key('text-batch-field-${a.id}')),
        'new',
      );
      await tester.pump();
      await tester.tap(find.text(written ? 'Finish here' : 'Done'));
      await tester.pumpAndSettle();
      expect(find.byKey(const Key('text-batch-edit')), findsNothing);
      expect(result()!.changes[a.id]!.text, 'new', reason: 'edits are kept');
      expect(result()!.narrate, isFalse);
    });
  }

  testWidgets('the voice after captions reads the words as changed', (
    tester,
  ) async {
    final result = await open(
      tester,
      review: const CaptionReview(doneText: 'Added 2', offerNarration: true),
    );
    await tester.enterText(find.byKey(Key('text-batch-field-${a.id}')), 'new');
    await tester.pump();
    await tester.tap(find.byKey(const Key('text-batch-narration')));
    await tester.pumpAndSettle();
    expect(find.byKey(const Key('text-batch-edit')), findsNothing);
    expect(result()!.narrate, isTrue);
    expect(result()!.changes[a.id]!.text, 'new');
  });

  testWidgets('opened from the timeline it is about the words only', (
    tester,
  ) async {
    await open(tester);
    expect(find.text('Edit text'), findsOneWidget);
    expect(find.byKey(const Key('text-batch-narration')), findsNothing);
  });
}

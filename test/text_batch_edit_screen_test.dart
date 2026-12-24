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

  Future<TextBatchEditResult? Function()> open(WidgetTester tester) async {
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
    expect(result()!.changes[a.id]!.text, 'new', reason: 'typed words kept');
  });
}

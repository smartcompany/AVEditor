import 'package:aveditor/l10n/app_localizations.dart';
import 'package:aveditor/screens/gallery_picker_screen.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

import 'support/harness.dart';

/// iOS: tapping a tile picks it (tray + count), tapping again or the tray
/// thumbnail drops it, and the corner button / long press open the preview.
/// Needs Photos access and a non-empty library on the simulator.
void main() {
  initBinding();

  testWidgets('I2 tap picks, corner button and long press preview', (
    tester,
  ) async {
    await ensureFirebase();
    await tester.pumpWidget(
      MaterialApp(
        locale: const Locale('ko'),
        localizationsDelegates: AppLocalizations.localizationsDelegates,
        supportedLocales: AppLocalizations.supportedLocales,
        home: Builder(
          builder: (context) => Scaffold(
            body: Center(
              child: ElevatedButton(
                onPressed: () => GalleryPickerScreen.open(
                  context,
                  mode: GalleryPickerMode.editorImport,
                ),
                child: const Text('open'),
              ),
            ),
          ),
        ),
      ),
    );
    await tester.tap(find.text('open'));
    final preview0 = find.byKey(const ValueKey('gallery-preview-0'));
    final preview1 = find.byKey(const ValueKey('gallery-preview-1'));
    await pumpUntil(
      tester,
      () => preview1.evaluate().isNotEmpty,
      reason: 'two tiles in the grid',
    );
    await settle(tester, const Duration(seconds: 1));
    final tray = find.byKey(const Key('gallery-selected-tray'));
    expect(tray, findsNothing);

    final trayItems = find.byWidgetPredicate(
      (w) =>
          w.key is ValueKey<String> &&
          (w.key! as ValueKey<String>).value.startsWith('gallery-tray-'),
    );

    // Tap the middle of tile 0, then tile 1: both picked, in order.
    final r0 = tester.getRect(preview0);
    final tileSide = tester.getSize(find.byType(GridView)).width / 3;
    final centre0 = Offset(r0.right - tileSide / 2, r0.bottom - tileSide / 2);
    final r1 = tester.getRect(preview1);
    final centre1 = Offset(r1.right - tileSide / 2, r1.bottom - tileSide / 2);
    await tester.tapAt(centre0);
    await settle(tester, const Duration(milliseconds: 400));
    await tester.tapAt(centre1);
    await settle(tester, const Duration(milliseconds: 400));
    expect(tray, findsOneWidget);
    expect(
      trayItems,
      findsNWidgets(2),
    );
    await screenshot(tester, 'I2_two_picked');

    // Tap tile 1 again: dropped.
    await tester.tapAt(centre1);
    await settle(tester, const Duration(milliseconds: 400));
    expect(
      trayItems,
      findsOneWidget,
    );

    // Tray thumbnail drops the last one: tray disappears.
    await tester.tap(
      trayItems.first,
    );
    await settle(tester, const Duration(milliseconds: 400));
    expect(tray, findsNothing);

    // Corner button opens the preview without picking.
    await tester.tap(preview0);
    await pumpUntil(
      tester,
      () => find.byIcon(Icons.close).evaluate().isNotEmpty,
      reason: 'preview from the corner button',
    );
    await settle(tester, const Duration(seconds: 1));
    await screenshot(tester, 'I2_preview');
    await tester.tap(find.byIcon(Icons.close));
    await settle(tester, const Duration(seconds: 1));
    expect(tray, findsNothing);

    // Long press opens it too.
    await tester.longPressAt(centre1);
    await pumpUntil(
      tester,
      () => find.byIcon(Icons.close).evaluate().isNotEmpty,
      reason: 'preview from a long press',
    );
    await tester.tap(find.byIcon(Icons.close));
    await settle(tester, const Duration(seconds: 1));
    expect(tray, findsNothing);
  });
}

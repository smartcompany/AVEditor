import 'dart:convert';
import 'dart:io';

import 'package:aveditor/l10n/app_localizations.dart';
import 'package:aveditor/models/text_overlay.dart';
import 'package:aveditor/models/text_template_pack.dart';
import 'package:aveditor/services/text_template_pack_service.dart';
import 'package:aveditor/theme/app_theme.dart';
import 'package:aveditor/widgets/editor_dock_chrome.dart';
import 'package:aveditor/widgets/overlay_text_layout.dart';
import 'package:aveditor/widgets/text_entrance.dart';
import 'package:aveditor/widgets/text_studio_panel.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  setUp(
    () => TextTemplatePackService.instance.debugSetCatalogForTest(
      TextTemplatePackCatalog.fromJson(
        jsonDecode(
              File('test/fixtures/text_packs_catalog.json').readAsStringSync(),
            )
            as Map<String, dynamic>,
      ),
    ),
  );

  testWidgets('every template in view moves, none has to be picked first', (
    tester,
  ) async {
    tester.view.physicalSize = const Size(375, 700);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    await tester.pumpWidget(
      MaterialApp(
        theme: AppTheme.dark(),
        localizationsDelegates: AppLocalizations.localizationsDelegates,
        supportedLocales: AppLocalizations.supportedLocales,
        home: Align(
          alignment: Alignment.bottomCenter,
          child: SizedBox(
            height: 320,
            child: TextStudioPanel(
              overlay: TextOverlay(
                text: 'Hi',
                start: Duration.zero,
                end: const Duration(seconds: 2),
              ),
              onChanged: (_) {},
              tabs: const [TextStudioTab.textTemplates],
            ),
          ),
        ),
      ),
    );
    await tester.pump();
    final tiles = find.byType(EditorDockTile);
    expect(tiles, findsAtLeastNWidgets(8));
    TextEntranceState? shown(int i) => tester
        .widgetList<OverlayTextDisplay>(
          find.descendant(
            of: tiles.at(i),
            matching: find.byType(OverlayTextDisplay),
          ),
        )
        .first
        .entrance;

    final count = tiles.evaluate().length;
    final seen = [for (var i = 0; i < count; i++) <Object?>{}];
    for (var ms = 0; ms < 2000; ms += 16) {
      await tester.pump(const Duration(milliseconds: 16));
      for (var i = 0; i < count; i++) {
        seen[i].add(identityHashCode(shown(i)));
      }
    }
    for (final (i, states) in seen.indexed) {
      expect(states.length, greaterThan(5), reason: 'tile $i stands still');
      // Not at the full rate of the screen.
      expect(states.length, lessThan(70), reason: 'tile $i');
    }
    expect(tester.takeException(), isNull);
  });
}

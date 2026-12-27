import 'dart:convert';
import 'dart:io';

import 'package:aveditor/l10n/app_localizations.dart';
import 'package:aveditor/models/text_overlay.dart';
import 'package:aveditor/models/text_template_pack.dart';
import 'package:aveditor/services/text_template_pack_service.dart';
import 'package:aveditor/theme/app_theme.dart';
import 'package:aveditor/widgets/caption_style_picker.dart';
import 'package:aveditor/widgets/text_studio_panel.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

/// "Apply to all texts" has its own row: it used to cover the tabs.
void main() {
  // Loaded already: nothing is fetched.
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

  Future<void> pump(
    WidgetTester tester,
    Locale locale, {
    required double height,
    required VoidCallback onToggle,
  }) async {
    tester.view.physicalSize = const Size(375, 700);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    await tester.pumpWidget(
      MaterialApp(
        locale: locale,
        theme: AppTheme.dark(),
        localizationsDelegates: AppLocalizations.localizationsDelegates,
        supportedLocales: AppLocalizations.supportedLocales,
        home: Align(
          alignment: Alignment.bottomCenter,
          child: SizedBox(
            height: height,
            child: TextStudioPanel(
              overlay: TextOverlay(
                text: 'Hi',
                start: Duration.zero,
                end: const Duration(seconds: 2),
              ),
              onChanged: (_) {},
              onConfirm: () {},
              belowTabs: ApplyToAllCheckbox(
                value: false,
                onChanged: (_) => onToggle(),
              ),
            ),
          ),
        ),
      ),
    );
    await tester.pump();
  }

  final checkbox = find.byKey(const Key('text-style-apply-all'));

  for (final locale in AppLocalizations.supportedLocales) {
    testWidgets('$locale: both tabs in view, checkbox below', (tester) async {
      final l10n = await AppLocalizations.delegate.load(locale);
      var toggled = 0;
      await pump(tester, locale, height: 320, onToggle: () => toggled++);
      expect(tester.takeException(), isNull);
      final close = tester.getRect(find.byType(IconButton));
      final box = tester.getRect(checkbox);
      for (final name in [
        l10n.textStudioTabTemplates,
        l10n.textStudioTabTextTemplates,
      ]) {
        final tab = tester.getRect(find.text(name));
        expect(tab.right, lessThanOrEqualTo(close.left), reason: name);
        expect(tab.bottom, lessThanOrEqualTo(box.top), reason: name);
      }
      expect(box.right, lessThanOrEqualTo(375));
      await tester.tap(checkbox);
      expect(toggled, 1);
    });
  }

  testWidgets('dock dragged down: no overflow', (tester) async {
    for (final height in [30.0, 60.0, 88.0, 120.0]) {
      await pump(tester, const Locale('ko'), height: height, onToggle: () {});
      expect(tester.takeException(), isNull, reason: '$height');
    }
  });
}

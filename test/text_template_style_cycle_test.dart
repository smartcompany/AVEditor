import 'dart:convert';
import 'dart:io';

import 'package:aveditor/l10n/app_localizations.dart';
import 'package:aveditor/models/text_overlay.dart';
import 'package:aveditor/models/text_overlay_style.dart';
import 'package:aveditor/models/text_template_pack.dart';
import 'package:aveditor/services/text_template_pack_service.dart';
import 'package:aveditor/widgets/basic_text_edit_toolbar.dart';
import 'package:aveditor/widgets/overlay_text_layout.dart';
import 'package:aveditor/widgets/text_studio_panel.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

/// The A button over a text template changes only the look; the template
/// (motion, effects) stays. Plain = the template's own look.
void main() {
  late TextTemplatePackCatalog catalog;

  setUp(() {
    catalog = TextTemplatePackCatalog.fromJson(
      jsonDecode(
            File('test/fixtures/text_packs_catalog.json').readAsStringSync(),
          )
          as Map<String, dynamic>,
    );
    TextTemplatePackService.instance.debugSetCatalogForTest(catalog);
  });

  TextOverlay withPack(
    String id, [
    TextOverlayStyle style = TextOverlayStyle.plain,
  ]) => TextOverlay(
    text: 'Hi',
    start: Duration.zero,
    end: const Duration(seconds: 2),
    packItemId: id,
    style: style,
  );

  test('plain keeps the template look; other styles repaint the glyphs', () {
    final pack = catalog.itemById('tpl_pop_up')!;
    expect(resolveOverlayTemplate(withPack(pack.id)), same(pack.style));
    for (final style in [
      TextOverlayStyle.outline,
      TextOverlayStyle.box,
      TextOverlayStyle.boxDim,
    ]) {
      final overlay = withPack(pack.id, style);
      expect(overlayEffectiveBasicStyle(overlay), style);
      expect(
        resolveOverlayTemplate(overlay).id,
        templateForBasicStyle(style).id,
      );
    }
  });

  test('multi-slot templates keep their own look', () {
    final overlay = withPack('tpl_chat_message', TextOverlayStyle.box);
    expect(overlayPackAllowsStyleCycle(overlay), isFalse);
    expect(overlayEffectiveBasicStyle(overlay), TextOverlayStyle.plain);
    expect(
      resolveOverlayTemplate(overlay),
      same(catalog.itemById('tpl_chat_message')!.style),
    );
  });

  Future<ValueNotifier<TextOverlay>> pumpToolbar(
    WidgetTester tester,
    TextOverlay start,
  ) async {
    final overlay = ValueNotifier(start);
    await tester.pumpWidget(
      MaterialApp(
        locale: const Locale('en'),
        localizationsDelegates: AppLocalizations.localizationsDelegates,
        supportedLocales: AppLocalizations.supportedLocales,
        home: Scaffold(
          body: Align(
            alignment: Alignment.bottomCenter,
            child: ValueListenableBuilder<TextOverlay>(
              valueListenable: overlay,
              builder: (context, value, _) => BasicTextEditToolbar(
                overlay: value,
                onChanged: (next) => overlay.value = next,
              ),
            ),
          ),
        ),
      ),
    );
    return overlay;
  }

  testWidgets('A button cycles the look and keeps the template', (
    tester,
  ) async {
    final overlay = await pumpToolbar(tester, withPack('tpl_pop_up'));
    final seen = <TextOverlayStyle>[];
    for (var i = 0; i < 4; i++) {
      await tester.tap(find.byIcon(Icons.sync));
      await tester.pump();
      expect(overlay.value.packItemId, 'tpl_pop_up');
      seen.add(overlay.value.style);
    }
    expect(seen, [
      TextOverlayStyle.outline,
      TextOverlayStyle.box,
      TextOverlayStyle.boxDim,
      TextOverlayStyle.plain,
    ]);
  });

  testWidgets('A button leaves a multi-slot template alone', (tester) async {
    final overlay = await pumpToolbar(tester, withPack('tpl_chat_message'));
    await tester.tap(find.byIcon(Icons.sync));
    await tester.pump();
    expect(overlay.value.packItemId, 'tpl_chat_message');
    expect(overlay.value.style, TextOverlayStyle.plain);
  });

  testWidgets('re-tapping the applied template keeps the look, replays it', (
    tester,
  ) async {
    tester.view.physicalSize = const Size(430, 900);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    final styled = withPack(
      'tpl_pop_up',
      TextOverlayStyle.box,
    ).copyWith(fontFamily: 'gaegu', color: Colors.yellow);
    final changes = <TextOverlay>[];
    final replays = <String>[];
    await tester.pumpWidget(
      MaterialApp(
        locale: const Locale('en'),
        localizationsDelegates: AppLocalizations.localizationsDelegates,
        supportedLocales: AppLocalizations.supportedLocales,
        home: Scaffold(
          body: SizedBox(
            height: 420,
            child: TextStudioPanel(
              overlay: styled,
              onChanged: changes.add,
              onPackPicked: replays.add,
              tabs: const [TextStudioTab.textTemplates],
            ),
          ),
        ),
      ),
    );
    await tester.pump();
    final title = catalog.itemById('tpl_pop_up')!.title;
    await tester.tap(find.text(title).first);
    await tester.pump();
    expect(changes, isEmpty);
    expect(replays, [styled.id]);
  });

  test('another template or effect drops every edit of the last one', () {
    final edited = withPack('pack_journal', TextOverlayStyle.box).copyWith(
      fontFamily: 'gaegu',
      color: const Color(0xFF123456),
      colorPicked: true,
      animationId: 'typewriter',
    );
    for (final item in catalog.allItems) {
      final next = TextStudioPanelState.withPackLook(edited, item);
      expect(next.packItemId, item.id);
      expect(next.style, TextOverlayStyle.plain, reason: item.id);
      expect(next.fontFamily, item.style.preferredFontId, reason: item.id);
      expect(next.animationId, isNull, reason: item.id);
      // Color Pop names no text color of its own: white, like its tile.
      expect(
        next.color,
        item.style.defaultAccent ?? Colors.white,
        reason: item.id,
      );
      expect(next.color, isNot(edited.color), reason: item.id);
      expect(next.colorPicked, isFalse, reason: item.id);
      expect(next.text, edited.text);
    }
  });

  test('a picked color repaints only the title of a template with lines', () {
    for (final item in catalog.allItems.where((i) => i.hasComposition)) {
      final slots = item.composition!.slots;
      final biggest = slots
          .map((s) => s.fontSizeFactor)
          .reduce((a, b) => a > b ? a : b);
      final fresh = TextStudioPanelState.withPackLook(withPack('x'), item);
      expect(overlayComposition(fresh), same(item.composition));

      // White too, though it is the default color of many templates.
      const picked = Colors.white;
      final saved = TextOverlay.fromJson(
        fresh.copyWith(color: picked, colorPicked: true).toJson(),
      );
      final painted = overlayComposition(saved)!.slots;
      for (var i = 0; i < slots.length; i++) {
        expect(
          painted[i].fillArgb,
          slots[i].fontSizeFactor == biggest
              ? picked.toARGB32()
              : slots[i].fillArgb,
          reason: '${item.id} ${slots[i].id}',
        );
        expect(
          {...painted[i].toJson()}..remove('fillColor'),
          {...slots[i].toJson()}..remove('fillColor'),
        );
      }
    }
  });

  testWidgets('the color tray marks the color as picked', (tester) async {
    final overlay = await pumpToolbar(tester, withPack('tpl_chat_message'));
    expect(overlay.value.colorPicked, isFalse);
    await tester.tap(find.byKey(const ValueKey('basic-text-color-button')));
    await tester.pumpAndSettle();
    final list = find.byKey(const ValueKey('basic-text-color-list'));
    await tester.tapAt(tester.getTopLeft(list) + const Offset(20, 20));
    await tester.pump();
    expect(overlay.value.colorPicked, isTrue);
    expect(overlay.value.packItemId, 'tpl_chat_message');
  });
}

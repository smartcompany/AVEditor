import 'dart:convert';
import 'dart:io';

import 'package:aveditor/models/text_overlay.dart';
import 'package:aveditor/models/text_template_pack.dart';
import 'package:aveditor/services/text_template_pack_service.dart';
import 'package:aveditor/utils/text_preview_stop.dart';
import 'package:flutter_test/flutter_test.dart';

/// A template preview ends with the text still on screen, unless its outro
/// takes the text away.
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

  TextOverlay overlay(int spanMs, {String? pack}) =>
      TextOverlay(
        text: 'Hello',
        start: const Duration(seconds: 2),
        end: Duration(milliseconds: 2000 + spanMs),
        packItemId: pack,
      );

  test('every template without an outro stops with its text on screen', () {
    var moving = 0;
    for (final item in catalog.allItems) {
      for (final spanMs in [300, 1200, 3000, 8000]) {
        final o = overlay(spanMs, pack: item.id);
        final stop = textPreviewStop(o);
        if (stop == null) continue;
        moving++;
        expect(o.isVisibleAt(stop), isTrue, reason: item.id);
      }
    }
    expect(moving, greaterThan(0));
  });

  test('a template with an outro plays it out', () {
    final fade = {
      'durationMs': 600,
      'keys': [
        {'t': 0, 'opacity': 0},
        {'t': 1},
      ],
    };
    final item = TextTemplatePackItem.fromJson({
      'id': 'outro-test',
      'fx': {
        'intro': fade,
        'outro': {
          'durationMs': 600,
          'keys': [
            {'t': 0},
            {'t': 1, 'opacity': 0},
          ],
        },
      },
    });
    TextTemplatePackService.instance.debugSetCatalogForTest(
      TextTemplatePackCatalog(
        version: 1,
        baseUrl: '',
        categories: [
          TextTemplatePackCategory(id: 'templates', title: '', items: [item]),
        ],
      ),
    );
    for (final spanMs in [500, 1200, 3000]) {
      final o = overlay(spanMs, pack: 'outro-test');
      expect(textPreviewStop(o), o.end);
    }
  });

  test('static text has no preview', () {
    expect(textPreviewStop(overlay(3000)), isNull);
  });
}

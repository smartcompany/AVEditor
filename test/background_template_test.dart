import 'dart:convert';
import 'dart:io';

import 'package:aveditor/models/background_template.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  group('BackgroundTemplate.localizedTitle', () {
    final item = BackgroundTemplate.fromJson({
      'id': 'bg_stars',
      'title': '별',
      'titles': {'en': 'Stars', 'ko': '별', 'ja': '星', 'zh': '星星'},
      'imageUrl': 'backgrounds/stars.png',
    });

    test('uses the app language', () {
      expect(item.localizedTitle('ja'), '星');
      expect(item.localizedTitle('zh'), '星星');
      expect(item.localizedTitle('ko'), '별');
    });

    test('unknown language falls back to English', () {
      expect(item.localizedTitle('es'), 'Stars');
    });

    test('old catalog without titles keeps the Korean title', () {
      final old = BackgroundTemplate.fromJson({
        'id': 'bg_stars',
        'title': '별',
        'imageUrl': 'backgrounds/stars.png',
      });
      expect(old.localizedTitle('en'), '별');
    });
  });

  test('bundled catalog has all four languages for every item', () {
    final json =
        jsonDecode(File('assets/backgrounds/catalog.json').readAsStringSync())
            as Map<String, dynamic>;
    final catalog = BackgroundCatalog.fromJson(json);
    expect(catalog.items, isNotEmpty);
    for (final item in catalog.items) {
      for (final lang in ['en', 'ko', 'ja', 'zh']) {
        expect(item.titles[lang], isNotEmpty, reason: '${item.id} $lang');
      }
    }
  });
}

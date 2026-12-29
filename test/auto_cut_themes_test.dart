import 'dart:convert';
import 'dart:typed_data';

import 'package:aveditor/l10n/app_localizations.dart';
import 'package:aveditor/models/auto_cut_theme.dart';
import 'package:aveditor/models/video_effect.dart';
import 'package:aveditor/services/auto_cut/auto_cut_theme_service.dart';
import 'package:aveditor/widgets/auto_cut_controls.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:shared_preferences/shared_preferences.dart';

final Uint8List _png = base64Decode(
  'iVBORw0KGgoAAAANSUhEUgAAAAEAAAABCAYAAAAfFcSJAAAADUlEQVR42mNk+M9QDwADhgGAWjR9awAAAABJRU5ErkJggg==',
);

Map<String, Object?> _theme(String id) => {
  'id': id,
  'titles': {'ko': '한글 $id', 'en': 'English $id'},
  'emoji': '🎬',
  'colors': ['#4FACFE', '#0B5FB8'],
  'musicGenre': 'travel',
  'clipMs': 2400,
  'transitionIds': ['dissolve'],
  'transitionMs': 450,
  'transitionEvery': 1,
};

String _list(int version, List<Object?> items) =>
    jsonEncode({'version': version, 'items': items});

AutoCutThemeService _server(String body, {int status = 200}) =>
    AutoCutThemeService(
      httpClient: MockClient(
        (_) async => http.Response.bytes(utf8.encode(body), status),
      ),
    );

List<String> _ids(AutoCutThemeService service) => [
  for (final theme in service.themes) theme.id,
];

void main() {
  group('AutoCutThemeService', () {
    setUp(() => SharedPreferences.setMockInitialValues({}));

    test('no server and nothing kept: no themes, so no auto cut', () async {
      final service = _server('', status: 503);
      await service.load();
      expect(service.themes, isEmpty);
    });

    test('a theme added on the server shows up in its place', () async {
      final service = _server(_list(2, [_theme('a'), _theme('new')]));
      await service.load();
      expect(_ids(service), ['a', 'new']);
    });

    test('uses the kept list while the server cannot be reached', () async {
      await _server(_list(3, [_theme('a')])).load();
      final offline = _server('', status: 500);
      await offline.load();
      expect(_ids(offline), ['a']);
      final broken = _server('<html>');
      await broken.load();
      expect(_ids(broken), ['a']);
    });

    test(
      'a new version replaces the kept list, the same one does not',
      () async {
        await _server(_list(3, [_theme('a')])).load();
        final same = _server(_list(3, [_theme('b')]));
        await same.load();
        expect(_ids(same), ['a']);
        final next = _server(_list(4, [_theme('b')]));
        await next.load();
        expect(_ids(next), ['b']);
        final offline = _server('', status: 500);
        await offline.load();
        expect(_ids(offline), ['b']);
      },
    );

    test('repeating is per theme, off unless the server says so', () async {
      final service = _server(
        _list(1, [
          _theme('a'),
          {..._theme('b'), 'repeatToMs': 15000},
        ]),
      );
      await service.load();
      expect(
        [for (final theme in service.themes) theme.repeatTo],
        [null, const Duration(seconds: 15)],
      );
    });

    test('a bad entry drops only that theme', () async {
      final service = _server(
        _list(1, [
          _theme('a'),
          {..._theme('b')}..remove('musicGenre'),
          {
            ..._theme('c'),
            'colors': ['red', 'blue'],
          },
          'x',
          _theme('d'),
        ]),
      );
      await service.load();
      expect(_ids(service), ['a', 'd']);
    });
  });

  testWidgets('panel: pick a theme, then edit or export', (tester) async {
    tester.view
      ..physicalSize = const Size(320, 568)
      ..devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    final themes = [
      for (final id in ['a', 'b', 'c', 'd', 'e'])
        AutoCutTheme.tryParse(_theme(id))!,
    ];
    final look = VideoLook.tryParse({
      'id': 'x',
      'titles': {'en': 'X'},
      'matrix': [for (var i = 0; i < 20; i++) i % 6 == 0 ? 1 : 0],
    })!;
    final paid = VideoEffect.tryParse({
      'id': 'p',
      'titles': {'en': 'P'},
      'colors': ['#000000', '#FFFFFF'],
      'loopMs': 3000,
      'layers': [
        {
          'shape': 'dot',
          'colors': ['#FFFFFF'],
          'count': 1,
          'size': [0.1, 0.1],
          'opacity': 1,
          'cycles': 1,
          'drift': [0, 0],
          'sway': 0,
          'spin': 0,
        },
      ],
      'accessTier': 'plus',
    })!;
    final taps = <String>[];
    Future<void> show({String? loadingId}) => tester.pumpWidget(
      MaterialApp(
        locale: const Locale('ko'),
        localizationsDelegates: AppLocalizations.localizationsDelegates,
        supportedLocales: AppLocalizations.supportedLocales,
        home: Scaffold(
          bottomNavigationBar: AutoCutThemePanel(
            video: (
              onTogglePlay: () => taps.add('play'),
              onAgain: () => taps.add('again'),
              onEdit: () => taps.add('edit'),
              onExport: () => taps.add('export'),
            ),
            themes: themes,
            selectedId: 'a',
            loadingId: loadingId,
            expected: const {
              'a': Duration(milliseconds: 14400),
              'b': Duration(milliseconds: 9600),
            },
            made: const {
              'a': Duration(milliseconds: 13800),
              'c': Duration(milliseconds: 15200),
            },
            pictures: {'a': MemoryImage(_png), 'b': MemoryImage(_png)},
            lookOf: (theme) => theme.id == 'b' ? look : null,
            effectOf: (theme) => theme.id == 'b' ? paid : null,
            playing: false,
            position: const Duration(seconds: 3),
            duration: const Duration(milliseconds: 13800),
            onSelect: (theme) => taps.add(theme.id),
            aiRunning: false,
            aiFree: true,
            onAi: () => taps.add('ai'),
          ),
        ),
      ),
    );

    await show();
    expect(find.text('한글 b'), findsOneWidget);
    expect(find.text('00:03 / 00:13'), findsOneWidget);
    // The user's footage where there is some, the theme's own sign elsewhere.
    expect(find.byType(Image), findsNWidgets(2));
    expect(find.text('🎬'), findsNWidgets(3));
    // Only the theme whose effect needs a plan says so.
    expect(find.text('Plus'), findsOneWidget);
    expect(
      find.descendant(
        of: find.byKey(const Key('auto-cut-theme-b')),
        matching: find.text('Plus'),
      ),
      findsOneWidget,
    );
    // Tried and not the one that plays.
    expect(find.byKey(const Key('auto-cut-tried')), findsOneWidget);
    // The made cut is known exactly, the others about.
    expect(find.text('14초'), findsOneWidget);
    expect(find.text('약 10초'), findsOneWidget);
    // The AI tile comes first and says that it costs nothing.
    expect(find.text('AI가 골라주기'), findsOneWidget);
    expect(find.text('무료'), findsOneWidget);
    expect(
      tester.getCenter(find.byKey(const Key('auto-cut-theme-ai_pick'))).dx,
      lessThan(tester.getCenter(find.byKey(const Key('auto-cut-theme-a'))).dx),
    );
    await tester.tap(find.byKey(const Key('auto-cut-theme-ai_pick')));
    expect(taps, ['ai']);
    taps.clear();
    for (final key in ['theme-b', 'play', 'again', 'edit', 'export']) {
      await tester.tap(find.byKey(Key('auto-cut-$key')));
    }
    expect(taps, ['b', 'play', 'again', 'edit', 'export']);

    // The selected theme says "edit" and does it.
    taps.clear();
    expect(find.text('편집'), findsOneWidget);
    await tester.tap(find.byKey(const Key('auto-cut-theme-a')));
    expect(taps, ['edit']);

    // Another theme can still be picked while one is made; going on cannot.
    taps.clear();
    await show(loadingId: 'b');
    expect(find.text('편집'), findsNothing);
    for (final key in ['theme-c', 'again', 'edit', 'export']) {
      await tester.ensureVisible(find.byKey(Key('auto-cut-$key')));
      await tester.tap(find.byKey(Key('auto-cut-$key')));
    }
    expect(taps, ['c']);
    expect(tester.takeException(), isNull);
  });
}

import 'dart:async';
import 'dart:convert';

import 'package:aveditor/l10n/app_localizations.dart';
import 'package:aveditor/screens/auto_cut_start_screen.dart';
import 'package:aveditor/services/auto_cut/auto_cut_service.dart';
import 'package:aveditor/services/auto_cut/auto_cut_theme_service.dart';
import 'package:aveditor/services/media_pick_batch.dart';
import 'package:aveditor/theme/app_theme.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';
// ignore: depend_on_referenced_packages
import 'package:video_player_platform_interface/video_player_platform_interface.dart';

class _FakePlayer extends VideoPlayerPlatform {
  final opened = <String?>[];

  @override
  Future<void> init() async {}
  @override
  Future<int?> createWithOptions(VideoCreationOptions options) async {
    opened.add(options.dataSource.uri);
    return opened.length;
  }

  @override
  Stream<VideoEvent> videoEventsFor(int playerId) => Stream.value(
    VideoEvent(
      eventType: VideoEventType.initialized,
      duration: const Duration(seconds: 18),
      size: const Size(540, 960),
    ),
  );
  @override
  Widget buildViewWithOptions(VideoViewOptions options) =>
      const ColoredBox(color: Colors.teal, key: Key('player'));
  @override
  Future<Duration> getPosition(int playerId) async => Duration.zero;
  @override
  Future<void> dispose(int playerId) async {}
  @override
  Future<void> setLooping(int playerId, bool looping) async {}
  @override
  Future<void> setVolume(int playerId, double volume) async {}
  @override
  Future<void> setPlaybackSpeed(int playerId, double speed) async {}
  @override
  Future<void> play(int playerId) async {}
  @override
  Future<void> pause(int playerId) async {}
  @override
  Future<void> setMixWithOthers(bool mixWithOthers) async {}
}

Map<String, Object?> _theme(String id) => {
  'id': id,
  'titles': {'en': id},
  'emoji': 'x',
  'colors': ['#000000', '#FFFFFF'],
  'musicGenre': 'happy',
  'clipMs': 2000,
  'transitionIds': <String>[],
  'transitionMs': 300,
  'transitionEvery': 1,
};

void main() {
  const empty = MediaPickBatch(items: []);
  const picked = MediaPickBatch(items: [MediaPickItem(path: '/v.mp4')]);

  Future<List<AutoCutStart>> open(
    WidgetTester tester,
    List<MediaPickBatch> picks, {
    Locale locale = const Locale('en'),
    Object? example,
    Completer<void>? making,
  }) async {
    SharedPreferences.setMockInitialValues({});
    AutoCutThemeService.shared.useForTest(
      jsonEncode({
        'version': example == null ? 1 : 2,
        'example': ?example,
        'items': [_theme('one'), _theme('two')],
      }),
    );
    tester.view
      ..physicalSize = const Size(320, 568)
      ..devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    final results = <AutoCutStart>[];
    final left = [...picks];
    await tester.pumpWidget(
      MaterialApp(
        theme: AppTheme.dark(),
        locale: locale,
        localizationsDelegates: AppLocalizations.localizationsDelegates,
        supportedLocales: AppLocalizations.supportedLocales,
        home: Builder(
          builder: (context) => TextButton(
            onPressed: () => Navigator.of(context).push(
              MaterialPageRoute<void>(
                builder: (_) => AutoCutStartScreen(
                  pick: (_) async => left.removeAt(0),
                  make: (start, onProgress) async {
                    results.add(start);
                    onProgress(0.4);
                    await making?.future;
                  },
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
    return results;
  }

  for (final locale in AppLocalizations.supportedLocales) {
    testWidgets('empty page ($locale): themes yes, save no', (tester) async {
      final results = await open(tester, const [], locale: locale);
      expect(tester.takeException(), isNull);
      expect(find.byKey(const Key('auto-cut-theme-one')), findsOneWidget);
      for (final key in ['auto-cut-edit', 'auto-cut-export']) {
        expect(
          tester.widget<ButtonStyleButton>(find.byKey(Key(key))).onPressed,
          isNull,
        );
      }
      // The selected one has nothing to edit yet.
      await tester.tap(find.byKey(const Key('auto-cut-theme-one')));
      await tester.pumpAndSettle();
      expect(find.byIcon(Icons.edit_rounded), findsNothing);
      await tester.tap(find.byType(CloseButton));
      await tester.pumpAndSettle();
      expect(find.byType(AutoCutStartScreen), findsNothing);
      expect(results, isEmpty);
    });
  }

  for (final id in ['two', AutoCut.aiId]) {
    testWidgets('$id chosen first, then the files', (tester) async {
      final results = await open(tester, const [empty, picked]);
      await tester.tap(find.byKey(Key('auto-cut-theme-$id')));
      await tester.pump();
      final add = find.byKey(const Key('auto-cut-add'));
      // The gallery closed without a pick: still here.
      await tester.tap(add);
      await tester.pumpAndSettle();
      expect(add, findsOneWidget);
      expect(results, isEmpty);

      await tester.tap(add);
      await tester.pumpAndSettle();
      expect(results.single.themeId, id);
      expect(results.single.batch, same(picked));
    });
  }

  testWidgets('the example plays until the own video is being made', (
    tester,
  ) async {
    final player = _FakePlayer();
    VideoPlayerPlatform.instance = player;
    final making = Completer<void>();
    await open(
      tester,
      const [picked],
      example: {'video': '/auto-cut/example.mp4?v=2', 'pictures': <String>[]},
      making: making,
    );
    expect(player.opened, [
      'https://aveditorserver.vercel.app/auto-cut/example.mp4?v=2',
    ]);
    expect(find.byKey(const Key('player')), findsOneWidget);

    await tester.tap(find.byKey(const Key('auto-cut-add')));
    await tester.pump();
    await tester.pump(const Duration(seconds: 1));
    expect(tester.takeException(), isNull);
    expect(find.byKey(const Key('player')), findsNothing);
    expect(find.text('40%'), findsOneWidget);
    // Not to be left half made.
    expect(find.byType(CloseButton), findsNothing);

    // It failed: the page is as before.
    making.complete();
    await tester.pumpAndSettle();
    expect(find.byKey(const Key('auto-cut-add')), findsOneWidget);
    await tester.pumpWidget(const SizedBox());
  });
}

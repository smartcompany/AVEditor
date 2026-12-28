import 'package:aveditor/l10n/app_localizations.dart';
import 'package:aveditor/main.dart';
import 'package:aveditor/models/auto_cut_theme.dart';
import 'package:aveditor/models/text_overlay.dart';
import 'package:aveditor/navigation/app_navigator.dart';
import 'package:aveditor/screens/editor_screen.dart';
import 'package:aveditor/screens/export_share_screen.dart';
import 'package:aveditor/screens/home_screen.dart';
import 'package:aveditor/services/ai_retry_pass.dart';
import 'package:aveditor/services/auto_cut/auto_cut_service.dart';
import 'package:aveditor/services/auto_cut/auto_cut_theme_service.dart';
import 'package:aveditor/services/media_pick_batch.dart';
import 'package:aveditor/services/native_video_engine.dart';
import 'package:aveditor/widgets/auto_cut_controls.dart';
import 'package:aveditor/widgets/timeline_widget.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'support/fake_ai.dart';
import 'support/fixtures.dart';
import 'support/harness.dart';

Map<String, Object> _theme(
  String id,
  String title,
  String emoji,
  String genre,
  int clipMs,
  List<String> transitions,
) => {
  'id': id,
  'titles': {'en': title},
  'emoji': emoji,
  'colors': ['#4FACFE', '#0B5FB8'],
  'musicGenre': genre,
  'clipMs': clipMs,
  'transitionIds': transitions,
  'transitionMs': 400,
  'transitionEvery': 1,
};

/// TEST_CASES.md — AT. Themes come from the test, music from the real (free)
/// catalog; the AI's answer is a dummy ([FakeAi]).
void main() {
  initBinding();

  testWidgets('AT1–AT7 try themes and the AI, edit, go back, export', (
    tester,
  ) async {
    await ensureFirebase();
    await skipCoachMarks();
    final prefs = await SharedPreferences.getInstance();
    await prefs.remove('auto_cut_themes');

    // AT1: no list, no button; it appears with the server's list.
    await tester.pumpWidget(const AveditorApp());
    await settle(tester, const Duration(seconds: 1));
    final l10n = AppLocalizations.of(tester.element(find.byType(HomeScreen)));
    final button = find.text(l10n.autoCut);
    expect(button, findsNothing);
    await AutoCutThemeService.shared.load();
    await settle(tester, const Duration(milliseconds: 500));
    expect(button, findsOneWidget);
    await screenshotBytes(tester, 'AT1_home');

    // The rest uses its own themes: the dashboard may change the real ones.
    final themes = [
      for (final json in [
        _theme('travel', 'Travel diary', '✈️', 'travel', 2400, ['slowpush']),
        _theme('sports', 'Sports reel', '🏆', 'sports', 1200, ['whipleft']),
        _theme('movie', 'Cinematic', '🎬', 'cinematic', 4000, ['fadeblack']),
        {
          ..._theme('food', 'Food diary', '🍜', 'cooking', 2200, ['slideup']),
          // An edit made by hand; it decides everything but the footage.
          'timeline': {
            'music': {
              'id': 'mixkit-529',
              'title': 'Walking in the Park',
              'artist': 'Diego Nava',
              'startMs': 1900,
            },
            'scenes': [
              {'ms': 2800, 'transitionId': 'zoomin', 'transitionMs': 400},
              {'ms': 700, 'transitionId': 'flash', 'transitionMs': 300},
              {'ms': 700},
              {'ms': 2800},
            ],
            'effects': <Object>[],
            'hits': [
              {'atMs': 2800, 'kind': 'shake', 'strength': 1.5},
            ],
          },
        },
        _theme('kids', 'Little ones', '🧸', 'children', 2600, ['bounce']),
      ])
        AutoCutTheme.tryParse(json)!,
    ];

    // AT2: opens playing, with the themes instead of the timeline.
    final fixtures = await Fixtures.create();
    final result = await AutoCutService().create(
      MediaPickBatch.paths([
        await fixtures.solidVideo(
          'at_red.mp4',
          color: 'red',
          width: 720,
          height: 1280,
          seconds: 12,
        ),
        await fixtures.solidVideo(
          'at_blue.mp4',
          color: 'blue',
          width: 720,
          height: 1280,
          seconds: 12,
        ),
      ]),
      themes,
    );
    final id = result.projectId;
    AppNavigator.key.currentState!.push(
      MaterialPageRoute<void>(
        builder: (_) => EditorScreen(projectId: id, autoCut: result),
      ),
    );
    final engine = NativeVideoEngine.instance;
    await pumpUntil(tester, () => engine.isPlaying, reason: 'AT2 plays');
    await settle(tester, const Duration(seconds: 1));
    expect(find.byType(TimelineWidget), findsNothing);
    expect(find.byType(AutoCutThemePanel), findsOneWidget);
    await screenshotBytes(tester, 'AT2_travel');
    final travel = await loadSaved(id);
    expect(travel.musicTracks, hasLength(1));

    AutoCutThemePanel panel() =>
        tester.widget<AutoCutThemePanel>(find.byType(AutoCutThemePanel));
    Future<void> pick(String theme) async {
      final tile = find.byKey(Key('auto-cut-theme-$theme'));
      await tester.ensureVisible(tile);
      await tester.tap(tile);
      await tester.pump();
      await pumpUntil(
        tester,
        () =>
            panel().loadingId == null &&
            panel().selectedId == theme &&
            engine.isPlaying,
        reason: '$theme plays',
        timeout: const Duration(seconds: 60),
      );
    }

    // AT3: another theme plays from the start; going back is the same cut.
    await pick('sports');
    expect(engine.position, lessThan(const Duration(seconds: 2)));
    await settle(tester, const Duration(seconds: 1));
    await screenshotBytes(tester, 'AT3_sports');
    final sports = await loadSaved(id);
    expect(
      sports.segments.first.duration,
      lessThan(const Duration(milliseconds: 1850)),
    );
    expect(
      sports.musicTracks.single.externalId,
      isNot(travel.musicTracks.single.externalId),
    );
    final clock = Stopwatch()..start();
    await pick('travel');
    debugPrint('[it] back to a made theme: ${clock.elapsedMilliseconds} ms');
    final back = await loadSaved(id);
    expect(
      [for (final s in back.segments) (s.start, s.end)],
      [for (final s in travel.segments) (s.start, s.end)],
    );
    expect(
      back.musicTracks.single.externalId,
      travel.musicTracks.single.externalId,
    );
    // Two quick taps: only the last one shows.
    await tester.tap(find.byKey(const Key('auto-cut-theme-movie')));
    await tester.pump(const Duration(milliseconds: 100));
    await pick('food');
    await settle(tester, const Duration(seconds: 5));
    expect(panel().selectedId, 'food');

    // AT6: the AI's cut (a dummy answer): its order, theme, title and lines.
    await AiRetryPass.autoCut.grant(); // no ad to sit through
    final asked = FakeAi.shared.requests.length;
    await pick(AutoCut.aiId);
    await settle(tester, const Duration(seconds: 1));
    await screenshotBytes(tester, 'AT6_ai');
    expect(FakeAi.shared.requests, hasLength(asked + 1));
    expect(FakeAi.shared.requests.last.headers['x-pay'], 'pass');
    final ai = await loadSaved(id);
    expect(ai.segments, hasLength(3));
    expect(ai.segments.first.mediaId, ai.mediaAssets.last.id);
    expect([for (final s in ai.segments) s.hasTransition], [true, true, false]);
    expect(ai.overlays.where((o) => o.isText), hasLength(3));
    // A theme takes its texts away again.
    await pick('food');
    final plain = await loadSaved(id);
    expect(plain.overlays.where((o) => o.isText), isEmpty);
    // AT7: the hand-made edit, cut for cut.
    expect(
      [for (final s in plain.segments) s.duration.inMilliseconds],
      [2800, 700, 700, 2800],
    );
    expect(
      [for (final s in plain.segments) s.transitionId],
      ['zoomin', 'flash', null, null],
    );
    final song = plain.musicTracks.single;
    expect(song.externalId, 'mixkit-529');
    expect(song.sourceOffset, const Duration(milliseconds: 1900));
    final hit = beatHitsIn(plain.overlays).single;
    expect(hit.at, const Duration(milliseconds: 2800));
    expect(hit.motion.kind, 'shake');
    expect(FakeAi.shared.requests, hasLength(asked + 1));

    // AT4: on to the timeline, and back to the themes while nothing changed.
    await tester.tap(find.byKey(const Key('auto-cut-edit')));
    await settle(tester, const Duration(seconds: 2));
    expect(find.byType(TimelineWidget), findsOneWidget);
    expect(engine.isPlaying, isFalse);
    await screenshotBytes(tester, 'AT4_timeline');
    await tester.tap(find.byIcon(Icons.arrow_back_rounded).first);
    await settle(tester, const Duration(seconds: 1));
    expect(find.byType(AutoCutThemePanel), findsOneWidget);
    await screenshotBytes(tester, 'AT4_back');

    // AT5: straight to the export.
    await tester.tap(find.byKey(const Key('auto-cut-export')));
    await pumpUntil(
      tester,
      () => find.byType(ExportShareScreen).evaluate().isNotEmpty,
      reason: 'AT5 exported',
      timeout: const Duration(minutes: 3),
    );
    await settle(tester, const Duration(seconds: 1));
    await screenshotBytes(tester, 'AT5_share');

    // Leaving asks nothing and keeps a named project with one music file.
    AppNavigator.key.currentState!.pop();
    await settle(tester, const Duration(seconds: 1));
    await tester.tap(find.byIcon(Icons.logout_rounded));
    await settle(tester, const Duration(seconds: 2));
    expect(find.byType(EditorScreen), findsNothing);
    final kept = await loadSaved(id);
    expect(kept.name, isNotEmpty);
    expect(kept.musicTracks, hasLength(1));
    await prefs.remove('auto_cut_themes');
  });
}

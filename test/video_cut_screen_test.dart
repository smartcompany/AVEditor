import 'dart:async';

import 'package:aveditor/l10n/app_localizations.dart';
import 'package:aveditor/screens/video_cut_screen.dart';
import 'package:aveditor/services/video_cut_service.dart';
import 'package:aveditor/theme/app_theme.dart';
import 'package:aveditor/utils/duration_format.dart';
import 'package:aveditor/utils/video_cut_plan.dart';
import 'package:aveditor/widgets/trim_range_frame.dart';
import 'package:aveditor/widgets/video_cut_demo.dart';
import 'package:aveditor/widgets/video_trim_bar.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
// ignore: depend_on_referenced_packages
import 'package:video_player_platform_interface/video_player_platform_interface.dart';

/// A ten second video that opens at once and never plays.
class _FakePlayer extends VideoPlayerPlatform {
  @override
  Future<void> init() async {}

  @override
  Future<int?> createWithOptions(VideoCreationOptions options) async => 1;

  @override
  Stream<VideoEvent> videoEventsFor(int playerId) => Stream.value(
    VideoEvent(
      eventType: VideoEventType.initialized,
      duration: const Duration(seconds: 10),
      size: const Size(90, 160),
    ),
  );

  @override
  Widget buildViewWithOptions(VideoViewOptions options) =>
      const ColoredBox(color: Colors.teal);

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
  Future<void> seekTo(int playerId, Duration position) async =>
      seeks.add(position);

  final seeks = <Duration>[];
}

Future<_FakePlayer> _open(
  WidgetTester tester, {
  List<String?> picks = const ['/v.mp4'],
  bool add = true,
  String? path,
}) async {
  tester.view.physicalSize = const Size(320, 640);
  tester.view.devicePixelRatio = 1;
  addTearDown(tester.view.reset);
  final left = [...picks];
  final player = _FakePlayer();
  VideoPlayerPlatform.instance = player;
  tester.binding.defaultBinaryMessenger.setMockMethodCallHandler(
    const MethodChannel('com.smartcompany.aveditor/native_video_engine'),
    (call) async => call.method == 'probe'
        ? {'hasAudio': false, 'durationMs': 10000, 'width': 90, 'height': 160}
        : null,
  );
  await tester.pumpWidget(
    MaterialApp(
      theme: AppTheme.dark(),
      localizationsDelegates: AppLocalizations.localizationsDelegates,
      supportedLocales: AppLocalizations.supportedLocales,
      home: VideoCutScreen(path: path, pick: (_) async => left.removeAt(0)),
    ),
  );
  if (!add && path == null) return player;
  if (add) await tester.tap(find.byKey(const Key('video-cut-add')));
  for (var i = 0; i < 5; i++) {
    await tester.pump(const Duration(milliseconds: 50));
  }
  return player;
}

const _s = Duration(seconds: 1);

void main() {
  test('removing the middle leaves both ends, removing an end one part', () {
    const whole = Duration(seconds: 60);
    expect(partsWithout((start: _s * 20, end: _s * 40), whole), [
      (start: Duration.zero, end: _s * 20),
      (start: _s * 40, end: whole),
    ]);
    expect(partsWithout((start: Duration.zero, end: _s * 40), whole), [
      (start: _s * 40, end: whole),
    ]);
    expect(partsWithout((start: Duration.zero, end: whole), whole), isEmpty);
  });

  test('split at intervals: a rest too short stays with the last piece', () {
    expect(pointsEvery(_s * 30, _s * 60), [_s * 30]);
    const recorded = Duration(milliseconds: 60040);
    expect(pointsEvery(_s * 30, recorded), [_s * 30]);
    expect(piecesAt([_s * 30], recorded).last, (start: _s * 30, end: recorded));
    expect(pointsEvery(_s * 60, _s * 180), [_s * 60, _s * 120]);
    expect(pointsEvery(_s * 30, _s * 65), [_s * 30, _s * 60]);
    // An hour never becomes thousands of files.
    final hour = _s * 3600;
    final least = _s * minSplitSeconds(hour);
    expect(
      piecesAt(pointsEvery(least, hour), hour).length,
      lessThanOrEqualTo(maxCutPieces),
    );
  });

  test('split points stay in order and leave whole pieces', () {
    final points = withPoint([_s * 5], _s * 2, _s * 10);
    expect(points, [_s * 2, _s * 5]);
    expect(withPoint([_s * 5], _s * 5.5, _s * 10), isNull);
    expect(withPoint([], Duration.zero, _s * 10), isNull);
  });

  test('sound: each part seeks first, first track only, joined', () {
    final one = VideoCutService.soundArguments(
      path: '/v.mov',
      output: '/s.m4a',
      parts: [
        (
          start: const Duration(milliseconds: 65250),
          end: const Duration(milliseconds: 66750),
        ),
      ],
    );
    expect(one.indexOf('-ss'), lessThan(one.indexOf('-i')));
    expect(one[one.indexOf('-ss') + 1], '65.250');
    expect(one[one.indexOf('-t') + 1], '1.500');
    expect(one[one.indexOf('-map') + 1], '0:a:0');
    final two = VideoCutService.soundArguments(
      path: '/v.mov',
      output: '/s.m4a',
      parts: partsWithout((start: _s * 2, end: _s * 5), _s * 10),
    );
    expect(
      two[two.indexOf('-filter_complex') + 1],
      '[0:a:0][1:a:0]concat=n=2:v=0:a=1[out]',
    );
    expect(
      formatDurationTenths(const Duration(milliseconds: 65250)),
      '01:05.2',
    );
  });

  testWidgets('opens without a video: the ways to cut, then add one', (
    tester,
  ) async {
    await _open(tester, picks: [null, '/v.mp4'], add: false);
    final l10n = await AppLocalizations.delegate.load(const Locale('en'));
    final add = find.byKey(const Key('video-cut-add'));
    FilledButton save() =>
        tester.widget(find.byKey(const Key('video-cut-save')));
    for (final (mode, hint) in [
      (l10n.videoCutSplit, l10n.videoCutSplitHint),
      (l10n.videoCutRemove, l10n.videoCutRemoveHint),
    ]) {
      await tester.tap(find.text(mode));
      await tester.pump(const Duration(seconds: 1));
      expect(find.byType(VideoCutDemo), findsOneWidget);
      expect(find.text(hint), findsOneWidget);
      expect(save().onPressed, isNull);
    }
    expect(find.byType(VideoTrimBar), findsNothing);

    // The gallery closed without a pick: the button is still there.
    await tester.tap(add);
    await tester.pump(const Duration(seconds: 1));
    expect(add, findsOneWidget);

    // The way to cut that was looked at stays.
    await tester.tap(add);
    for (var i = 0; i < 5; i++) {
      await tester.pump(const Duration(milliseconds: 50));
    }
    expect(add, findsNothing);
    expect(find.byType(VideoCutDemo), findsNothing);
    expect(find.byType(VideoTrimBar), findsOneWidget);
    expect(find.text(l10n.videoCutRemoveHint), findsOneWidget);
    expect(save().onPressed, isNotNull);
    await tester.pumpWidget(const SizedBox());
    await tester.pump(const Duration(seconds: 5));
  });

  testWidgets('the example comes out as each way to cut saves it', (
    tester,
  ) async {
    // Motion off: the finished cut stands still.
    tester.platformDispatcher.accessibilityFeaturesTestValue =
        const FakeAccessibilityFeatures(disableAnimations: true);
    addTearDown(tester.platformDispatcher.clearAccessibilityFeaturesTestValue);
    await _open(tester, picks: const [], add: false);
    final l10n = await AppLocalizations.delegate.load(const Locale('en'));
    for (final (mode, saved) in [
      (l10n.videoCutKeep, ['2', '3', '4']),
      (l10n.videoCutRemove, ['1', '2', '5', '6']),
      (l10n.videoCutSplit, ['1', '2', '3', '4', '5', '6']),
    ]) {
      await tester.tap(find.text(mode));
      await tester.pumpAndSettle();
      expect(tester.takeException(), isNull);
      for (var scene = 1; scene <= 6; scene++) {
        expect(
          find.text('$scene'),
          findsNWidgets(saved.contains('$scene') ? 2 : 1),
        );
      }
    }
  });

  testWidgets('remove shows what is left; split names its files', (
    tester,
  ) async {
    await _open(tester);
    final l10n = await AppLocalizations.delegate.load(const Locale('en'));
    await tester.tap(find.text(l10n.videoCutRemove));
    await tester.pump();
    // The middle third of ten seconds goes.
    expect(
      tester.widget<Text>(find.byKey(const Key('video-cut-length'))).data,
      '00:06.6',
    );

    await tester.tap(find.text(l10n.videoCutSplit));
    await tester.pump();
    expect(tester.takeException(), isNull);
    expect(find.byKey(const Key('video-cut-sound')), findsNothing);
    FilledButton save() =>
        tester.widget(find.byKey(const Key('video-cut-save')));
    expect(save().onPressed, isNull);
    // Two halves by default, then one second less: 4, 4 and 2 seconds.
    await tester.tap(find.byKey(const Key('video-split-every')));
    await tester.pump();
    expect(find.text(l10n.videoCutSaveParts(2)), findsOneWidget);
    await tester.tap(find.byIcon(Icons.remove_rounded).last);
    await tester.pump();
    await tester.tap(find.text(l10n.videoCutSplitEvery(4)));
    await tester.pump();
    expect(find.text(l10n.videoCutSaveParts(3)), findsOneWidget);
    expect(find.text('00:04.0'), findsOneWidget);
    await tester.pumpAndSettle();
    expect(save().onPressed, isNotNull);
    await tester.tap(find.byKey(const Key('video-split-clear')));
    await tester.pump();
    expect(save().onPressed, isNull);
    await tester.pumpWidget(const SizedBox());
    await tester.pump(const Duration(seconds: 5));
  });

  testWidgets('a quick pull on a grip moves that end, never the playhead', (
    tester,
  ) async {
    final player = await _open(tester);
    final l10n = await AppLocalizations.delegate.load(const Locale('en'));
    VideoTrimBar bar() => tester.widget(find.byType(VideoTrimBar));
    Rect box() => tester.getRect(find.byType(VideoTrimBar));
    double grip(Duration at, {required bool start}) {
      final strip = TrimRangeFrame.stripWidth(box().width);
      const half = TrimRangeFrame.handleWidth / 2;
      return box().left +
          TrimRangeFrame.handleWidth +
          strip * (at.inMilliseconds / 10000) +
          (start ? -half : half);
    }

    // Down at [x], a pause, then 60 px in one move, past the grip.
    Future<void> pull(double x, double by) async {
      player.seeks.clear();
      final finger = await tester.startGesture(Offset(x, box().center.dy));
      await tester.pump(const Duration(milliseconds: 200));
      expect(player.seeks, isEmpty);
      await finger.moveBy(Offset(by, 0));
      await tester.pump();
      await finger.up();
      await tester.pump();
    }

    await pull(grip(Duration.zero, start: true), 60);
    expect(bar().start, greaterThan(_s));
    expect(bar().end, _s * 10);
    await pull(grip(_s * 10, start: false), -60);
    expect(bar().end, lessThan(_s * 9));

    // The removed range: from just beside each grip.
    await tester.tap(find.text(l10n.videoCutRemove));
    await tester.pump();
    final before = (start: bar().start, end: bar().end);
    await pull(grip(before.start, start: true) - 20, -40);
    expect(bar().start, lessThan(before.start));
    expect(bar().end, before.end);
    await pull(grip(before.end, start: false) + 20, 40);
    expect(bar().end, greaterThan(before.end));

    // A tap still seeks.
    final range = (start: bar().start, end: bar().end);
    player.seeks.clear();
    await tester.tapAt(box().center);
    await tester.pump();
    expect(player.seeks.single.inMilliseconds, closeTo(5000, 60));
    expect((start: bar().start, end: bar().end), range);
    await tester.pumpWidget(const SizedBox());
    await tester.pump(const Duration(seconds: 5));
  });

  testWidgets('steps move the ends; a silent video says so', (tester) async {
    await _open(tester);
    expect(find.text('00:00.0'), findsOneWidget);

    Finder step(IconData icon) => find.byIcon(icon);
    await tester.tap(step(Icons.add_rounded).first);
    await tester.tap(step(Icons.add_rounded).first);
    await tester.tap(step(Icons.remove_rounded).last);
    await tester.pump();
    expect(find.text('00:00.2'), findsOneWidget);
    expect(find.text('00:09.9'), findsOneWidget);
    expect(
      tester.widget<Text>(find.byKey(const Key('video-cut-length'))).data,
      '00:09.7',
    );

    // Held: goes on by itself.
    final hold = await tester.startGesture(
      tester.getCenter(step(Icons.add_rounded).first),
    );
    await tester.pump(const Duration(milliseconds: 600));
    await tester.pump(const Duration(milliseconds: 400));
    await hold.up();
    await tester.pump();
    expect(find.text('00:00.2'), findsNothing);

    final l10n = await AppLocalizations.delegate.load(const Locale('en'));
    await tester.tap(find.byKey(const Key('video-cut-sound')));
    await tester.pump(const Duration(milliseconds: 300));
    expect(find.text(l10n.videoCutNoSound), findsOneWidget);
    await tester.pumpWidget(const SizedBox());
    await tester.pump(const Duration(seconds: 5));
  });

  testWidgets('a video picked before the page opened is there at once', (
    tester,
  ) async {
    await _open(tester, picks: const [], add: false, path: '/v.mp4');
    expect(find.byKey(const Key('video-cut-add')), findsNothing);
    expect(find.byType(VideoTrimBar), findsOneWidget);
  });
}

import 'dart:io';

import 'package:aveditor/models/applied_transition.dart';
import 'package:aveditor/models/project_music.dart';
import 'package:aveditor/screens/editor_screen.dart';
import 'package:aveditor/screens/export_share_screen.dart';
import 'package:aveditor/services/background_task_service.dart';
import 'package:aveditor/services/export_service.dart';
import 'package:aveditor/services/media_pick_batch.dart';
import 'package:aveditor/services/native_video_engine.dart';
import 'package:aveditor/services/video_probe_service.dart';
import 'package:aveditor/utils/clip_segment_ops.dart';
import 'package:aveditor/widgets/timeline_widget.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:path/path.dart' as p;

import 'support/fixtures.dart';
import 'support/harness.dart';

/// TEST_CASES.md — B10-B15: the preview is closed while an export runs, and
/// clips of one format share a decoder.
///
/// B15 needs the host: when the log says `[[LEAVE]]` bring another app to the
/// front, and a few seconds later this one again.
void main() {
  initBinding();
  late Fixtures fixtures;
  final engine = NativeVideoEngine.instance;
  final wire = _Wire();

  const colors = [
    'red', 'lime', 'blue', 'yellow', 'cyan', 'magenta', //
    'white', 'orange', 'purple', 'green', 'navy', 'maroon',
  ];

  Future<List<String>> clips({int count = 12, int seconds = 5}) async => [
    for (final color in colors.take(count))
      await fixtures.solidVideo(
        'b10s_${color}_$seconds.mp4',
        color: color,
        width: 360,
        height: 640,
        seconds: seconds,
      ),
  ];

  TimelineWidget timeline(WidgetTester tester) => tester.widget<TimelineWidget>(
    find.byType(TimelineWidget, skipOffstage: false),
  );

  Future<void> startExport(WidgetTester tester) async {
    wire.sounds.clear();
    await tester.tap(find.text(l10n(tester).export));
    await pumpUntil(
      tester,
      () => wire.exporting,
      reason: 'the encode to start',
      timeout: const Duration(seconds: 40),
    );
  }

  Future<void> waitForSharePage(WidgetTester tester) => pumpUntil(
    tester,
    () => find.byType(ExportShareScreen).evaluate().isNotEmpty,
    reason: 'share page',
    timeout: const Duration(seconds: 240),
  );

  Future<void> closeSharePage(WidgetTester tester) async {
    Navigator.of(tester.element(find.byType(ExportShareScreen))).pop();
    await settle(tester, const Duration(seconds: 2));
  }

  Future<void> expectPlaysFrom(WidgetTester tester, Duration at) async {
    expect(engine.isTimelineActive, isTrue);
    expect(
      (timeline(tester).playhead - at).inMilliseconds.abs(),
      lessThan(100),
      reason: 'opened again at ${timeline(tester).playhead}, left at $at',
    );
    timeline(tester).onTogglePlay!();
    await settle(tester, const Duration(milliseconds: 1500));
    expect(engine.isPlaying, isTrue);
    final now = timeline(tester).playhead;
    expect(now, greaterThan(at + const Duration(milliseconds: 500)));
    timeline(tester).onTogglePlay!();
    await settle(tester, const Duration(milliseconds: 300));
  }

  setUpAll(() async {
    await ensureFirebase();
    fixtures = await Fixtures.create();
    wire.listen();
  });
  setUp(wire.reset);

  testWidgets('B10/B11 12 clips: still and silent while exporting, play does '
      'nothing, then open again at the same place', (tester) async {
    await openEditor(tester, await clips());
    timeline(tester).onPlayheadChanged(const Duration(seconds: 7));
    await settle(tester, const Duration(seconds: 1));
    timeline(tester).onTogglePlay!();
    await settle(tester, const Duration(seconds: 1));
    expect(engine.isPlaying, isTrue);

    await startExport(tester);
    final at = timeline(tester).playhead;
    expect(engine.isPlaying, isFalse);
    expect(wire.held, isTrue);
    await screenshot(tester, 'B10_exporting');
    timeline(tester).onTogglePlay!();
    await settle(tester, const Duration(milliseconds: 600));
    expect(wire.exporting, isTrue, reason: 'export too short for this case');
    expect(engine.isPlaying, isFalse);
    expect(timeline(tester).playhead, at);
    expect(wire.sounds, isEmpty);

    await waitForSharePage(tester);
    final out = tester
        .widget<ExportShareScreen>(find.byType(ExportShareScreen))
        .preparedExportPath!;
    final length = await const VideoProbeService().readDuration(out);
    expect(length!.inMilliseconds, closeTo(60000, 100));
    for (final (i, want) in _rgb.indexed) {
      for (final ms in [100, 4850]) {
        final frame = await fixtures.frameAt(
          out,
          Duration(milliseconds: i * 5000 + ms),
        );
        _expectColor(Fixtures.colorAt(frame, 0.5, 0.5), want, 'clip $i +$ms');
      }
    }
    await closeSharePage(tester);
    await screenshot(tester, 'B10_back');
    await expectPlaysFrom(tester, at);
  });

  testWidgets('B12 music going on after the picture stops for the export', (
    tester,
  ) async {
    final tone = await fixtures.tone(seconds: 30);
    final id = await createProject(
      await clips(count: 2),
      edit: (project) {
        File(tone).copySync(p.join(project.projectDir, 'tone.m4a'));
        project.musicTracks.add(
          ProjectMusic(
            title: 'tone',
            fileName: 'tone.m4a',
            clipDuration: const Duration(seconds: 30),
          ),
        );
      },
    );
    await openSavedProject(tester, id);
    timeline(tester).onPlayheadChanged(const Duration(milliseconds: 9500));
    await settle(tester, const Duration(seconds: 1));
    timeline(tester).onTogglePlay!();
    await settle(tester, const Duration(seconds: 2));
    expect(timeline(tester).isPlaying, isTrue);
    expect(timeline(tester).playhead, greaterThan(const Duration(seconds: 10)));
    expect(wire.sounds, isNotEmpty, reason: 'the music sounds');

    await startExport(tester);
    final at = timeline(tester).playhead;
    await settle(tester, const Duration(milliseconds: 600));
    expect(timeline(tester).isPlaying, isFalse);
    expect(timeline(tester).playhead, at);
    expect(wire.sounds, isEmpty);
    expect(wire.openPlayers, isEmpty, reason: 'music players closed');
    await waitForSharePage(tester);
    await closeSharePage(tester);
    timeline(tester).onPlayheadChanged(const Duration(seconds: 2));
    await settle(tester, const Duration(seconds: 1));
    await expectPlaysFrom(tester, const Duration(seconds: 2));
    expect(wire.sounds, isNotEmpty, reason: 'the music is back');
  });

  testWidgets('B13 mixed sizes, a photo and blends export as before', (
    tester,
  ) async {
    final small = await fixtures.solidVideo(
      'b13s_gray.mp4',
      color: 'gray',
      width: 640,
      height: 360,
    );
    final tall = await clips(count: 4);
    const fade = AppliedTransition(
      id: 'dissolve',
      version: 1,
      duration: Duration(milliseconds: 600),
    );
    final id = await storage.createFromImports(
      MediaPickBatch.paths([
        tall[0], tall[1], small, tall[2], //
        await fixtures.landscapePhoto(), tall[3],
      ]),
    );
    final project = await loadSaved(id);
    for (final i in [0, 3]) {
      project.segments[i] = project.segments[i].copyWith(transition: fade);
    }
    final out = await const ExportService().exportToFile(project);
    final total = exportTimelineDuration(project.segments);
    final length = await const VideoProbeService().readDuration(out);
    expect(length!.inMilliseconds, closeTo(total.inMilliseconds, 70));
    final want = [
      _rgb[0], _rgb[1], (128, 128, 128), _rgb[2], (0, 128, 128), _rgb[3], //
    ];
    var start = Duration.zero;
    for (final (i, segment) in project.segments.indexed) {
      final middle = start + segment.duration ~/ 2;
      final frame = await fixtures.frameAt(out, middle);
      // Beside the middle: the photo has a white grid line there.
      _expectColor(Fixtures.colorAt(frame, 0.46, 0.5), want[i], 'clip $i');
      start += segment.duration;
    }
  });

  testWidgets('B14 left during the export: another editor plays, and the '
      'export still finishes', (tester) async {
    final other = await createProject(await clips(count: 2));
    await openEditor(tester, await clips());
    await startExport(tester);
    await tester.tap(find.byTooltip(l10n(tester).editorExit));
    await pumpUntil(
      tester,
      () => find.byType(EditorScreen).evaluate().isEmpty,
      reason: 'editor closed',
    );
    await openSavedProject(tester, other);
    expect(wire.held, isFalse);
    expect(wire.exporting, isTrue, reason: 'export too short for this case');
    await expectPlaysFrom(tester, Duration.zero);
    await pumpUntil(
      tester,
      () =>
          BackgroundTaskService.instance.task?.state ==
          BackgroundTaskState.done,
      reason: 'the export to finish',
      timeout: const Duration(seconds: 240),
    );
  });

  testWidgets('B16 iOS interrupts the encoder twice: waits, then finishes', (
    tester,
  ) async {
    await openEditor(tester, await clips(count: 2));
    wire.interruptions = 2;
    final watch = Stopwatch()..start();
    await tester.tap(find.text(l10n(tester).export));
    await pumpUntil(
      tester,
      () => wire.exports == 1,
      reason: 'the first try',
      timeout: const Duration(seconds: 40),
    );
    watch.reset();
    await settle(tester, const Duration(seconds: 2));
    expect(wire.held, isTrue, reason: 'closed between two tries, too');
    timeline(tester).onTogglePlay!();
    await settle(tester, const Duration(milliseconds: 300));
    expect(engine.isPlaying, isFalse);
    await waitForSharePage(tester);
    expect(wire.exports, 3);
    expect(watch.elapsed, greaterThan(const Duration(seconds: 20)));
    await closeSharePage(tester);
    await expectPlaysFrom(tester, Duration.zero);
  });

  testWidgets('B15 away from the app during the export: nothing sounds', (
    tester,
  ) async {
    final states = <AppLifecycleState>[];
    final lifecycle = AppLifecycleListener(onStateChange: states.add);
    addTearDown(lifecycle.dispose);
    await openEditor(tester, await clips());
    timeline(tester).onPlayheadChanged(const Duration(seconds: 3));
    await settle(tester, const Duration(seconds: 1));
    timeline(tester).onTogglePlay!();
    await settle(tester, const Duration(milliseconds: 500));
    await startExport(tester);
    final at = timeline(tester).playhead;
    debugPrint('[[LEAVE]]');
    // No frames while away: only the clock runs.
    final end = DateTime.now().add(const Duration(seconds: 240));
    Future<void> until(bool Function() done, String what) async {
      while (!done()) {
        if (DateTime.now().isAfter(end)) fail('timed out: $what ($states)');
        await Future<void>.delayed(const Duration(milliseconds: 100));
      }
    }

    await until(() => states.contains(AppLifecycleState.paused), 'leaving');
    await until(() => states.last == AppLifecycleState.resumed, 'coming back');
    debugPrint('[B15] away: ${wire.awayLog}');
    expect(wire.awaySounds, isEmpty);
    await waitForSharePage(tester);
    await settle(tester, const Duration(seconds: 2));
    expect(wire.sounds, isNotEmpty, reason: 'the result plays once back');
    await closeSharePage(tester);
    await expectPlaysFrom(tester, at);
  });
}

const _rgb = [
  (255, 0, 0), (0, 255, 0), (0, 0, 255), (255, 255, 0), (0, 255, 255), //
  (255, 0, 255), (255, 255, 255), (255, 165, 0), (128, 0, 128), (0, 128, 0), //
  (0, 0, 128), (128, 0, 0),
];

void _expectColor((int, int, int) got, (int, int, int) want, String reason) {
  final off = [
    (got.$1 - want.$1).abs(),
    (got.$2 - want.$2).abs(),
    (got.$3 - want.$3).abs(),
  ];
  expect(off.every((d) => d < 60), isTrue, reason: '$reason: $got, not $want');
}

/// Everything the app asks of the native players, on its way there.
class _Wire {
  static const _codec = StandardMethodCodec();

  /// Every "play" since the last clear: the timeline, music and video players.
  final sounds = <String>[];
  final awaySounds = <String>[];
  final awayLog = <String>[];
  final openPlayers = <String>{};
  var held = false;
  var exporting = false;
  var exports = 0;

  /// This many exports fail as iOS fails them when its video service restarts.
  var interruptions = 0;

  void reset() {
    sounds.clear();
    awaySounds.clear();
    awayLog.clear();
    exports = 0;
    interruptions = 0;
  }

  void listen() {
    final messenger = binding.defaultBinaryMessenger;
    messenger.allMessagesHandler = (channel, handler, message) {
      Future<ByteData?>? pass() => handler == null
          ? messenger.delegate.send(channel, message)
          : handler(message);
      if (channel == 'com.smartcompany.aveditor/native_video_engine') {
        final call = _codec.decodeMethodCall(message);
        switch (call.method) {
          case 'play':
            _sound('timeline');
          case 'holdPreviewDecoders':
            held = (call.arguments as Map)['hold'] as bool;
          case 'export':
            exports++;
            if (interruptions > 0) {
              interruptions--;
              return Future.value(
                _codec.encodeErrorEnvelope(code: 'export_interrupted'),
              );
            }
            exporting = true;
            return pass()?.whenComplete(() {
              exporting = false;
              if (_away) awayLog.add('export ended');
            });
        }
      } else if (channel == 'xyz.luan/audioplayers') {
        final call = _codec.decodeMethodCall(message);
        final id = (call.arguments as Map)['playerId'] as String;
        switch (call.method) {
          case 'create':
            openPlayers.add(id);
          case 'dispose':
            openPlayers.remove(id);
          case 'resume':
            _sound('music');
        }
      } else if (channel.contains('video_player') &&
          channel.contains('.play')) {
        _sound('video');
      }
      return pass();
    };
  }

  bool get _away => switch (WidgetsBinding.instance.lifecycleState) {
    null || AppLifecycleState.resumed => false,
    _ => true,
  };

  void _sound(String what) {
    sounds.add(what);
    if (_away) awaySounds.add(what);
  }
}

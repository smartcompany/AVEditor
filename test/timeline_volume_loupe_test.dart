import 'package:aveditor/models/clip_segment.dart';
import 'package:aveditor/models/project_music.dart';
import 'package:aveditor/models/timeline_filmstrip.dart';
import 'package:aveditor/theme/app_theme.dart';
import 'package:aveditor/utils/clip_segment_ops.dart';
import 'package:aveditor/widgets/timeline_widget.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

const _total = Duration(seconds: 10);
const _video = 55.0;
final _loupe = find.byKey(const Key('timeline-volume-loupe'));

class _Editor extends StatefulWidget {
  const _Editor({this.music});

  final ProjectMusic? music;

  @override
  State<_Editor> createState() => _EditorState();
}

class _EditorState extends State<_Editor> {
  late ProjectMusic? music = widget.music;
  late List<ClipSegment> segments = [
    segmentsFromTrim(
      start: Duration.zero,
      end: _total,
    ).single.copyWith(volume: 0.5),
  ];

  @override
  Widget build(BuildContext context) {
    final music = this.music;
    return Align(
      alignment: Alignment.bottomCenter,
      child: SizedBox(
        height: 300,
        child: TimelineWidget(
          filmstrip: TimelineFilmstrip.empty,
          duration: _total,
          trimStart: Duration.zero,
          trimEnd: _total,
          segments: segments,
          selectedSegmentId: music == null ? segments.single.id : null,
          musicTracks: [?music],
          selectedMusicId: music?.id,
          hasSourceAudio: true,
          overlays: const [],
          playhead: _total ~/ 2,
          onPlayheadChanged: (_) {},
          onTrimStartChanged: (_) {},
          onTrimEndChanged: (_) {},
          onOverlayChanged: (_) {},
          onMusicChanged: (next) => setState(() => this.music = next),
          onSegmentChanged: (next) => setState(() => segments = [next]),
        ),
      ),
    );
  }
}

Future<_EditorState> _open(WidgetTester tester, {ProjectMusic? music}) async {
  tester.view.physicalSize = const Size(390, 844);
  tester.view.devicePixelRatio = 1;
  addTearDown(tester.view.reset);
  await tester.pumpWidget(
    MaterialApp(
      theme: AppTheme.dark(),
      home: Scaffold(body: _Editor(music: music)),
    ),
  );
  await tester.pump();
  return tester.state(find.byType(_Editor));
}

/// Top left of the tracks: the ruler ends 2 px above them.
Offset _tracks(WidgetTester tester) {
  final listeners = find.descendant(
    of: find.byType(TimelineWidget),
    matching: find.byWidgetPredicate(
      (widget) =>
          widget is Listener &&
          widget.behavior == HitTestBehavior.opaque &&
          widget.onPointerMove != null,
    ),
  );
  return tester.getTopLeft(listeners.first);
}

void main() {
  testWidgets('the loupe shows the volume of the video above the finger', (
    tester,
  ) async {
    final editor = await _open(tester);
    expect(_loupe, findsNothing);

    // The line lies in the middle of the 20 px band at half volume.
    final line = _tracks(tester) + const Offset(195, _video - 10);
    final finger = await tester.startGesture(line);
    await tester.pump();
    expect(_loupe, findsOneWidget);
    expect(find.text('50%'), findsOneWidget);
    expect(tester.getRect(_loupe).bottom, lessThan(line.dy - 20));

    // One pixel of the finger is a few percent, not eight.
    await finger.moveBy(const Offset(0, -3));
    await tester.pump();
    expect(editor.segments.single.volume, closeTo(0.6, 0.001));
    expect(find.text('60%'), findsOneWidget);

    // All the way up stays at the top, and at the screen edge the loupe stays
    // on the screen.
    await finger.moveBy(const Offset(190, -200));
    await tester.pump();
    expect(find.text('100%'), findsOneWidget);
    expect(tester.getRect(_loupe).right, lessThanOrEqualTo(390));

    await finger.up();
    await tester.pump();
    expect(_loupe, findsNothing);
  });

  testWidgets('and of the music, by its start knob', (tester) async {
    final editor = await _open(
      tester,
      music: ProjectMusic(
        id: 'm',
        fileName: 'm.mp3',
        title: 'm',
        clipDuration: _total,
        volume: 0.5,
        fadeIn: const Duration(seconds: 3),
      ),
    );
    final surface = _tracks(tester);
    // Somewhere on the lane below the clip track is the knob; find it by the
    // loupe it brings up.
    TestGesture? finger;
    for (var x = 20.0; x < 195 && finger == null; x += 6) {
      for (var y = _video + 10; y < _video + 50; y += 6) {
        final gesture = await tester.startGesture(surface + Offset(x, y));
        await tester.pump();
        if (_loupe.evaluate().isNotEmpty) {
          finger = gesture;
          break;
        }
        await gesture.cancel();
        await tester.pump();
      }
    }
    expect(finger, isNotNull);
    await finger!.moveBy(const Offset(0, 18));
    await tester.pump();
    expect(editor.music!.volume, closeTo(0.3, 0.02));
    expect(find.text('30%'), findsOneWidget);
    await finger.up();
    await tester.pump();
    expect(_loupe, findsNothing);
  });
}

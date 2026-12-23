import 'package:aveditor/models/text_overlay.dart';
import 'package:aveditor/models/timeline_filmstrip.dart';
import 'package:aveditor/utils/clip_segment_ops.dart';
import 'package:aveditor/widgets/timeline_widget.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

/// "텍스트 목록": one chip per text lane, each opening only its own lane.
void main() {
  const total = Duration(seconds: 30);

  testWidgets('each text lane gets its own text list chip', (tester) async {
    final opened = <int>[];
    final overlays = [
      TextOverlay(id: 'a', text: 'A', start: Duration.zero, end: total),
      TextOverlay(
        id: 'b',
        text: 'B',
        start: Duration.zero,
        end: total,
        lane: 1,
      ),
      // A lane with only a sticker gets no chip.
      TextOverlay(
        id: 's',
        text: '',
        start: Duration.zero,
        end: total,
        lane: 2,
        kind: OverlayKind.sticker,
        stickerLocalPath: 'stickers/x.png',
      ),
    ];
    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: Center(
            child: SizedBox(
              width: 456,
              child: TimelineWidget(
                filmstrip: TimelineFilmstrip.empty,
                duration: total,
                trimStart: Duration.zero,
                trimEnd: total,
                segments: segmentsFromTrim(start: Duration.zero, end: total),
                overlays: overlays,
                playhead: Duration.zero,
                onPlayheadChanged: (_) {},
                onTrimStartChanged: (_) {},
                onTrimEndChanged: (_) {},
                onOverlayChanged: (_) {},
                onEditLaneTexts: opened.add,
                editLaneTextsLabel: 'Text list',
              ),
            ),
          ),
        ),
      ),
    );
    await tester.pump();

    final lane0 = find.byKey(const Key('timeline-edit-all-texts'));
    final lane1 = find.byKey(const Key('timeline-edit-texts-1'));
    expect(lane0, findsOneWidget);
    expect(lane1, findsOneWidget);
    expect(find.byKey(const Key('timeline-edit-texts-2')), findsNothing);
    expect(
      tester.getTopLeft(lane1).dy,
      greaterThan(tester.getTopLeft(lane0).dy),
    );

    await tester.tap(lane1);
    await tester.tap(lane0);
    expect(opened, [1, 0]);
  });
}

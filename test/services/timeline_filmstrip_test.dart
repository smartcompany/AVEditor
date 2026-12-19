import 'dart:ui' as ui;

import 'package:aveditor/models/clip_segment.dart';
import 'package:aveditor/models/timeline_filmstrip.dart';
import 'package:aveditor/models/timeline_filmstrip_frame.dart';
import 'package:aveditor/services/source_frame_store.dart';
import 'package:aveditor/services/timeline_thumbnail_service.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  Duration ms(int v) => Duration(milliseconds: v);

  group('times read', () {
    FilmstripTimes times(int from, int to, [List<(int, int)>? cuts]) =>
        TimelineThumbnailService.filmstripTimes(
          start: ms(from),
          end: ms(to),
          segments: [
            for (final (a, b) in cuts ?? [(from, to)])
              ClipSegment(start: ms(a), end: ms(b)),
          ],
        );

    test('a short clip is complete at once', () {
      final t = times(0, 30000);
      expect(t.rest, isEmpty);
      expect(
        t.first,
        containsAll([for (var s = 0; s < 30; s++) s * 1000 + 500]),
      );
    });

    test('a very short clip keeps at least 8 frames', () {
      expect(times(0, 2000).first.length, greaterThanOrEqualTo(8));
      expect(times(0, 2000).first.last, 1750);
    });

    test('10 minutes: spread first, then every second', () {
      final t = times(0, 600000);
      expect(t.first.length, lessThanOrEqualTo(38));
      expect({...t.first, ...t.rest}.where((v) => v % 1000 == 500).length, 600);
      expect(t.first.toSet().intersection(t.rest.toSet()), isEmpty);
    });

    test('30 minutes: spaced out to the same count', () {
      final slots = SourceFrameStore.slots(0, 1800000);
      expect(slots.length, 600);
      expect(slots[1] - slots[0], 3000);
    });

    test('a cut too short for a stored picture gets its own', () {
      final t = times(0, 100000, [(0, 5000), (20600, 21300)]);
      expect(t.first, containsAll([20600, 20950]));
    });
  });

  group('nearest', () {
    late ui.Image image;
    setUpAll(() async {
      final recorder = ui.PictureRecorder();
      ui.Canvas(recorder);
      image = await recorder.endRecording().toImage(1, 1);
    });

    TimelineFilmstripFrame frame(int at, [String? media]) =>
        TimelineFilmstripFrame(
          sourceTime: ms(at),
          image: image,
          mediaId: media,
        );

    test('same pick as looking at every frame', () {
      final frames = [for (var i = 0; i < 40; i++) frame(i * 700 + 500, 'a')];
      final strip = TimelineFilmstrip(frames.reversed);
      for (var t = 0; t < 30000; t += 137) {
        for (final (start, end) in [(0, 30000), (5100, 9000), (5250, 5600)]) {
          TimelineFilmstripFrame? best;
          var bestScore = 1 << 62;
          for (final f in frames) {
            final at = f.sourceTime.inMilliseconds;
            final inside = at >= start && at < end;
            final score = (at - t).abs() + (inside ? 0 : 1000000);
            if (score < bestScore) {
              bestScore = score;
              best = f;
            }
          }
          expect(
            strip
                .nearest(ms(t), mediaId: 'a', start: ms(start), end: ms(end))!
                .sourceTime,
            best!.sourceTime,
            reason: 't=$t in $start..$end',
          );
        }
      }
    });

    test('never another clip, untagged only without own frames', () {
      final strip = TimelineFilmstrip([frame(0, 'a'), frame(5000)]);
      expect(strip.nearest(ms(5000), mediaId: 'a')!.sourceTime, ms(0));
      expect(strip.nearest(ms(0), mediaId: 'b')!.sourceTime, ms(5000));
      expect(
        TimelineFilmstrip([frame(0, 'a')]).nearest(ms(0), mediaId: 'b'),
        isNull,
      );
    });
  });
}

import 'package:aveditor/services/media_pick_batch.dart';
import 'package:aveditor/services/project_storage_service.dart';
import 'package:aveditor/widgets/video_trim_bar.dart';
import 'package:flutter_test/flutter_test.dart';

Duration ms(int v) => Duration(milliseconds: v);

void main() {
  group('VideoTrimBar.clampRange', () {
    test('keeps a valid range as is', () {
      final r = VideoTrimBar.clampRange(
        ms(1000),
        ms(4000),
        ms(10000),
        movedStart: true,
      );
      expect(r.start, ms(1000));
      expect(r.end, ms(4000));
    });

    test('start handle stops minLength before the end', () {
      final r = VideoTrimBar.clampRange(
        ms(3900),
        ms(4000),
        ms(10000),
        movedStart: true,
      );
      expect(r.start, ms(4000) - VideoTrimBar.minLength);
      expect(r.end, ms(4000));
    });

    test('end handle stops minLength after the start', () {
      final r = VideoTrimBar.clampRange(
        ms(1000),
        ms(1100),
        ms(10000),
        movedStart: false,
      );
      expect(r.start, ms(1000));
      expect(r.end, ms(1000) + VideoTrimBar.minLength);
    });

    test('stays inside the clip', () {
      final r = VideoTrimBar.clampRange(
        ms(-500),
        ms(12000),
        ms(10000),
        movedStart: false,
      );
      expect(r.start, Duration.zero);
      expect(r.end, ms(10000));
    });

    test('a clip shorter than minLength keeps all of it', () {
      final r = VideoTrimBar.clampRange(
        ms(100),
        ms(200),
        ms(300),
        movedStart: true,
      );
      expect(r.start, Duration.zero);
      expect(r.end, ms(300));
    });
  });

  group('ProjectStorageService.clampImportTrim', () {
    test('no trim uses the whole clip', () {
      const item = MediaPickItem(path: '/a.mp4');
      expect(ProjectStorageService.clampImportTrim(item, ms(5000)), isNull);
    });

    test('trim becomes the segment range', () {
      final item = MediaPickItem(
        path: '/a.mp4',
        trimStart: ms(1200),
        trimEnd: ms(3400),
      );
      final r = ProjectStorageService.clampImportTrim(item, ms(5000))!;
      expect(r.start, ms(1200));
      expect(r.end, ms(3400));
    });

    test('end past the probed duration is cut to it', () {
      final item = MediaPickItem(
        path: '/a.mp4',
        trimStart: ms(1000),
        trimEnd: ms(5300),
      );
      final r = ProjectStorageService.clampImportTrim(item, ms(5000))!;
      expect(r.end, ms(5000));
    });

    test('a range that leaves nothing falls back to the whole clip', () {
      final item = MediaPickItem(
        path: '/a.mp4',
        trimStart: ms(6000),
        trimEnd: ms(7000),
      );
      expect(ProjectStorageService.clampImportTrim(item, ms(5000)), isNull);
    });
  });
}

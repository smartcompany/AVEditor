import 'package:aveditor/models/clip_segment.dart';
import 'package:aveditor/models/media_asset.dart';
import 'package:aveditor/models/video_project.dart';
import 'package:aveditor/services/auto_caption_service.dart';
import 'package:aveditor/utils/caption_range.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  test('only the audio inside the range is sent, at each clip\'s speed', () {
    final asset = MediaAsset(fileName: '/m/a.mp4', kind: MediaAssetKind.video);
    final photo = MediaAsset(fileName: '/m/b.jpg', kind: MediaAssetKind.image);
    final project = VideoProject(
      id: 'p',
      sourcePath: '/m/a.mp4',
      duration: const Duration(minutes: 1),
      mediaAssets: [asset, photo],
      segments: [
        ClipSegment(
          mediaId: asset.id,
          start: Duration.zero,
          end: const Duration(seconds: 10),
        ),
        ClipSegment(
          mediaId: photo.id,
          start: Duration.zero,
          end: const Duration(seconds: 5),
        ),
        // 10 s of source in 5 s of timeline (15..20 s).
        ClipSegment(
          mediaId: asset.id,
          start: const Duration(seconds: 20),
          end: const Duration(seconds: 30),
          speed: 2,
        ),
      ],
    );
    Duration sent(int from, int to) => AutoCaptionService.speechDuration(
      project,
      AutoCaptionSource.video,
      CaptionRange(Duration(seconds: from), Duration(seconds: to)),
    );
    expect(sent(0, 20), const Duration(seconds: 20));
    expect(sent(4, 7), const Duration(seconds: 3));
    expect(sent(8, 17), const Duration(seconds: 6));
    expect(sent(11, 14), Duration.zero);
  });

  CaptionCue cue(String text, int startMs, int endMs) => CaptionCue(
    start: Duration(milliseconds: startMs),
    end: Duration(milliseconds: endMs),
    text: text,
  );

  test('short cue stays whole', () {
    final out = AutoCaptionService.splitCue(cue('안녕하세요 여러분', 0, 2000));
    expect(out.single.text, '안녕하세요 여러분');
  });

  test('long Korean sentence splits at spaces with proportional time', () {
    final out = AutoCaptionService.splitCue(
      cue('안녕하세요 여러분, 오늘은 제주도 여행 브이로그를 준비했어요.', 0, 4260),
    );
    expect(out.length, 2);
    expect(out.map((c) => c.text).join(' '),
        '안녕하세요 여러분, 오늘은 제주도 여행 브이로그를 준비했어요.');
    expect(out.first.start, Duration.zero);
    expect(out.last.end, const Duration(milliseconds: 4260));
    expect(out.first.end, out.last.start);
    for (final c in out) {
      expect(c.end, greaterThan(c.start));
    }
  });

  test('text without spaces is cut by characters', () {
    final out = AutoCaptionService.splitCue(
      cue('今日は済州島旅行のブイログを準備しました朝早く空港に到着しました', 0, 5000),
    );
    expect(out.length, greaterThan(1));
    expect(out.map((c) => c.text).join(), '今日は済州島旅行のブイログを準備しました朝早く空港に到着しました');
  });

  test('cleanText drops non-speech markers', () {
    expect(AutoCaptionService.cleanText(' [음악] 안녕 (박수) ♪♪ '), '안녕');
  });
}

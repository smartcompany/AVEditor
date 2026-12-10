import 'package:aveditor/services/auto_caption_service.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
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

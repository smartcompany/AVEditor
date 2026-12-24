import 'package:aveditor/models/export_preset.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  const preset = ExportPreset.youtubeShorts;
  bool regular(Duration length, double aspect) => postsAsRegularYouTubeVideo(
    preset: preset,
    length: length,
    aspect: aspect,
  );

  test('vertical or square over 3 minutes posts as a regular video', () {
    expect(regular(const Duration(minutes: 3, seconds: 1), 9 / 16), true);
    expect(regular(const Duration(minutes: 5), 1), true);
    expect(regular(const Duration(minutes: 4), 4 / 5), true);
  });

  test('3 minutes or less, or a wide video, is fine', () {
    expect(regular(const Duration(minutes: 3), 9 / 16), false);
    expect(regular(const Duration(minutes: 2, seconds: 59), 9 / 16), false);
    expect(regular(const Duration(minutes: 10), 16 / 9), false);
  });

  test('the safe length stays under the limit', () {
    expect(preset.safeDuration < preset.maxDuration, true);
  });
}

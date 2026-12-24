import 'package:aveditor/models/export_quality_profile.dart';
import 'package:aveditor/utils/export_bitrate.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  ExportBitrateSource clip(
    double? mbps, {
    int width = 1920,
    int height = 1080,
    int seconds = 60,
    double speed = 1,
  }) => (
    duration: Duration(seconds: seconds),
    bitsPerSecond: mbps == null ? null : mbps * 1e6,
    width: width,
    height: height,
    speed: speed,
  );

  double? mbps(
    ExportQualityProfile quality,
    List<ExportBitrateSource> sources,
  ) {
    final small = quality == ExportQualityProfile.smaller;
    final bits = exportVideoBitrate(
      quality: quality,
      width: small ? 1280 : 1920,
      height: small ? 720 : 1080,
      sources: sources,
    );
    return bits == null ? null : bits / 1e6;
  }

  const recommended = ExportQualityProfile.recommended;

  test('recommended stays near the source', () {
    expect(mbps(recommended, [clip(4.1)]), closeTo(5.1, 0.1));
  });

  test('recommended is held between 4 and 8 Mbit/s at 1080p', () {
    expect(mbps(recommended, [clip(0.5)]), closeTo(4, 0.1));
    expect(mbps(recommended, [clip(17)]), closeTo(8, 0.1));
  });

  test('a 4K source counts for the pixels that are left', () {
    expect(
      mbps(recommended, [clip(20, width: 3840, height: 2160)]),
      closeTo(6.25, 0.1),
    );
  });

  test('smaller is 720p with fewer bits', () {
    expect(mbps(ExportQualityProfile.smaller, [clip(4.1)]), closeTo(2.3, 0.1));
  });

  test('high is left to the encoder', () {
    expect(mbps(ExportQualityProfile.high, [clip(4)]), isNull);
  });

  test('clips weigh by their time; photos are light', () {
    expect(
      mbps(recommended, [clip(17, seconds: 30), clip(null, seconds: 90)]),
      closeTo(5, 0.1),
    );
  });

  test('a sped-up clip packs more picture into a second', () {
    expect(mbps(recommended, [clip(2.4, speed: 2)]), closeTo(6, 0.1));
  });
}

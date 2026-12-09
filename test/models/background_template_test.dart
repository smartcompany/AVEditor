import 'package:aveditor/models/background_template.dart';
import 'package:aveditor/services/background_catalog_service.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  test('parses still and motion backgrounds', () {
    final still = BackgroundTemplate.fromJson({
      'id': 'bg_stars',
      'title': 'Stars',
      'imageUrl': 'backgrounds/stars.jpg',
    });
    expect(still.animated, isFalse);
    final motion = BackgroundTemplate.fromJson({
      'id': 'bg_motion_blob',
      'title': 'Blob (Motion)',
      'imageUrl': 'backgrounds/motion_blob.mp4',
      'animated': true,
    });
    expect(motion.animated, isTrue);
  });

  test('crop size fills the frame with a short side of at most 1080', () {
    final c = BackgroundCatalogService.cropSizeFor;
    expect(c(9 / 16), (width: 1080, height: 1920));
    expect(c(1), (width: 1080, height: 1080));
    expect(c(16 / 9), (width: 1920, height: 1080));
    expect(c(4 / 5), (width: 1080, height: 1350));
    expect(c(4 / 3), (width: 1440, height: 1080));
    expect(c(double.nan), (width: 1080, height: 1920));
    expect(c(1280 / 718), (width: 1920, height: 1080));
  });
}

import 'package:aveditor/models/text_overlay.dart';
import 'package:aveditor/models/thumbnail_draft.dart';
import 'package:flutter/painting.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  for (final aspect in [9 / 16, 4 / 5, 1.0, 4 / 3, 16 / 9]) {
    test('added texts never land on each other (aspect $aspect)', () {
      final texts = <TextOverlay>[];
      for (final kind in [
        ...ThumbnailTextKind.values,
        ThumbnailTextKind.title,
        ThumbnailTextKind.caption,
      ]) {
        texts.add(kind.create(texts, aspect: aspect));
      }
      final heights = [for (final t in texts) t.offset.dy]..sort();
      for (var i = 1; i < heights.length; i++) {
        expect(heights[i] - heights[i - 1], greaterThan(0.1));
      }
      expect(heights.first, greaterThanOrEqualTo(-0.95));
      expect(heights.last, lessThanOrEqualTo(0.95));
      expect(texts.first.offset.dy, lessThan(texts[1].offset.dy));
    });
  }

  test('the title band leaves room above the picture', () {
    for (final frame in const [Size(1080, 1920), Size(1920, 1080)]) {
      final picture = ThumbnailLayout.titleBand.pictureRect(frame);
      expect(picture.top, greaterThan(frame.height * 0.18));
      expect((Offset.zero & frame).contains(picture.bottomRight), isTrue);
      expect(ThumbnailLayout.fill.pictureRect(frame), Offset.zero & frame);
    }
  });
}

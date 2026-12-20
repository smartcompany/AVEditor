import 'package:aveditor/main.dart';
import 'package:aveditor/navigation/app_navigator.dart';
import 'package:aveditor/screens/export_share_screen.dart';
import 'package:aveditor/screens/photo/photo_share_screen.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

import 'support/harness.dart';

/// H1: home share picks one photo or video first, then opens the matching
/// share page. Needs a simulator library with both photos and videos.
void main() {
  initBinding();

  Future<void> openPicker(WidgetTester tester) async {
    AppNavigator.key.currentState!.popUntil((route) => route.isFirst);
    await settle(tester, const Duration(milliseconds: 600));
    await tester.tap(find.text('공유').first);
    await pumpUntil(
      tester,
      () => find
          .byKey(const ValueKey('gallery-preview-0'))
          .evaluate()
          .isNotEmpty,
      reason: 'library grid',
    );
    await settle(tester, const Duration(seconds: 1));
  }

  Future<void> tapAdd(WidgetTester tester) async {
    await settle(tester, const Duration(milliseconds: 300));
    await tester.tap(find.textContaining('추가'));
  }

  testWidgets('H1 home share routes a photo and a video', (tester) async {
    await ensureFirebase();
    await skipCoachMarks();
    await tester.pumpWidget(const AveditorApp());
    await settle(tester, const Duration(seconds: 2));

    // Photo: the first still in the grid.
    await openPicker(tester);
    final grid = tester.getRect(find.byType(GridView));
    final side = grid.width / 3;
    Offset? photoAt;
    for (var i = 0; i < 12 && photoAt == null; i++) {
      final key = find.byKey(ValueKey('gallery-preview-$i'));
      if (key.evaluate().isEmpty) break;
      final r = tester.getRect(key);
      final centre = Offset(r.right - side / 2, r.bottom - side / 2);
      final isVideo = find
          .byIcon(Icons.play_arrow_rounded)
          .evaluate()
          .any((e) {
            final box = e.renderObject! as RenderBox;
            final at = box.localToGlobal(Offset.zero);
            return at.dx >= r.right - side &&
                at.dx <= r.right &&
                at.dy >= r.bottom - side &&
                at.dy <= r.bottom;
          });
      if (!isVideo) photoAt = centre;
    }
    expect(photoAt, isNotNull, reason: 'a photo in the first rows');
    await tester.tapAt(photoAt!);
    await tapAdd(tester);
    await pumpUntil(
      tester,
      () => find.byType(PhotoShareScreen).evaluate().isNotEmpty,
      reason: 'photo share page',
    );
    await settle(tester, const Duration(seconds: 1));
    expect(find.text('사진 공유'), findsOneWidget);
    expect(find.text('앨범에 저장했어요'), findsNothing);
    await screenshot(tester, 'H1_photo');

    // Video: a tile with a length badge (tap above the badge).
    await openPicker(tester);
    // Test saves fill the newest rows with photos: scroll to a video.
    for (var i = 0; i < 15; i++) {
      if (find.byIcon(Icons.play_arrow_rounded).evaluate().isNotEmpty) break;
      await tester.drag(find.byType(GridView), const Offset(0, -400));
      await settle(tester, const Duration(milliseconds: 500));
    }
    final badge = find.byIcon(Icons.play_arrow_rounded).first;
    await tester.tapAt(tester.getCenter(badge) + const Offset(30, -50));
    await tapAdd(tester);
    await pumpUntil(
      tester,
      () => find.byType(ExportShareScreen).evaluate().isNotEmpty,
      reason: 'video share page',
    );
    await settle(tester, const Duration(seconds: 3));
    await screenshot(tester, 'H1_video');
    AppNavigator.key.currentState!.popUntil((route) => route.isFirst);
    await settle(tester, const Duration(seconds: 1));
  });
}

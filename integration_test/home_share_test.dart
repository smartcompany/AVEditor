import 'dart:io';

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
      () =>
          find.byKey(const ValueKey('gallery-preview-0')).evaluate().isNotEmpty,
      reason: 'library grid',
    );
    await settle(tester, const Duration(seconds: 1));
  }

  Future<void> tapAdd(WidgetTester tester) async {
    await settle(tester, const Duration(milliseconds: 300));
    await tester.tap(find.textContaining('추가').last);
  }

  testWidgets('H1 home share routes a photo and a video', (tester) async {
    if (Platform.isAndroid) {
      markTestSkipped('Android picks in the system photo picker');
      return;
    }
    await ensureFirebase();
    await skipCoachMarks();
    await tester.pumpWidget(const AveditorApp());
    await settle(tester, const Duration(seconds: 2));

    // Photo: the first one under the photos tab.
    await openPicker(tester);
    await tester.tap(find.byKey(const ValueKey('gallery-kind-photo')));
    await settle(tester, const Duration(seconds: 2));
    expect(find.byIcon(Icons.play_arrow_rounded), findsNothing);
    final side = tester.getSize(find.byType(GridView)).width / 3;
    final corner = tester.getRect(
      find.byKey(const ValueKey('gallery-preview-0')),
    );
    await tester.tapAt(Offset(corner.right - side / 2, corner.top + side / 2));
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

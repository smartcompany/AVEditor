import 'dart:async';

import 'package:aveditor/main.dart';
import 'package:aveditor/navigation/app_navigator.dart';
import 'package:aveditor/screens/tiktok_upload_screen.dart';
import 'package:aveditor/widgets/upload_video_card.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

import 'support/fixtures.dart';
import 'support/harness.dart';

/// TEST_CASES.md — TT. The cover shows the whole video, whatever its shape.
void main() {
  initBinding();

  testWidgets('TT1 cover in the shape of the video', (tester) async {
    await ensureFirebase();
    final fixtures = await Fixtures.create();
    await tester.pumpWidget(const AveditorApp());
    await settle(tester, const Duration(seconds: 1));
    final nav = AppNavigator.key.currentState!;
    for (final (name, aspect, path) in [
      ('wide', 16 / 9, await fixtures.landscapeVideo()),
      ('tall', 9 / 16, await fixtures.shortsVideo()),
      ('square', 1.0, await fixtures.squareVideo()),
    ]) {
      unawaited(
        nav.push(
          MaterialPageRoute<void>(
            builder: (_) => TikTokUploadScreen(
              videoPath: path,
              videoDuration: const Duration(seconds: 5),
            ),
          ),
        ),
      );
      final inCard = find.descendant(
        of: find.byType(UploadVideoCard),
        matching: find.byType(Image),
      );
      await pumpUntil(
        tester,
        () => inCard.evaluate().isNotEmpty,
        reason: '$name cover',
      );
      await settle(tester, const Duration(milliseconds: 500));
      // The full-size cover takes the quick one's place meanwhile.
      await pumpUntil(
        tester,
        () => inCard.evaluate().length == 1,
        reason: '$name final cover',
      );
      expect(
        tester.getSize(inCard).aspectRatio,
        closeTo(aspect, 0.02),
        reason: name,
      );
      await screenshot(tester, 'TT1_${name}_upload');

      await tester.tap(find.byIcon(Icons.edit));
      await settle(tester, const Duration(seconds: 3));
      final hero = find.byWidgetPredicate(
        (w) => w is AspectRatio && (w.aspectRatio - aspect).abs() < 0.02,
      );
      expect(hero, findsWidgets, reason: '$name picker');
      await screenshot(tester, 'TT1_${name}_picker');
      nav.popUntil((route) => route.isFirst);
      await settle(tester, const Duration(milliseconds: 600));
    }
  });
}

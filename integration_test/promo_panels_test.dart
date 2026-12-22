import 'dart:async';
import 'dart:io';

import 'package:aveditor/navigation/app_navigator.dart';
import 'package:aveditor/screens/photo/collage_screen.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:path/path.dart' as p;
import 'package:path_provider/path_provider.dart';

import 'support/harness.dart';

/// Not a test: real app screens for the promo video
/// (docs/store-promo/promo_video.py) that store_panels_test.dart lacks —
/// the speed bar and the collage. Run like store_panels_test.dart with
///   --dart-define=PANEL_CLIPS=/abs/folder  # hat.mp4, laugh.jpg, pink.jpg, …
///   --dart-define=PANEL_OUT=/abs/out       # writes ko/ en-US/ ja/ zh-Hans/
void main() {
  initBinding();
  const clips = String.fromEnvironment('PANEL_CLIPS');
  const out = String.fromEnvironment('PANEL_OUT');

  for (final (code, folder) in [
    ('ko', 'ko'),
    ('en', 'en-US'),
    ('ja', 'ja'),
    ('zh', 'zh-Hans'),
  ]) {
    testWidgets('promo panels $code', (tester) async {
      if (clips.isEmpty || out.isEmpty) {
        markTestSkipped('PANEL_CLIPS / PANEL_OUT not set');
        return;
      }
      await ensureFirebase();
      final dispatcher = tester.platformDispatcher;
      dispatcher.localeTestValue = Locale(code);
      dispatcher.localesTestValue = [Locale(code)];
      addTearDown(dispatcher.clearLocaleTestValue);
      addTearDown(dispatcher.clearLocalesTestValue);

      Future<void> shot(String name) async {
        final png = await screenshotBytes(tester, 'promo_${code}_$name');
        await Directory(p.join(out, folder)).create(recursive: true);
        await File(p.join(out, folder, '$name.png')).writeAsBytes(png!);
      }

      final tmp = await getTemporaryDirectory();
      final clip = p.join(tmp.path, 'promo_hat.mp4');
      await File(p.join(clips, 'hat.mp4')).copy(clip);
      final id = await openEditor(tester, [clip]);
      addTearDown(() async {
        // Close the editor first: it saves the project on the way out.
        AppNavigator.key.currentState?.popUntil((route) => route.isFirst);
        await Future<void>.delayed(const Duration(seconds: 2));
        await storage.delete(id);
      });
      await settle(tester, const Duration(seconds: 3));
      await selectClipAt(tester, 1500);
      await tester.tap(find.byKey(const ValueKey('editor-tool-speed')));
      await settle(tester, const Duration(seconds: 1));
      await shot('speed_1x');
      await tester.tap(find.byKey(const ValueKey('clip-speed-2x')));
      await settle(tester, const Duration(seconds: 3));
      await shot('speed_2x');

      final photos = [
        for (final name in ['laugh', 'pink', 'curly', 'hood'])
          await File(p.join(clips, '$name.jpg')).readAsBytes(),
      ];
      unawaited(
        AppNavigator.key.currentState!.push(
          MaterialPageRoute<void>(
            builder: (_) => CollageScreen(photos: photos),
          ),
        ),
      );
      await settle(tester, const Duration(seconds: 3));
      await shot('collage');
    });
  }
}

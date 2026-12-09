import 'dart:io';

import 'package:aveditor/models/media_asset.dart';
import 'package:aveditor/services/text_template_pack_service.dart';
import 'package:aveditor/widgets/timeline_widget.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:path/path.dart' as p;
import 'package:path_provider/path_provider.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'support/fixtures.dart';
import 'support/harness.dart';

/// TEST_CASES.md BG1: a motion background added to a 16:9 project is the
/// square master center-cropped to 1920x1080, the whole 10 s loop as a video clip that fills
/// the frame.
///
/// Needs the server catalog: `npm run dev` in server/ and
/// `--dart-define=TEXT_PACK_BASE_URL=http://localhost:3000/`.
void main() {
  initBinding();
  late Fixtures fixtures;

  setUpAll(() async {
    await ensureFirebase();
    fixtures = await Fixtures.create();
    // A stored override would beat the dart-define.
    final prefs = await SharedPreferences.getInstance();
    await prefs.remove(TextTemplatePackService.remoteBaseUrlKey);
    await TextTemplatePackService.instance.refresh();
  });

  testWidgets('BG1 motion background fills a 16:9 frame', (tester) async {
    final id = await createProject([
      await fixtures.solidVideo(
        'bg_green_landscape.mp4',
        color: 'green',
        width: 1280,
        height: 720,
      ),
    ]);
    await openSavedProject(tester, id);
    final clipMs = (await loadSaved(
      id,
    )).segments.single.duration.inMilliseconds;

    await tapAddMedia(tester);
    await tester.tap(find.text(l10n(tester).addMediaSourceBackgrounds));
    final motionBadge = find.byKey(const ValueKey('bg-motion-bg_motion_blob'));
    await pumpUntil(
      tester,
      () => motionBadge.evaluate().isNotEmpty,
      reason: 'motion backgrounds listed',
    );
    // Let the animated WebP previews download and play a little.
    await settle(tester, const Duration(seconds: 3));
    await screenshot(tester, 'bg1_picker');

    await tester.tap(motionBadge);
    await settle(tester, const Duration(milliseconds: 300));
    await tester.tap(find.byType(FilledButton).last);
    await pumpUntil(
      tester,
      () =>
          find.byType(TimelineWidget).evaluate().isNotEmpty &&
          timelineMediaIds(tester).length == 2,
      reason: 'motion background appended',
      timeout: const Duration(seconds: 60),
    );
    await settle(tester, const Duration(seconds: 2));

    final saved = await loadSaved(id);
    final seg = saved.segments.last;
    final asset = saved.assetById(seg.mediaId)!;
    expect(asset.kind, MediaAssetKind.video);
    expect(asset.duration.inMilliseconds, closeTo(10000, 150));
    expect(seg.duration.inMilliseconds, closeTo(10000, 150));
    expect(asset.isEnding, isFalse);
    final tmp = (await getTemporaryDirectory()).path;
    expect(
      File(p.join(tmp, 'bg_bg_motion_blob_v2_1920x1080.mp4')).existsSync(),
      isTrue,
      reason: '16:9 project crops the square master to 1920x1080',
    );

    await panPlayheadTo(tester, clipMs + 2500);
    await settle(tester, const Duration(seconds: 1));
    await screenshot(tester, 'bg1_preview');
  });

  testWidgets('BG2 still background fills a 9:16 frame', (tester) async {
    final id = await createProject([
      await fixtures.solidVideo(
        'bg_blue_portrait.mp4',
        color: 'blue',
        width: 720,
        height: 1280,
      ),
    ]);
    await openSavedProject(tester, id);
    final clipMs = (await loadSaved(
      id,
    )).segments.single.duration.inMilliseconds;

    await tapAddMedia(tester);
    await tester.tap(find.text(l10n(tester).addMediaSourceBackgrounds));
    final stars = find.text('Stars');
    await pumpUntil(
      tester,
      () => find.text('Curtain (Motion)').evaluate().isNotEmpty,
      reason: 'backgrounds listed',
    );
    // The grid builds lazily: scroll Stars into view.
    await tester.scrollUntilVisible(
      stars,
      300,
      scrollable: find
          .descendant(
            of: find.byType(GridView),
            matching: find.byType(Scrollable),
          )
          .first,
    );
    await settle(tester, const Duration(seconds: 1));
    await screenshot(tester, 'bg2_picker');
    await tester.tap(stars);
    await settle(tester, const Duration(milliseconds: 300));
    await tester.tap(find.byType(FilledButton).last);
    await pumpUntil(
      tester,
      () =>
          find.byType(TimelineWidget).evaluate().isNotEmpty &&
          timelineMediaIds(tester).length == 2,
      reason: 'still background appended',
      timeout: const Duration(seconds: 60),
    );
    await settle(tester, const Duration(seconds: 2));

    final saved = await loadSaved(id);
    final asset = saved.assetById(saved.segments.last.mediaId)!;
    expect(asset.kind, MediaAssetKind.image);
    expect(saved.segments.last.duration.inMilliseconds, closeTo(5000, 50));
    final tmp = (await getTemporaryDirectory()).path;
    expect(
      File(p.join(tmp, 'bg_bg_stars_v2_1080x1920.jpg')).existsSync(),
      isTrue,
      reason: '9:16 project crops the square master to 1080x1920',
    );

    await panPlayheadTo(tester, clipMs + 2500);
    await settle(tester, const Duration(seconds: 1));
    await screenshot(tester, 'bg2_preview');
  });
}

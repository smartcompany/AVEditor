import 'package:aveditor/l10n/app_localizations.dart';
import 'package:aveditor/screens/youtube_upload_screen.dart';
import 'package:aveditor/services/media_pick_batch.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:video_player/video_player.dart';

import 'support/fixtures.dart';
import 'support/harness.dart';

/// Y1: the YouTube upload thumbnail shows a frame for a multi-clip project
/// (its sourcePath is only a folder anchor, not a video).
void main() {
  initBinding();

  testWidgets('Y1 upload thumbnail shows a frame for a multi-clip project', (
    tester,
  ) async {
    await ensureFirebase();
    final fixtures = await Fixtures.create();
    // Gallery picks on iPhone are stored by reference: no copy in the
    // project, so sourcePath becomes the empty folder anchor.
    final id = await storage.createFromImports(
      MediaPickBatch(
        items: [
          MediaPickItem(
            path: await fixtures.landscapeVideo(),
            libraryAssetId: 'lib-1',
            copyIntoProject: false,
          ),
          MediaPickItem(
            path: await fixtures.shortsVideo(),
            libraryAssetId: 'lib-2',
            copyIntoProject: false,
          ),
        ],
      ),
    );
    final project = await loadSaved(id);
    debugPrint('[Y1] sourcePath=${project.sourcePath}');
    await tester.pumpWidget(
      MaterialApp(
        localizationsDelegates: AppLocalizations.localizationsDelegates,
        supportedLocales: AppLocalizations.supportedLocales,
        home: YouTubeUploadScreen(project: project),
      ),
    );
    await pumpUntil(
      tester,
      () =>
          find.byType(VideoPlayer).evaluate().isNotEmpty ||
          find.byIcon(Icons.broken_image_outlined).evaluate().isNotEmpty,
      reason: 'thumbnail preview settled',
    );
    await screenshot(tester, 'Y1_thumbnail');
    expect(find.byIcon(Icons.broken_image_outlined), findsNothing);
    expect(find.byType(VideoPlayer), findsWidgets);
  });
}

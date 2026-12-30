import 'dart:io';

import 'package:aveditor/l10n/app_localizations.dart';
import 'package:aveditor/services/media_pick_batch.dart';
import 'package:aveditor/services/video_import_service.dart';
import 'package:aveditor/widgets/video_trim_bar.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

import 'support/harness.dart';

/// iOS: the gallery preview plays a library video with a Photos-style trim
/// bar and no select / back buttons; the trimmed range reaches the import.
/// Host first adds a ~10s video to the simulator's library and grants Photos.
void main() {
  initBinding();

  testWidgets('I1 preview trims a library video into the import', (
    tester,
  ) async {
    if (Platform.isAndroid) {
      markTestSkipped('Android picks in the system photo picker');
      return;
    }
    await ensureFirebase();
    MediaPickBatch? picked;
    await tester.pumpWidget(
      MaterialApp(
        locale: const Locale('ko'),
        localizationsDelegates: AppLocalizations.localizationsDelegates,
        supportedLocales: AppLocalizations.supportedLocales,
        home: Builder(
          builder: (context) => Scaffold(
            body: Center(
              child: ElevatedButton(
                onPressed: () async {
                  picked = await VideoImportService().pickFromGallery(context);
                },
                child: const Text('open'),
              ),
            ),
          ),
        ),
      ),
    );
    await tester.tap(find.text('open'));
    await pumpUntil(
      tester,
      () => find.byIcon(Icons.play_arrow_rounded).evaluate().isNotEmpty,
      reason: 'a video tile in the grid',
    );
    await settle(tester, const Duration(seconds: 1));

    // Newest first: the fixture video is the first tile. Tapping a tile
    // picks it; its corner button opens the preview.
    await tester.tap(find.byKey(const ValueKey('gallery-preview-0')));
    await pumpUntil(
      tester,
      () => find.byType(VideoTrimBar).evaluate().isNotEmpty,
      reason: 'trim bar in the preview',
    );
    await settle(tester, const Duration(seconds: 2));
    expect(find.byType(FilledButton), findsNothing);
    expect(find.byType(OutlinedButton), findsNothing);
    await screenshot(tester, 'I1_preview');

    final bar = tester.getRect(find.byType(VideoTrimBar));
    const hw = VideoTrimBar.handleWidth;
    final strip = bar.width - hw * 2;
    // Start handle to ~30%, end handle back to ~70%.
    await tester.dragFrom(
      Offset(bar.left + hw / 2, bar.center.dy),
      Offset(strip * 0.3, 0),
    );
    await settle(tester, const Duration(milliseconds: 600));
    await tester.dragFrom(
      Offset(bar.right - hw / 2, bar.center.dy),
      Offset(-strip * 0.3, 0),
    );
    await settle(tester, const Duration(seconds: 2));
    await screenshot(tester, 'I1_trimmed');

    await tester.tap(find.byIcon(Icons.close));
    await settle(tester, const Duration(seconds: 1));
    // Trimming picked the clip; its tile shows the cut length.
    expect(find.byIcon(Icons.content_cut_rounded), findsOneWidget);
    await screenshot(tester, 'I1_grid');

    await tester.tap(find.textContaining('추가'));
    await pumpUntil(tester, () => picked != null, reason: 'picker result');
    final item = picked!.items.single;
    debugPrint(
      '[I1] trim start=${item.trimStart?.inMilliseconds} '
      'end=${item.trimEnd?.inMilliseconds} '
      'duration=${item.duration?.inMilliseconds}',
    );
    final duration = item.duration!;
    expect(item.trimStart, isNotNull);
    expect(item.trimEnd, isNotNull);
    final startFrac = item.trimStart!.inMilliseconds / duration.inMilliseconds;
    final endFrac = item.trimEnd!.inMilliseconds / duration.inMilliseconds;
    expect(startFrac, closeTo(0.3, 0.08));
    expect(endFrac, closeTo(0.7, 0.08));
  });
}

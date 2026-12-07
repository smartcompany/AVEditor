import 'package:aveditor/l10n/app_localizations.dart';
import 'dart:io';

import 'package:aveditor/screens/gallery_picker_screen.dart';
import 'package:aveditor/services/media_pick_batch.dart';
import 'package:aveditor/services/video_import_service.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

import 'support/harness.dart';

/// Android: the gallery tab hands off to the system photo picker (no
/// READ_MEDIA_* permission). The host checks the picker activity is on top.
void main() {
  initBinding();

  testWidgets('gallery tab opens the system photo picker on Android', (
    tester,
  ) async {
    await ensureFirebase();
    MediaPickBatch? picked;
    await tester.pumpWidget(
      MaterialApp(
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
    await settle(tester, const Duration(seconds: 2));
    expect(find.byType(GalleryPickerScreen), findsOneWidget);
    debugPrint('SYSTEM_PICKER_WAIT');
    // Host checks the picker is on top, picks two items and taps Add.
    await pumpUntil(
      tester,
      () => picked != null,
      reason: 'system picker result',
      timeout: const Duration(seconds: 60),
    );
    final items = picked!.items;
    for (final item in items) {
      debugPrint(
        'PICKED ${item.path} copy=${item.copyIntoProject} '
        'bytes=${File(item.path).lengthSync()}',
      );
    }
    expect(items, hasLength(2));
    expect(items.every((item) => item.copyIntoProject), isTrue);
    expect(items.every((item) => item.libraryAssetId == null), isTrue);
    expect(items.every((item) => File(item.path).lengthSync() > 0), isTrue);
  });
}

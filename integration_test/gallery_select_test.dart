import 'dart:io';

import 'package:aveditor/l10n/app_localizations.dart';
import 'package:aveditor/screens/gallery_picker_screen.dart';
import 'package:aveditor/theme/app_theme.dart';
import 'package:aveditor/utils/gallery_albums.dart';
import 'package:aveditor/widgets/editor_dock_chrome.dart';
import 'package:aveditor/widgets/gallery_filter_tabs.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

import 'support/harness.dart';

/// iOS: tapping a tile picks it (tray + count), tapping again or the tray
/// thumbnail drops it, and the corner button / long press open the preview.
/// Needs Photos access and a non-empty library on the simulator.
void main() {
  initBinding();

  testWidgets('I2 tap picks, corner button and long press preview', (
    tester,
  ) async {
    if (Platform.isAndroid) {
      markTestSkipped('Android picks in the system photo picker');
      return;
    }
    await ensureFirebase();
    await tester.pumpWidget(
      MaterialApp(
        locale: const Locale('ko'),
        localizationsDelegates: AppLocalizations.localizationsDelegates,
        supportedLocales: AppLocalizations.supportedLocales,
        home: Builder(
          builder: (context) => Scaffold(
            body: Center(
              child: ElevatedButton(
                onPressed: () => GalleryPickerScreen.open(
                  context,
                  mode: GalleryPickerMode.editorImport,
                ),
                child: const Text('open'),
              ),
            ),
          ),
        ),
      ),
    );
    await tester.tap(find.text('open'));
    final preview0 = find.byKey(const ValueKey('gallery-preview-0'));
    final preview1 = find.byKey(const ValueKey('gallery-preview-1'));
    await pumpUntil(
      tester,
      () => preview1.evaluate().isNotEmpty,
      reason: 'two tiles in the grid',
    );
    await settle(tester, const Duration(seconds: 1));
    final tray = find.byKey(const Key('gallery-selected-tray'));
    expect(tray, findsNothing);

    final trayItems = find.byWidgetPredicate(
      (w) =>
          w.key is ValueKey<String> &&
          (w.key! as ValueKey<String>).value.startsWith('gallery-tray-'),
    );

    // Tap the middle of tile 0, then tile 1: both picked, in order.
    final r0 = tester.getRect(preview0);
    final tileSide = tester.getSize(find.byType(GridView)).width / 3;
    final centre0 = Offset(r0.right - tileSide / 2, r0.top + tileSide / 2);
    final r1 = tester.getRect(preview1);
    final centre1 = Offset(r1.right - tileSide / 2, r1.top + tileSide / 2);
    await tester.tapAt(centre0);
    await settle(tester, const Duration(milliseconds: 400));
    await tester.tapAt(centre1);
    await settle(tester, const Duration(milliseconds: 400));
    expect(tray, findsOneWidget);
    expect(trayItems, findsNWidgets(2));
    await screenshot(tester, 'I2_two_picked');

    // Tap tile 1 again: dropped.
    await tester.tapAt(centre1);
    await settle(tester, const Duration(milliseconds: 400));
    expect(trayItems, findsOneWidget);

    // Tray thumbnail drops the last one: tray disappears.
    await tester.tap(trayItems.first);
    await settle(tester, const Duration(milliseconds: 400));
    expect(tray, findsNothing);

    // Corner button opens the preview without picking.
    await tester.tap(preview0);
    await pumpUntil(
      tester,
      () => find.byIcon(Icons.close).evaluate().isNotEmpty,
      reason: 'preview from the corner button',
    );
    await settle(tester, const Duration(seconds: 1));
    await screenshot(tester, 'I2_preview');
    await tester.tap(find.byIcon(Icons.close));
    await settle(tester, const Duration(seconds: 1));
    expect(tray, findsNothing);

    // Long press opens it too.
    await tester.longPressAt(centre1);
    await pumpUntil(
      tester,
      () => find.byIcon(Icons.close).evaluate().isNotEmpty,
      reason: 'preview from a long press',
    );
    await tester.tap(find.byIcon(Icons.close));
    await settle(tester, const Duration(seconds: 1));
    expect(tray, findsNothing);
  });

  testWidgets('I3 albums and media kinds are tabs, latest videos first', (
    tester,
  ) async {
    if (Platform.isAndroid) {
      markTestSkipped('Android picks in the system photo picker');
      return;
    }
    await tester.pumpWidget(
      MaterialApp(
        theme: AppTheme.dark(),
        locale: const Locale('ko'),
        localizationsDelegates: AppLocalizations.localizationsDelegates,
        supportedLocales: AppLocalizations.supportedLocales,
        home: const GalleryPickerScreen(mode: GalleryPickerMode.editorImport),
      ),
    );
    final preview0 = find.byKey(const ValueKey('gallery-preview-0'));
    await pumpUntil(
      tester,
      () => preview0.evaluate().isNotEmpty,
      reason: 'recent videos',
    );
    await settle(tester, const Duration(seconds: 1));
    int tiles() => find
        .byWidgetPredicate(
          (w) =>
              w.key is ValueKey<String> &&
              (w.key! as ValueKey<String>).value.startsWith('gallery-preview-'),
        )
        .evaluate()
        .length;
    bool kindOn(String kind) => tester
        .widget<EditorDockTabLabel>(find.byKey(ValueKey('gallery-kind-$kind')))
        .selected;

    // Opens on recents + videos; the old title is gone.
    expect(find.text('갤러리'), findsNothing);
    expect(find.text('최근 항목'), findsOneWidget);
    expect(kindOn('video'), isTrue);
    expect(find.byIcon(Icons.play_arrow_rounded), findsNWidgets(tiles()));
    await screenshot(tester, 'I3_videos');

    // Pick a video, then a photo from the other tab: both stay picked.
    final side = tester.getSize(find.byType(GridView)).width / 3;
    Offset firstTile() {
      final r = tester.getRect(preview0);
      return Offset(r.right - side / 2, r.top + side / 2);
    }

    await tester.tapAt(firstTile());
    await tester.tap(find.byKey(const ValueKey('gallery-kind-photo')));
    await settle(tester, const Duration(seconds: 2));
    expect(kindOn('photo'), isTrue);
    expect(find.byIcon(Icons.play_arrow_rounded), findsNothing);
    await tester.tapAt(firstTile());
    await settle(tester, const Duration(milliseconds: 400));
    expect(find.byIcon(Icons.check_rounded), findsOneWidget);
    expect(find.text('2개 선택됨'), findsOneWidget);
    await screenshot(tester, 'I3_photos');

    // Fast switching ends on the tab tapped last.
    await tester.tap(find.byKey(const ValueKey('gallery-kind-video')));
    await tester.tap(find.byKey(const ValueKey('gallery-kind-photo')));
    await tester.tap(find.byKey(const ValueKey('gallery-kind-live')));
    await settle(tester, const Duration(seconds: 2));
    expect(kindOn('live'), isTrue);
    expect(find.text('2개 선택됨'), findsOneWidget);
    await screenshot(tester, 'I3_live');
    if (tiles() == 0) {
      expect(find.text('여기에는 라이브 사진이 없어요.'), findsOneWidget);
    }

    // Another album keeps the media kind.
    await tester.tap(find.byKey(const ValueKey('gallery-kind-photo')));
    await settle(tester, const Duration(seconds: 1));
    final tabs = tester.widget<GalleryAlbumMenu>(find.byType(GalleryAlbumMenu));
    debugPrint(
      '[it] albums ${[for (final a in tabs.albums) '${a.name}=${a.logName}']}',
    );
    if (tabs.albums.length > 1) {
      final other = tabs.albums[1];
      await tester.tap(find.byKey(const Key('gallery-album-menu')));
      await tester.pumpAndSettle();
      await tester.tap(find.byKey(ValueKey('gallery-album-${other.id}')));
      await settle(tester, const Duration(seconds: 2));
      final now = tester.widget<GalleryAlbumMenu>(
        find.byType(GalleryAlbumMenu),
      );
      expect(now.selectedId, other.id);
      expect(kindOn('photo'), isTrue);
      await screenshot(tester, 'I3_album');
    }
  });
}

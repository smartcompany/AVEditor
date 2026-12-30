import 'dart:io';
import 'dart:typed_data';

import 'package:aveditor/l10n/app_localizations.dart';
import 'package:aveditor/models/photo_edit.dart';
import 'package:aveditor/screens/photo/batch_edit_screen.dart';
import 'package:aveditor/screens/photo/canvas_screen.dart';
import 'package:aveditor/screens/photo/collage_screen.dart';
import 'package:aveditor/screens/photo/photo_hub_screen.dart';
import 'package:aveditor/screens/photo/photo_share_screen.dart';
import 'package:aveditor/services/photo_render.dart';
import 'package:aveditor/theme/app_theme.dart';
import 'package:aveditor/utils/photo_filters.dart';
import 'package:aveditor/widgets/photo_save_gate.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:image/image.dart' as img;

import 'support/fixtures.dart';
import 'support/harness.dart';

/// TEST_CASES.md — P1–P5 photo tools (collage, canvas, batch edit, share).
/// Saving needs Photos add access on the simulator (grant before the run).
void main() {
  initBinding();
  late Fixtures fixtures;
  late Uint8List red;
  late Uint8List blue;
  late Uint8List landscape;
  late Uint8List portrait;

  setUpAll(() async {
    await ensureFirebase();
    // Save tests check the save itself; P7 checks the gate.
    PhotoSaveGate.bypass = true;
    fixtures = await Fixtures.create();
    red = await File(
      await fixtures.solidPhoto('p_red.jpg', color: 'red', width: 800, height: 600),
    ).readAsBytes();
    blue = await File(
      await fixtures.solidPhoto('p_blue.jpg', color: 'blue', width: 600, height: 800),
    ).readAsBytes();
    landscape = await File(await fixtures.landscapePhoto()).readAsBytes();
    portrait = await File(await fixtures.portraitPhoto()).readAsBytes();
  });

  Widget app(Widget home) => MaterialApp(
    theme: AppTheme.dark(),
    locale: const Locale('ko'),
    localizationsDelegates: AppLocalizations.localizationsDelegates,
    supportedLocales: AppLocalizations.supportedLocales,
    home: home,
  );

  img.Image decodeJpeg(Uint8List bytes) => img.decodeJpg(bytes)!;

  testWidgets('P1 renderer: collage / canvas / batch output', (tester) async {
    final r = await PhotoRender.decode(red);
    final b = await PhotoRender.decode(blue);

    // Collage 2 side by side, 4:5, no gaps: left red, right blue.
    final layout = collageLayoutsFor(2).first;
    var size = PhotoRender.frameSize(4 / 5);
    var picture = await PhotoRender.record(
      size,
      (c) => PhotoRender.paintCollage(c, size, [r, b], layout),
    );
    var out = decodeJpeg(await PhotoRender.encodeJpeg(picture));
    expect(out.width, 1536);
    expect(out.height, 1920);
    expect(out.getPixel(200, 960).r, greaterThan(200));
    expect(out.getPixel(1300, 960).b, greaterThan(200));

    // Canvas 9:16 on white at 80%: photo in the middle, white at the top.
    size = PhotoRender.frameSize(9 / 16);
    picture = await PhotoRender.record(
      size,
      (c) => PhotoRender.paintCanvas(
        c,
        size,
        r,
        CanvasBackground.white,
        scale: 0.8,
      ),
    );
    out = decodeJpeg(await PhotoRender.encodeJpeg(picture));
    expect(out.width, 1080);
    expect(out.getPixel(540, 20).g, greaterThan(230));
    expect(out.getPixel(540, 960).r, greaterThan(200));
    expect(out.getPixel(540, 960).g, lessThan(60));

    // Batch: 1:1 crop with the mono filter → square and grey.
    final batchSize = PhotoRender.batchSize(const Size(800, 600), PhotoRatio.square);
    expect(batchSize, const Size(600, 600));
    picture = await PhotoRender.record(
      batchSize,
      (c) => PhotoRender.paintBatch(
        c,
        batchSize,
        r,
        matrix: kPhotoFilters.firstWhere((f) => f.id == 'mono').matrix,
      ),
    );
    out = decodeJpeg(await PhotoRender.encodeJpeg(picture));
    final px = out.getPixel(300, 300);
    expect((px.r - px.g).abs(), lessThan(12));
    expect((px.r - px.b).abs(), lessThan(12));
  });

  testWidgets('P2 collage screen swaps cells and saves to the share page', (
    tester,
  ) async {
    await tester.pumpWidget(
      app(CollageScreen(photos: [landscape, portrait, red])),
    );
    await pumpUntil(
      tester,
      () => find.byKey(const Key('collage-preview')).evaluate().isNotEmpty,
      reason: 'collage preview',
    );
    await settle(tester, const Duration(milliseconds: 500));
    // Swap the big left cell with the top-right one.
    final rect = tester.getRect(find.byKey(const Key('collage-preview')));
    await tester.tapAt(rect.centerLeft + const Offset(40, 0));
    await settle(tester, const Duration(milliseconds: 300));
    await tester.tapAt(rect.topRight + const Offset(-40, 40));
    await settle(tester, const Duration(milliseconds: 300));
    await tester.tap(find.text('넓게'));
    await tester.tap(find.text('둥글게'));
    await settle(tester, const Duration(milliseconds: 400));
    await screenshot(tester, 'P2_collage');

    await tester.tap(find.byKey(const Key('photo-tool-save')));
    await pumpUntil(
      tester,
      () => find.byType(PhotoShareScreen).evaluate().isNotEmpty,
      reason: 'share page after save',
      timeout: const Duration(seconds: 30),
    );
    await settle(tester, const Duration(milliseconds: 600));
    expect(find.text('앨범에 저장했어요'), findsOneWidget);
    expect(find.byKey(const ValueKey('photo-share-facebook')), findsOneWidget);
    expect(find.byKey(const ValueKey('photo-share-instagram')), findsOneWidget);
    expect(find.text('기타'), findsOneWidget);
    expect(find.text('YouTube'), findsNothing);
    expect(find.text('TikTok'), findsNothing);
    expect(find.text('사진 공유'), findsOneWidget);
    await screenshot(tester, 'P5_share');
    // Back returns to the collage with its settings, ready to save again.
    await tester.tap(find.byType(BackButton));
    await settle(tester, const Duration(milliseconds: 600));
    expect(find.byType(CollageScreen), findsOneWidget);
    final wide = tester.widget<ChoiceChip>(
      find.widgetWithText(ChoiceChip, '넓게'),
    );
    expect(wide.selected, isTrue);
    expect(
      tester
          .widget<FilledButton>(find.byKey(const Key('photo-tool-save')))
          .onPressed,
      isNotNull,
    );
  });

  testWidgets('P3 canvas screen', (tester) async {
    await tester.pumpWidget(app(CanvasScreen(photo: landscape)));
    await pumpUntil(
      tester,
      () => find.byKey(const Key('canvas-preview')).evaluate().isNotEmpty,
      reason: 'canvas preview',
    );
    await tester.tap(find.text('9:16'));
    await settle(tester, const Duration(milliseconds: 400));
    await screenshot(tester, 'P3_canvas');
  });

  testWidgets('P4 batch edit saves every photo', (tester) async {
    await tester.pumpWidget(
      app(BatchEditScreen(photos: [landscape, portrait, red])),
    );
    await pumpUntil(
      tester,
      () => find.byKey(const Key('batch-preview')).evaluate().isNotEmpty,
      reason: 'batch preview',
    );
    await tester.tap(find.text('1:1'));
    await tester.tap(find.byKey(const ValueKey('batch-filter-warm')));
    await settle(tester, const Duration(milliseconds: 400));
    await screenshot(tester, 'P4_batch');
    await tester.tap(find.byKey(const Key('photo-tool-save')));
    await pumpUntil(
      tester,
      () => find.byType(PhotoShareScreen).evaluate().isNotEmpty,
      reason: 'share page after batch save',
      timeout: const Duration(seconds: 60),
    );
    final share = tester.widget<PhotoShareScreen>(find.byType(PhotoShareScreen));
    expect(share.paths, hasLength(3));
    for (final path in share.paths) {
      final saved = decodeJpeg(await File(path).readAsBytes());
      expect(saved.width, saved.height, reason: '1:1 crop');
    }
  });

  testWidgets('P6 hub → canvas picks one photo from the library', (
    tester,
  ) async {
    if (Platform.isAndroid) {
      markTestSkipped('Android picks in the system photo picker');
      return;
    }
    await tester.pumpWidget(app(const PhotoHubScreen()));
    await settle(tester, const Duration(milliseconds: 400));
    await screenshot(tester, 'P6_hub');
    await tester.tap(find.byKey(const Key('photo-tool-canvas')));
    final first = find.byKey(const ValueKey('gallery-preview-0'));
    await pumpUntil(
      tester,
      () => first.evaluate().isNotEmpty,
      reason: 'photos in the picker',
    );
    await settle(tester, const Duration(seconds: 1));
    // Photos only: no video length badges.
    expect(find.byIcon(Icons.play_arrow_rounded), findsNothing);
    final r = tester.getRect(first);
    final side = tester.getSize(find.byType(GridView)).width / 3;
    await tester.tapAt(Offset(r.right - side / 2, r.top + side / 2));
    await settle(tester, const Duration(milliseconds: 300));
    await tester.tap(find.textContaining('추가'));
    await pumpUntil(
      tester,
      () => find.byType(CanvasScreen).evaluate().isNotEmpty,
      reason: 'canvas opens with the pick',
    );
    await pumpUntil(
      tester,
      () => find.byKey(const Key('canvas-preview')).evaluate().isNotEmpty,
      reason: 'picked photo decoded',
    );
  });

  testWidgets('P7 free user sees ad / subscribe before saving', (tester) async {
    PhotoSaveGate.bypass = false;
    addTearDown(() => PhotoSaveGate.bypass = true);
    await tester.pumpWidget(app(CanvasScreen(photo: landscape)));
    await pumpUntil(
      tester,
      () => find.byKey(const Key('canvas-preview')).evaluate().isNotEmpty,
      reason: 'canvas preview',
    );
    await tester.tap(find.byKey(const Key('photo-tool-save')));
    await pumpUntil(
      tester,
      () => find.byKey(const Key('photo-save-gate')).evaluate().isNotEmpty,
      reason: 'save gate for a free user',
    );
    await settle(tester, const Duration(milliseconds: 500));
    expect(find.text('광고 보고 저장'), findsOneWidget);
    expect(find.text('구독하고 광고 없이 저장'), findsOneWidget);
    await screenshot(tester, 'P7_gate');
    // Closing the sheet saves nothing.
    await tester.tapAt(const Offset(20, 80));
    await settle(tester, const Duration(milliseconds: 600));
    expect(find.byType(PhotoShareScreen), findsNothing);
    expect(find.byType(CanvasScreen), findsOneWidget);
  });
}

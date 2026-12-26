import 'dart:async';
import 'dart:io';
import 'dart:ui' as ui;

import 'package:aveditor/main.dart';
import 'package:aveditor/models/text_overlay.dart';
import 'package:aveditor/models/thumbnail_draft.dart';
import 'package:aveditor/navigation/app_navigator.dart';
import 'package:aveditor/screens/thumbnail_editor_screen.dart';
import 'package:aveditor/services/media_pick_batch.dart';
import 'package:aveditor/widgets/video_preview.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:image/image.dart' as img;

import 'support/fixtures.dart';
import 'support/harness.dart';

/// TEST_CASES.md — TH. The YouTube thumbnail editor.
void main() {
  initBinding();

  testWidgets('TH1–TH4 texts, layout, own photo, going on later', (
    tester,
  ) async {
    await ensureFirebase();
    final fixtures = await Fixtures.create();
    final clip = File('${Directory.systemTemp.path}/th_real.mp4');
    final data = await rootBundle.load('assets/showcase/garni.mp4');
    await clip.writeAsBytes(Uint8List.sublistView(data));
    final id = await storage.createFromImports(
      MediaPickBatch.paths([clip.path]),
    );
    final project = await loadSaved(id);
    await skipCoachMarks();
    await tester.pumpWidget(const AveditorApp());
    await settle(tester, const Duration(seconds: 1));
    ThumbnailResult? result;
    Future<void> open({double aspect = 9 / 16, ThumbnailDraft? draft}) async {
      result = null;
      unawaited(
        AppNavigator.key.currentState!
            .push<ThumbnailResult>(
              MaterialPageRoute(
                builder: (_) => ThumbnailEditorScreen(
                  project: project,
                  aspect: aspect,
                  draft: draft,
                ),
              ),
            )
            .then((value) => result = value),
      );
      await settle(tester, const Duration(milliseconds: 600));
      await pumpUntil(
        tester,
        () => find.byType(VideoPreviewWithOverlays).evaluate().isNotEmpty,
        reason: 'picture shown',
      );
      await settle(tester, const Duration(seconds: 1));
    }

    Future<void> tapKey(String key) async {
      await tester.tap(find.byKey(Key(key)));
      await settle(tester, const Duration(milliseconds: 400));
    }

    Future<ui.Image> confirm() async {
      await tester.tap(find.byIcon(Icons.check));
      await pumpUntil(tester, () => result != null, reason: 'saved');
      final codec = await ui.instantiateImageCodec(
        await File(result!.path).readAsBytes(),
      );
      return (await codec.getNextFrame()).image;
    }

    VideoPreviewWithOverlays shown() => tester.widget<VideoPreviewWithOverlays>(
      find.byType(VideoPreviewWithOverlays),
    );

    /// The picture on screen covers the same part as on the saved one.
    void expectPictureInPlace(ThumbnailLayout layout) {
      final frame = tester.getRect(find.byType(VideoPreviewWithOverlays));
      final picture = tester.getRect(
        find.descendant(
          of: find.byType(VideoPreviewWithOverlays),
          matching: find.byType(Image),
        ),
      );
      final wanted = layout.pictureRect(frame.size).shift(frame.topLeft);
      expect(picture.left, closeTo(wanted.left, 1));
      expect(picture.top, closeTo(wanted.top, 1));
      expect(picture.right, closeTo(wanted.right, 1));
      expect(picture.bottom, closeTo(wanted.bottom, 1));
      final button = tester.getRect(find.byIcon(Icons.check));
      expect(frame.top, greaterThan(button.bottom));
    }

    // TH1: three texts of different kinds, each at its own place.
    await open();
    expectPictureInPlace(ThumbnailLayout.fill);
    await tapKey('thumbnail-tool-layout');
    await tapKey('thumbnail-layout-titleBand');
    expectPictureInPlace(ThumbnailLayout.titleBand);
    await tapKey('thumbnail-tool-text');
    await screenshot(tester, 'TH1_kinds');
    for (final (kind, text) in [
      ('title', '가르니 신전 가면'),
      ('accent', '이건 꼭 보세요'),
      ('caption', '여기 진짜 예뻐요!'),
    ]) {
      await tapKey('thumbnail-text-$kind');
      final added = shown().overlays.last;
      shown().onRequestEdit!(added);
      await settle(tester, const Duration(milliseconds: 500));
      await tester.enterText(find.byType(EditableText).first, text);
      await settle(tester, const Duration(milliseconds: 300));
      if (kind == 'caption') await screenshot(tester, 'TH1_typing');
      shown().onEditingComplete!(added.text);
      await settle(tester, const Duration(milliseconds: 500));
    }
    expect(shown().overlays.map((TextOverlay o) => o.text), [
      '가르니 신전 가면',
      '이건 꼭 보세요',
      '여기 진짜 예뻐요!',
    ]);
    await screenshot(tester, 'TH1_texts');
    final upright = await confirm();
    expect((upright.width, upright.height), (1080, 1920));
    final first = await File(result!.path).readAsBytes();
    reportFrame('TH1_saved', first);

    // TH2: the saved picture has the colours, outline and the black band.
    final image = img.decodePng(first)!;
    int count(int top, int bottom, bool Function(img.Pixel) test) {
      var found = 0;
      for (var y = top; y < bottom; y += 2) {
        for (var x = 0; x < image.width; x += 2) {
          if (test(image.getPixel(x, y))) found++;
        }
      }
      return found;
    }

    expect(
      count(0, 350, (p) => p.r > 230 && p.g > 210 && p.b < 110),
      greaterThan(1000),
      reason: 'yellow line',
    );
    expect(
      count(0, 350, (p) => p.r > 240 && p.g > 240 && p.b > 240),
      greaterThan(1000),
      reason: 'white line',
    );
    expect(
      count(1380, 1500, (p) => p.r < 12 && p.g < 12 && p.b < 12),
      greaterThan(1000),
      reason: 'caption outline',
    );

    // TH3: opened again it goes on; now with the user's own photo.
    final draft = result!.draft;
    final photo = await fixtures.frameAt(clip.path, const Duration(seconds: 1));
    await open(
      draft: ThumbnailDraft(
        scrub: draft.scrub,
        photo: Uint8List.fromList(photo),
        usePhoto: true,
        layout: ThumbnailLayout.whole,
        filterIndex: draft.filterIndex,
        overlays: draft.overlays,
      ),
    );
    expect(shown().overlays, hasLength(3));
    await screenshot(tester, 'TH3_photo');
    await confirm();
    expect(result!.draft.usePhoto, isTrue);
    reportFrame('TH3_saved', await File(result!.path).readAsBytes());

    // TH4: a sideways video gets a sideways thumbnail.
    await open(aspect: 16 / 9);
    expectPictureInPlace(ThumbnailLayout.fill);
    await tapKey('thumbnail-tool-text');
    for (final kind in ['title', 'accent', 'caption']) {
      await tapKey('thumbnail-text-$kind');
    }
    await screenshot(tester, 'TH4_wide');
    final wide = await confirm();
    reportFrame('TH4_saved', await File(result!.path).readAsBytes());
    expect((wide.width, wide.height), (1920, 1080));
  });
}

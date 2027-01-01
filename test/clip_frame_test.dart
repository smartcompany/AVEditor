import 'dart:typed_data';
import 'dart:ui' as ui;

import 'package:aveditor/l10n/app_localizations.dart';
import 'package:aveditor/models/canvas_ratio.dart';
import 'package:aveditor/models/clip_frame.dart';
import 'package:aveditor/models/clip_segment.dart';
import 'package:aveditor/models/export_quality_profile.dart';
import 'package:aveditor/models/media_asset.dart';
import 'package:aveditor/models/video_project.dart';
import 'package:aveditor/screens/clip_frame_screen.dart';
import 'package:aveditor/services/composition_segments.dart';
import 'package:aveditor/services/editor_history.dart';
import 'package:aveditor/services/export_service.dart';
import 'package:aveditor/utils/clip_segment_ops.dart';
import 'package:aveditor/utils/crop_rect.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

const _frame = ClipFrame(
  quarterTurns: 1,
  crop: Rect.fromLTRB(0.125, 0.25, 0.625, 0.75),
);

ClipSegment _clip(String id, {String media = 'a', ClipFrame? frame}) =>
    ClipSegment(
      id: id,
      mediaId: media,
      start: Duration.zero,
      end: const Duration(seconds: 4),
      frame: frame ?? ClipFrame.none,
    );

VideoProject _project(List<ClipSegment> segments) => VideoProject(
  id: 'p',
  sourcePath: '/p/media/a.mp4',
  duration: const Duration(seconds: 4),
  segments: segments,
  mediaAssets: [
    for (final id in {for (final s in segments) s.mediaId!})
      MediaAsset(
        id: id,
        fileName: 'media/$id.mp4',
        kind: MediaAssetKind.video,
        duration: const Duration(seconds: 4),
      ),
  ],
);

void main() {
  group('ClipFrame', () {
    test('four turns bring the same crop back', () {
      final once = _frame.turned();
      expect(once.quarterTurns, 2);
      expect(once.crop, const Rect.fromLTRB(0.25, 0.125, 0.75, 0.625));
      expect(once.turned().turned().turned(), _frame);
    });

    test('size swaps sides on a quarter turn, then crops', () {
      expect(_frame.sizeOf(1920, 1080), (width: 540, height: 960));
      expect(ClipFrame.none.sizeOf(1920, 1080), (width: 1920, height: 1080));
    });

    test('survives the project file; older projects have none', () {
      final saved = _clip('1', frame: _frame).toJson();
      expect(ClipSegment.fromJson(saved).frame, _frame);
      expect(_clip('1').toJson().containsKey('frame'), isFalse);
      expect(ClipSegment.fromJson(_clip('1').toJson()).frame, ClipFrame.none);
      expect(ClipFrame.fromJson({'turns': 9}), ClipFrame.none);
    });
  });

  group('on the timeline', () {
    test('a split keeps the frame on both parts', () {
      final parts = splitSegmentsAt([
        _clip('1', frame: _frame),
      ], const Duration(seconds: 2));
      expect(parts.map((s) => s.frame), [_frame, _frame]);
    });

    test('the preview is rebuilt, and the native side gets the frame', () {
      final plain = [_clip('1')];
      final framed = [_clip('1', frame: _frame)];
      expect(
        timelineCompositionSignature(framed),
        isNot(timelineCompositionSignature(plain)),
      );
      final parts = splitSegmentsAt(plain, const Duration(seconds: 2));
      parts[1] = parts[1].copyWith(frame: _frame);
      expect(timelineCompositionSignature(parts).split('|'), hasLength(2));

      final project = _project(plain)..setClipFrame('1', _frame);
      final encoded = encodeCompositionSegments(
        project.segments,
        project: project,
      ).single;
      expect(encoded['frame'], _frame.toJson());
      expect(encoded['canvasFrame'], _frame.toJson());
      expect(encoded, isNot(contains('canvasAspect')));
    });

    test('the native side gets the ratio the user chose, once', () {
      final project = _project([_clip('1'), _clip('2')])
        ..canvas = CanvasRatio.vertical;
      final encoded = encodeCompositionSegments(
        project.segments,
        project: project,
      );
      expect([for (final s in encoded) ?s['canvasAspect']], [9 / 16]);
    });

    test('a clip on its own takes the canvas along, one of several not', () {
      final alone = _project([_clip('1')])..setClipFrame('1', _frame);
      expect(alone.canvasFrame, _frame);
      // Another clip joins: the canvas stays, and goes on following its clip.
      final joined = alone.copyWith(
        segments: [
          ...alone.segments,
          _clip('2', media: 'b'),
        ],
      );
      expect(joined.canvasFrame, _frame);
      joined.setClipFrame('2', const ClipFrame(quarterTurns: 2));
      expect(joined.canvasFrame, _frame);
      joined.setClipFrame('1', ClipFrame.none);
      expect(joined.canvasFrame, ClipFrame.none);

      final several = _project([_clip('1'), _clip('2', media: 'b')])
        ..setClipFrame('1', _frame);
      expect(several.canvasFrame, ClipFrame.none);
      expect(several.segments.first.frame, _frame);
    });

    test('undo and the project file bring the canvas back', () {
      final project = _project([_clip('1')]);
      final before = EditorSnapshot.fromProject(project);
      project.setClipFrame('1', _frame);
      final reopened = VideoProject.fromJson(
        project.toJson(),
        sourcePath: project.sourcePath,
      );
      expect(reopened.canvasFrame, _frame);
      expect(reopened.segments.single.frame, _frame);
      before.applyTo(project);
      expect(project.canvasFrame, ClipFrame.none);
      expect(project.segments.single.frame, ClipFrame.none);
    });

    test('a framed clip is never copied without encoding', () {
      bool copies(VideoProject project) => ExportService.canStreamCopy(
        project: project,
        rasters: const [],
        quality: ExportQualityProfile.recommended,
      );
      final project = _project([_clip('1')]);
      expect(copies(project), isTrue);
      project.setClipFrame('1', _frame);
      expect(copies(project), isFalse);
    });
  });

  group('crop rectangle', () {
    test('a ratio takes the largest part that fits around the middle', () {
      // 1:1 of a 16:9 picture.
      final crop = cropForRatio(ClipFrame.whole, 9 / 16);
      expect(crop.height, 1);
      expect(crop.width, closeTo(9 / 16, 1e-9));
      expect(crop.center.dx, closeTo(0.5, 1e-9));
      final right = cropForRatio(const Rect.fromLTRB(0.8, 0, 1, 1), 0.5);
      expect(right.right, closeTo(1, 1e-9));
    });

    test('dragging stays inside, keeps the far corner and the ratio', () {
      const crop = Rect.fromLTRB(0.2, 0.2, 0.6, 0.6);
      expect(moveCrop(crop, const Offset(1, -1)).topRight, const Offset(1, 0));
      final free = resizeCrop(
        crop,
        const Offset(-1, 0.1),
        left: true,
        top: true,
      );
      expect(free.bottomRight, crop.bottomRight);
      expect(free.left, closeTo(0, 1e-9));
      expect(free.top, closeTo(0.3, 1e-9));
      for (final by in const [Offset(3, 0), Offset(-3, -3), Offset(0, 0.2)]) {
        final kept = resizeCrop(crop, by, left: false, top: false, ratio: 0.5);
        expect(kept.topLeft, crop.topLeft);
        expect(kept.width / kept.height, closeTo(0.5, 1e-6));
        expect(kept.bottom, lessThanOrEqualTo(1 + 1e-9));
        expect(kept.width, greaterThanOrEqualTo(minCropSide * 0.5 - 1e-9));
      }
    });
  });

  testWidgets('crop page: ratio, turn, corner drag, done', (tester) async {
    final still = await tester.runAsync(() async {
      final recorder = ui.PictureRecorder();
      Canvas(recorder).drawColor(Colors.teal, BlendMode.src);
      final image = await recorder.endRecording().toImage(160, 90);
      final data = await image.toByteData(format: ui.ImageByteFormat.png);
      return data!.buffer.asUint8List();
    });
    ClipFrame? result;
    await tester.pumpWidget(
      MaterialApp(
        localizationsDelegates: AppLocalizations.localizationsDelegates,
        supportedLocales: AppLocalizations.supportedLocales,
        home: Builder(
          builder: (context) => TextButton(
            onPressed: () async => result = await Navigator.of(context).push(
              MaterialPageRoute<ClipFrame>(
                builder: (_) => ClipFrameScreen(
                  initial: ClipFrame.none,
                  loadStill: () async => still! as Uint8List?,
                ),
              ),
            ),
            child: const Text('open'),
          ),
        ),
      ),
    );
    await tester.tap(find.text('open'));
    await tester.runAsync(() async {
      for (var i = 0; i < 20; i++) {
        await tester.pump(const Duration(milliseconds: 50));
        await Future<void>.delayed(const Duration(milliseconds: 20));
      }
    });
    await tester.tap(find.byKey(const ValueKey('clip-frame-square')));
    await tester.pump();
    await tester.tap(find.byKey(const Key('clip-frame-turn')));
    await tester.pump();
    final area = tester.getRect(find.byKey(const Key('clip-frame-crop')));
    expect(area.width / area.height, closeTo(9 / 16, 0.01));
    // Square across the whole width: pull its lower right corner to half.
    final corner = Offset(area.right - 1, area.center.dy + area.width / 2 - 1);
    await tester.dragFrom(corner, Offset(-area.width / 2, -area.width / 2));
    await tester.pump();
    await tester.tap(find.byKey(const Key('clip-frame-done')));
    await tester.pumpAndSettle();
    expect(result!.quarterTurns, 1);
    final size = result!.sizeOf(1600, 900);
    expect(size.width, closeTo(size.height, 2));
    expect(size.width, closeTo(450, 30));
  });
}

import 'dart:convert';
import 'dart:io';
import 'dart:math' as math;
import 'dart:typed_data';
import 'dart:ui' as ui;

import 'package:aveditor/models/text_entrance_animation.dart';
import 'package:aveditor/models/text_fx.dart';
import 'package:aveditor/models/text_overlay.dart';
import 'package:aveditor/models/video_effect.dart';
import 'package:aveditor/services/sticker_storage_service.dart';
import 'package:aveditor/services/text_pack_image_cache.dart';
import 'package:aveditor/services/text_template_pack_service.dart';
import 'package:aveditor/utils/text_fx_eval.dart';
import 'package:aveditor/widgets/overlay_ink_metrics.dart';
import 'package:aveditor/widgets/overlay_geometry.dart';
import 'package:aveditor/widgets/overlay_fonts.dart';
import 'package:aveditor/widgets/overlay_text_layout.dart';
import 'package:aveditor/widgets/text_entrance.dart';
import 'package:aveditor/widgets/video_effect_paint.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/widgets.dart';
import 'package:path/path.dart' as p;

/// A rendered overlay ready to be composited onto the video.
@immutable
class OverlayRaster {
  const OverlayRaster({
    required this.overlay,
    this.file,
    this.sequenceDir,
    this.frameCount,
    this.frameRate = exportEntranceFps,
    this.sequenceDurationMs,
    this.loop = false,
    this.canvasSize,
    this.rect,
    this.frameRects,
  }) : assert(
         (file != null) ^ (sequenceDir != null),
         'Provide either a static file or an animated sequence',
       );

  final TextOverlay overlay;

  /// Static full-frame PNG (no entrance animation).
  final File? file;

  /// Directory of `frame_0001.png` … for entrance animation / sticker GIF.
  final Directory? sequenceDir;
  final int? frameCount;
  final double frameRate;

  /// One-loop duration in ms (GIF length or entrance length).
  final int? sequenceDurationMs;

  /// When true, native burns cycle frames for the whole overlay span.
  final bool loop;

  /// Frame the PNGs were painted for, when they are cut to their painted
  /// pixels ([rect] / [frameRects]); null for full-frame PNGs (stickers).
  final ui.Size? canvasSize;

  /// Where the static [file] sits in [canvasSize].
  final ui.Rect? rect;

  /// Where each `frame_NNNN.png` of [sequenceDir] sits in [canvasSize].
  final List<ui.Rect>? frameRects;

  bool get isAnimated => sequenceDir != null && (frameCount ?? 0) > 0;
}

const double exportEntranceFps = 24;
const double exportStickerFps = 15;
const double exportEffectFps = 24;

/// Effects are drawn at most this large (short side) and scaled up by the
/// exporter: soft little shapes lose nothing, and a full-size loop would take
/// several times as long to draw.
const int exportEffectShortSide = 720;

/// The same when there are only wide soft glows, which make heavy PNGs.
const int exportGlowShortSide = 270;

/// Paints text overlays with Flutter's own text engine, then composites via
/// the native OS exporter (AVFoundation / Media3).
class OverlayRasterService {
  const OverlayRasterService();

  /// Paints [overlays] onto transparent [width] x [height] PNGs in [outputDir].
  Future<List<OverlayRaster>> renderAll(
    List<TextOverlay> overlays, {
    required int width,
    required int height,
    required Directory outputDir,
    String? projectDir,

    /// Share of [overlays] done (0–1), after each one.
    void Function(double done)? onProgress,
  }) async {
    // Warm faces (incl. Basic → Noto KR fallback) before measuring / painting.
    await OverlayFonts.waitFor(
      Future.wait([
        for (final o in overlays)
          if (o.isText && o.text.trim().isNotEmpty) ensureOverlayFonts(o),
      ]),
    );

    final rendered = <OverlayRaster>[];
    // The same effect used twice is drawn once.
    final effects = <String, OverlayRaster>{};
    final canvasSize = ui.Size(width.toDouble(), height.toDouble());
    for (var i = 0; i < overlays.length; i++) {
      if (i > 0) onProgress?.call(i / overlays.length);
      final overlay = overlays[i];
      if (overlay.isEffect) {
        final effect = overlay.effect;
        if (effect == null) continue;
        final key = jsonEncode(effect.toJson());
        final drawn = effects[key] ??= await renderEffectLoop(
          overlay,
          effect: effect,
          width: width,
          height: height,
          outputDir: Directory(p.join(outputDir.path, 'overlay_${i}_effect')),
          onProgress: (done) => onProgress?.call((i + done) / overlays.length),
        );
        rendered.add(
          OverlayRaster(
            overlay: overlay,
            sequenceDir: drawn.sequenceDir,
            frameCount: drawn.frameCount,
            frameRate: drawn.frameRate,
            sequenceDurationMs: drawn.sequenceDurationMs,
            loop: true,
          ),
        );
        continue;
      }

      if (overlay.isSticker) {
        final sticker = await renderStickerSequence(
          overlay,
          width: width,
          height: height,
          outputDir: Directory(p.join(outputDir.path, 'overlay_${i}_seq')),
          projectDir: projectDir,
        );
        if (sticker != null) rendered.add(sticker);
        continue;
      }

      if (overlay.text.trim().isEmpty) continue;

      final fx = resolveOverlayFx(overlay);
      if (fx != null) {
        rendered.addAll(
          await renderFxRasters(
            overlay,
            fx: fx,
            width: width,
            height: height,
            outputDir: outputDir,
            index: i,
          ),
        );
        continue;
      }

      final anim = resolveOverlayAnimation(overlay);
      if (!anim.isNone) {
        final seqDir = Directory(p.join(outputDir.path, 'overlay_${i}_seq'));
        await seqDir.create(recursive: true);
        final frameRects = await renderEntranceSequence(
          overlay,
          animation: anim,
          width: width,
          height: height,
          outputDir: seqDir,
        );
        rendered.add(
          OverlayRaster(
            overlay: overlay,
            sequenceDir: seqDir,
            frameCount: frameRects.length,
            canvasSize: canvasSize,
            frameRects: frameRects,
            frameRate: exportEntranceFps,
            sequenceDurationMs: resolvedEntranceDuration(
              overlay: overlay,
              animation: anim,
            ).inMilliseconds,
          ),
        );
        continue;
      }

      final cut = await renderCroppedPng(overlay, width: width, height: height);
      final file = File(p.join(outputDir.path, 'overlay_$i.png'));
      await file.writeAsBytes(cut.png, flush: true);
      rendered.add(
        OverlayRaster(
          overlay: overlay,
          file: file,
          canvasSize: canvasSize,
          rect: cut.rect,
        ),
      );
    }
    onProgress?.call(1);
    return rendered;
  }

  /// One loop of [effect] as whole-frame PNGs; the exporter repeats them.
  @visibleForTesting
  Future<OverlayRaster> renderEffectLoop(
    TextOverlay overlay, {
    required VideoEffect effect,
    required int width,
    required int height,
    required Directory outputDir,
    void Function(double done)? onProgress,
  }) async {
    await VideoEffectSprites.shared.ensure();
    await outputDir.create(recursive: true);
    final scale = math.min(
      1.0,
      (effect.layers.every((layer) => layer.shape == EffectShape.glow)
              ? exportGlowShortSide
              : exportEffectShortSide) /
          math.min(width, height),
    );
    final size = ui.Size(
      (width * scale).roundToDouble(),
      (height * scale).roundToDouble(),
    );
    final loopMs = effect.loop.inMilliseconds;
    final count = (loopMs / 1000 * exportEffectFps).round();
    for (var f = 0; f < count; f++) {
      final recorder = ui.PictureRecorder();
      paintVideoEffect(
        Canvas(recorder),
        size,
        effect,
        effect.loop * (f / count),
      );
      final picture = recorder.endRecording();
      final image = await picture.toImage(
        size.width.round(),
        size.height.round(),
      );
      picture.dispose();
      final data = await image.toByteData(format: ui.ImageByteFormat.png);
      image.dispose();
      if (data == null)
        throw StateError('Failed to encode effect ${effect.id}');
      final name = 'frame_${(f + 1).toString().padLeft(4, '0')}.png';
      await File(
        p.join(outputDir.path, name),
      ).writeAsBytes(data.buffer.asUint8List());
      onProgress?.call((f + 1) / count);
    }
    return OverlayRaster(
      overlay: overlay,
      sequenceDir: outputDir,
      frameCount: count,
      frameRate: exportEffectFps,
      sequenceDurationMs: loopMs,
      loop: true,
    );
  }

  /// Text FX title as timed pieces: intro frames, one still while resting,
  /// outro frames. When something moves while resting, one sequence covers
  /// the whole span instead. Each piece's overlay carries its own start/end.
  @visibleForTesting
  Future<List<OverlayRaster>> renderFxRasters(
    TextOverlay overlay, {
    required TextFx fx,
    required int width,
    required int height,
    required Directory outputDir,
    required int index,
    double fps = exportEntranceFps,
  }) async {
    final images = TextPackImageCache.instance;
    await Future.wait(fx.imageUrls.map((u) => images.ensure(images.fxKey(u))));

    final spanMs = (overlay.end - overlay.start).inMilliseconds;
    final timing = TextFxTiming.of(fx, spanMs, text: overlay.text);
    final fontSize = overlayBoxForFrame(
      overlay,
      frameWidth: width.toDouble(),
    ).fontSize;
    TextFxFrame frameAt(int elapsedMs) => evaluateTextFx(
      fx: fx,
      text: overlay.text,
      elapsedMs: elapsedMs,
      spanMs: spanMs,
      fontSize: fontSize,
    );

    Future<OverlayRaster> sequence(String name, int fromMs, int toMs) async {
      final dir = Directory(p.join(outputDir.path, 'overlay_${index}_$name'));
      await dir.create(recursive: true);
      final lengthMs = math.min(
        toMs - fromMs,
        TextEntranceAnimation.maxContinuousMs,
      );
      final count = math.max(2, (lengthMs / 1000 * fps).ceil() + 1);
      final rects = <ui.Rect>[];
      for (var f = 0; f < count; f++) {
        final elapsed = fromMs + (lengthMs * f / (count - 1)).round();
        final cut = await renderCroppedPng(
          overlay,
          width: width,
          height: height,
          fx: frameAt(elapsed),
        );
        final file = 'frame_${(f + 1).toString().padLeft(4, '0')}.png';
        await File(p.join(dir.path, file)).writeAsBytes(cut.png, flush: true);
        rects.add(cut.rect);
      }
      return OverlayRaster(
        overlay: overlay.copyWith(
          start: overlay.start + Duration(milliseconds: fromMs),
          end: overlay.start + Duration(milliseconds: toMs),
        ),
        sequenceDir: dir,
        frameCount: count,
        frameRate: fps,
        sequenceDurationMs: lengthMs,
        canvasSize: ui.Size(width.toDouble(), height.toDouble()),
        frameRects: rects,
      );
    }

    final introMs = textFxIntroSpanMs(fx, timing);
    final outroMs = textFxOutroSpanMs(fx, timing);
    final restFrom = introMs;
    final restTo = spanMs - outroMs;
    if (fx.animatesWhileHolding || restTo - restFrom < 1000 / fps) {
      return [await sequence('fx', 0, spanMs)];
    }

    final pieces = <OverlayRaster>[];
    if (introMs > 0) pieces.add(await sequence('intro', 0, introMs));
    final still = await renderCroppedPng(
      overlay,
      width: width,
      height: height,
      fx: frameAt(restFrom),
    );
    final stillFile = File(p.join(outputDir.path, 'overlay_${index}_rest.png'));
    await stillFile.writeAsBytes(still.png, flush: true);
    pieces.add(
      OverlayRaster(
        overlay: overlay.copyWith(
          start: overlay.start + Duration(milliseconds: restFrom),
          end: overlay.start + Duration(milliseconds: restTo),
        ),
        file: stillFile,
        canvasSize: ui.Size(width.toDouble(), height.toDouble()),
        rect: still.rect,
      ),
    );
    if (outroMs > 0) pieces.add(await sequence('outro', restTo, spanMs));
    return pieces;
  }

  /// Decodes a sticker GIF into a full-frame transparent PNG sequence that
  /// loops for the clip duration (`loop: true` on the native overlay map).
  @visibleForTesting
  Future<OverlayRaster?> renderStickerSequence(
    TextOverlay overlay, {
    required int width,
    required int height,
    required Directory outputDir,
    String? projectDir,
    double fps = exportStickerFps,
  }) async {
    final relative = overlay.stickerLocalPath;
    if (relative == null || relative.isEmpty) return null;
    final root = projectDir;
    if (root == null || root.isEmpty) return null;

    final gifFile = File(StickerStorageService.absolutePath(root, relative));
    if (!await gifFile.exists()) return null;

    final bytes = await gifFile.readAsBytes();
    final codec = await ui.instantiateImageCodec(bytes);
    try {
      final frameCount = codec.frameCount;
      if (frameCount <= 0) return null;

      final frames = <ui.FrameInfo>[];
      var totalMs = 0;
      for (var i = 0; i < frameCount; i++) {
        final info = await codec.getNextFrame();
        frames.add(info);
        final d = info.duration.inMilliseconds;
        totalMs += d > 0 ? d : (1000 / fps).round();
      }
      if (totalMs <= 0) {
        totalMs = math.max(1, (frameCount / fps * 1000).round());
      }

      await outputDir.create(recursive: true);
      for (var i = 0; i < frames.length; i++) {
        final png = await renderStickerFrameToPng(
          overlay,
          frame: frames[i].image,
          width: width,
          height: height,
        );
        frames[i].image.dispose();
        final name = 'frame_${(i + 1).toString().padLeft(4, '0')}.png';
        await File(p.join(outputDir.path, name)).writeAsBytes(png, flush: true);
      }

      final effectiveFps = frameCount / (totalMs / 1000.0);
      return OverlayRaster(
        overlay: overlay,
        sequenceDir: outputDir,
        frameCount: frameCount,
        frameRate: effectiveFps.isFinite && effectiveFps > 0
            ? effectiveFps
            : fps,
        sequenceDurationMs: totalMs,
        loop: true,
      );
    } finally {
      // Codec has no dispose on all platforms; frames are disposed above.
    }
  }

  /// PNG sequence covering the entrance (or full crawl span); export holds
  /// the last frame after. Returns where each frame sits in the frame.
  @visibleForTesting
  Future<List<ui.Rect>> renderEntranceSequence(
    TextOverlay overlay, {
    required TextEntranceAnimation animation,
    required int width,
    required int height,
    required Directory outputDir,
    double fps = exportEntranceFps,
  }) async {
    final duration = resolvedEntranceDuration(
      overlay: overlay,
      animation: animation,
    );
    final durationSec = duration.inMilliseconds / 1000.0;
    final maxFrames =
        (TextEntranceAnimation.maxContinuousMs / 1000.0 * fps).ceil() + 1;
    final frameCount = math
        .max(2, (durationSec * fps).ceil() + 1)
        .clamp(2, maxFrames);
    final box = overlayBoxForFrame(overlay, frameWidth: width.toDouble());
    final fitted = fitScrollToFrame(
      animation,
      overlay: overlay,
      box: box,
      frameWidth: width.toDouble(),
      frameHeight: height.toDouble(),
    );
    final rects = <ui.Rect>[];
    for (var f = 0; f < frameCount; f++) {
      final progress = (f / (frameCount - 1)).clamp(0.0, 1.0);
      final entrance = evaluateTextEntrance(
        animationId: fitted.id,
        animation: fitted,
        text: overlay.text,
        progress: progress,
        fontSize: box.fontSize,
        slotCount: () {
          final composition = TextTemplatePackService.instance
              .itemById(overlay.packItemId)
              ?.composition;
          if (composition == null) return null;
          return composition.paintedSlotCount(overlay.text);
        }(),
      );
      final cut = await renderCroppedPng(
        overlay,
        width: width,
        height: height,
        entrance: entrance,
      );
      final name = 'frame_${(f + 1).toString().padLeft(4, '0')}.png';
      await File(
        p.join(outputDir.path, name),
      ).writeAsBytes(cut.png, flush: true);
      rects.add(cut.rect);
    }
    return rects;
  }

  @visibleForTesting
  Offset textOriginFor(
    TextOverlay overlay, {
    required int width,
    required int height,
  }) {
    final box = overlayBoxForFrame(overlay, frameWidth: width.toDouble());
    final template = resolveOverlayTemplate(overlay);
    final padH = overlayTextPadH(fontSize: box.fontSize, template: template);
    final contentMaxWidth = (box.width - padH * 2).clamp(1.0, box.width);
    final style = overlayTextFillStyle(
      color: overlay.color,
      fontSize: box.fontSize,
      style: overlay.style,
      fontFamily: overlay.fontFamily,
    );
    final paintMaxWidth = overlayPaintMaxWidth(
      text: overlay.text,
      style: style,
      contentMaxWidth: contentMaxWidth,
      textAlign: overlay.textAlign,
      fallbackFontSize: box.fontSize,
    );
    final painter = layoutOverlayText(
      text: overlay.text,
      color: overlay.color,
      fontSize: box.fontSize,
      maxWidth: paintMaxWidth,
      style: overlay.style,
      fontFamily: overlay.fontFamily,
      textAlign: overlay.textAlign,
    );
    final origin = overlayTextOrigin(
      painter: painter,
      box: box,
      frameWidth: width.toDouble(),
      frameHeight: height.toDouble(),
    );
    painter.dispose();
    return origin;
  }

  @visibleForTesting
  Future<Uint8List> renderStickerFrameToPng(
    TextOverlay overlay, {
    required ui.Image frame,
    required int width,
    required int height,
  }) async {
    final box = overlayBoxForFrame(overlay, frameWidth: width.toDouble());
    final recorder = ui.PictureRecorder();
    final canvas = Canvas(
      recorder,
      Rect.fromLTWH(0, 0, width.toDouble(), height.toDouble()),
    );

    final centre = OverlayGeometry.boxCenter(
      previewW: width.toDouble(),
      previewH: height.toDouble(),
      box: box,
    );
    canvas.save();
    canvas.translate(centre.dx, centre.dy);
    if (box.rotation != 0) {
      canvas.rotate(box.rotation);
    }
    final dst = Rect.fromCenter(
      center: Offset.zero,
      width: box.width,
      height: box.height,
    );
    paintImage(
      canvas: canvas,
      rect: dst,
      image: frame,
      fit: BoxFit.fill,
      filterQuality: FilterQuality.medium,
    );
    canvas.restore();

    final picture = recorder.endRecording();
    try {
      final image = await picture.toImage(width, height);
      try {
        final data = await image.toByteData(format: ui.ImageByteFormat.png);
        if (data == null) {
          throw StateError('Failed to encode sticker ${overlay.id}');
        }
        return data.buffer.asUint8List();
      } finally {
        image.dispose();
      }
    } finally {
      picture.dispose();
    }
  }

  @visibleForTesting
  Future<Uint8List> renderToPng(
    TextOverlay overlay, {
    required int width,
    required int height,
    TextEntranceState? entrance,
    TextFxFrame? fx,
  }) async {
    final picture = await _paint(
      overlay,
      width: width,
      height: height,
      entrance: entrance,
      fx: fx,
    );
    try {
      final image = await picture.toImage(width, height);
      try {
        final data = await image.toByteData(format: ui.ImageByteFormat.png);
        if (data == null) {
          throw StateError('Failed to encode overlay ${overlay.id}');
        }
        return data.buffer.asUint8List();
      } finally {
        image.dispose();
      }
    } finally {
      picture.dispose();
    }
  }

  /// Like [renderToPng], but the PNG holds only the painted pixels, with
  /// [rect] saying where they sit in the frame. A caption line is a small
  /// part of the frame: encoding and decoding the whole transparent frame for
  /// every caption and animation frame made exports with many captions crawl.
  /// The bounds come from the pixels themselves, so glows, particles and
  /// moving FX are never clipped.
  Future<({Uint8List png, ui.Rect rect})> renderCroppedPng(
    TextOverlay overlay, {
    required int width,
    required int height,
    TextEntranceState? entrance,
    TextFxFrame? fx,
  }) async {
    final picture = await _paint(
      overlay,
      width: width,
      height: height,
      entrance: entrance,
      fx: fx,
    );
    ui.Image? full;
    try {
      full = await picture.toImage(width, height);
      final raw = await full.toByteData(format: ui.ImageByteFormat.rawRgba);
      if (raw == null) {
        throw StateError('Failed to read overlay ${overlay.id}');
      }
      final bounds = paintedPixelBounds(
        raw.buffer.asUint32List(raw.offsetInBytes, width * height),
        width: width,
        height: height,
      );
      // Nothing painted (e.g. the first frame of a fade-in): one clear pixel.
      final cut = bounds ?? const ui.Rect.fromLTWH(0, 0, 1, 1);
      final recorder = ui.PictureRecorder();
      Canvas(recorder).drawImageRect(
        full,
        cut,
        ui.Rect.fromLTWH(0, 0, cut.width, cut.height),
        Paint()..blendMode = BlendMode.src,
      );
      final croppedPicture = recorder.endRecording();
      try {
        final cropped = await croppedPicture.toImage(
          cut.width.round(),
          cut.height.round(),
        );
        try {
          final data = await cropped.toByteData(format: ui.ImageByteFormat.png);
          if (data == null) {
            throw StateError('Failed to encode overlay ${overlay.id}');
          }
          return (png: data.buffer.asUint8List(), rect: cut);
        } finally {
          cropped.dispose();
        }
      } finally {
        croppedPicture.dispose();
      }
    } finally {
      full?.dispose();
      picture.dispose();
    }
  }

  Future<ui.Picture> _paint(
    TextOverlay overlay, {
    required int width,
    required int height,
    TextEntranceState? entrance,
    TextFxFrame? fx,
  }) async {
    final recorder = ui.PictureRecorder();
    await paintOn(
      Canvas(
        recorder,
        Rect.fromLTWH(0, 0, width.toDouble(), height.toDouble()),
      ),
      overlay,
      width: width,
      height: height,
      entrance: entrance,
      fx: fx,
    );
    return recorder.endRecording();
  }

  /// Draws [overlay] where the preview shows it on a [width] x [height] frame.
  Future<void> paintOn(
    Canvas canvas,
    TextOverlay overlay, {
    required int width,
    required int height,
    TextEntranceState? entrance,
    TextFxFrame? fx,
  }) async {
    // Same nudge on every frame: the face's ink must be measured first.
    await OverlayInkMetrics.ensure(
      overlayInkProbeStyle(overlay.fontFamily),
    ).timeout(const Duration(seconds: 2), onTimeout: () {});
    final box = overlayBoxForFrame(overlay, frameWidth: width.toDouble());

    // The preview rotates the whole chrome about the box centre; rotating the
    // canvas the same way keeps the text layout itself identical.
    if (box.rotation != 0) {
      final centre = OverlayGeometry.boxCenter(
        previewW: width.toDouble(),
        previewH: height.toDouble(),
        box: box,
      );
      canvas
        ..save()
        ..translate(centre.dx, centre.dy)
        ..rotate(box.rotation)
        ..translate(-centre.dx, -centre.dy);
    }
    paintOverlayTextLayer(
      canvas: canvas,
      overlay: overlay,
      box: box,
      frameWidth: width.toDouble(),
      frameHeight: height.toDouble(),
      entrance: entrance,
      fx: fx,
    );
    if (box.rotation != 0) canvas.restore();
  }
}

/// Smallest pixel-aligned rect holding every non-transparent pixel of
/// [pixels] (one RGBA word per pixel, row by row), or null when all are
/// clear. One pixel of margin keeps filtered edges intact.
@visibleForTesting
ui.Rect? paintedPixelBounds(
  Uint32List pixels, {
  required int width,
  required int height,
}) {
  bool rowEmpty(int y) {
    final start = y * width;
    for (var i = start; i < start + width; i++) {
      if (pixels[i] != 0) return false;
    }
    return true;
  }

  var top = 0;
  while (top < height && rowEmpty(top)) {
    top++;
  }
  if (top == height) return null;
  var bottom = height - 1;
  while (bottom > top && rowEmpty(bottom)) {
    bottom--;
  }
  var left = width;
  var right = -1;
  for (var y = top; y <= bottom; y++) {
    final row = y * width;
    // Only the columns outside what is already known need a look.
    for (var x = 0; x < left; x++) {
      if (pixels[row + x] != 0) {
        left = x;
        break;
      }
    }
    for (var x = width - 1; x > right; x--) {
      if (pixels[row + x] != 0) {
        right = x;
        break;
      }
    }
  }
  final l = math.max(0, left - 1);
  final t = math.max(0, top - 1);
  final r = math.min(width, right + 2);
  final b = math.min(height, bottom + 2);
  return ui.Rect.fromLTRB(
    l.toDouble(),
    t.toDouble(),
    r.toDouble(),
    b.toDouble(),
  );
}

import 'dart:async';
import 'dart:math' as math;
import 'dart:ui' as ui;

import 'package:aveditor/models/text_composition.dart';
import 'package:aveditor/models/text_entrance_animation.dart';
import 'package:aveditor/models/text_overlay.dart';
import 'package:aveditor/models/text_overlay_style.dart';
import 'package:aveditor/models/text_style_template.dart';
import 'package:aveditor/services/text_pack_image_cache.dart';
import 'package:aveditor/services/text_template_pack_service.dart';
import 'package:aveditor/utils/text_fx_eval.dart';
import 'package:aveditor/widgets/nine_slice_image.dart';
import 'package:aveditor/widgets/overlay_fonts.dart';
import 'package:aveditor/widgets/overlay_geometry.dart';
import 'package:aveditor/widgets/overlay_ink_metrics.dart';
import 'package:aveditor/widgets/text_composition_paint.dart';
import 'package:aveditor/widgets/text_entrance.dart';
import 'package:aveditor/widgets/text_fx_paint.dart';
import 'package:flutter/material.dart';

/// Soft floor so a single glyph still has a grab target; chrome hugs text.
const double minOverlayBoxWidth = 32;
const double minOverlayBoxHeight = 32;
const double maxOverlayBoxWidth = kOverlayFrameWidth * 1.3;
const double maxOverlayBoxHeight = kOverlayFrameHeight * 1.3;

/// Used when measuring an empty overlay so the box stays wide enough for a
/// short horizontal placeholder — not one glyph that forces vertical wrap.
const String kEmptyOverlayLayoutSample = '탭 해서 텍스트 입력';

/// Bundled font used for overlay text (DM Sans — not an Apple system face).
///
/// Pinned rather than inherited from the theme so the preview and the exported
/// video lay out identically — theme fonts are fetched at runtime and would
/// silently change line breaking.
const String overlayFontFamily = 'OverlayText';

/// Weight every overlay is painted in, except the lines of a multi-line
/// template, which name their own.
const FontWeight overlayTextWeight = FontWeight.w700;

/// System emoji faces — pack fonts (Noto Sans KR, Gaegu, …) have no emoji
/// glyphs, so without these Flutter often paints `?` (locale-independent).
const List<String> overlayEmojiFontFallback = [
  'Apple Color Emoji',
  'Noto Color Emoji',
  'Segoe UI Emoji',
];

/// Hangul / CJK faces for [overlayFontFamily] (DM Sans has Latin only).
///
/// Without these, empty-overlay hints like `탭 해서 텍스트 입력` paint as `?`
/// boxes on the simulator and devices when Basic text is selected.
const List<String> overlayCjkFontFallback = [
  'Apple SD Gothic Neo',
  'Noto Sans KR',
  'Noto Sans CJK KR',
  'Malgun Gothic',
  'Source Han Sans K',
  // Korean faces lack Japanese and Simplified Chinese forms (録, 涼, 终),
  // which then painted as `?` boxes.
  'Hiragino Sans',
  'Noto Sans CJK JP',
  'PingFang SC',
  'Noto Sans CJK SC',
  'sans-serif',
];

/// True for runs that should use the system emoji face (not the pack font).
///
/// Includes emoji blocks and dingbats like ✈ (U+2708) that packs use as icons;
/// those default to text presentation and show as `?` in Roboto / Noto Sans KR.
bool overlayRuneNeedsEmojiFont(int rune) {
  if (rune == 0xFE0F || rune == 0x200D || rune == 0x20E3) return true;
  if (rune >= 0x1F000 && rune <= 0x1FAFF) return true; // emoji & symbols
  if (rune >= 0x2600 && rune <= 0x27BF) return true; // misc + dingbats (✈)
  if (rune >= 0x2300 && rune <= 0x23FF) return true; // misc technical
  if (rune >= 0x2B00 && rune <= 0x2BFF) return true; // arrows etc.
  if (rune >= 0x1F1E6 && rune <= 0x1F1FF) return true; // flags
  return false;
}

/// Append U+FE0F after dingbats that have an emoji presentation (✈ → ✈️).
String overlayPromoteEmojiPresentation(String text) {
  const vs16 = 0xFE0F;
  final out = StringBuffer();
  final runes = text.runes.toList(growable: false);
  for (var i = 0; i < runes.length; i++) {
    final r = runes[i];
    out.writeCharCode(r);
    if (r >= 0x2600 && r <= 0x27BF) {
      final next = i + 1 < runes.length ? runes[i + 1] : null;
      if (next != vs16) out.writeCharCode(vs16);
    }
  }
  return out.toString();
}

/// Pack face for letters + system emoji face for icon/emoji runs.
TextSpan buildOverlayTextSpan({
  required String text,
  required TextStyle style,
}) {
  final normalized = overlayPromoteEmojiPresentation(text);
  final emojiStyle = style.copyWith(
    fontFamily: overlayEmojiFontFallback.first,
    fontFamilyFallback: overlayEmojiFontFallback.sublist(1),
  );

  final children = <InlineSpan>[];
  final buffer = StringBuffer();
  var inEmoji = false;

  void flush() {
    if (buffer.isEmpty) return;
    children.add(
      TextSpan(text: buffer.toString(), style: inEmoji ? emojiStyle : style),
    );
    buffer.clear();
  }

  for (final rune in normalized.runes) {
    final emoji = overlayRuneNeedsEmojiFont(rune);
    if (buffer.isEmpty) {
      inEmoji = emoji;
    } else if (emoji != inEmoji) {
      flush();
      inEmoji = emoji;
    }
    buffer.writeCharCode(rune);
  }
  flush();

  if (children.isEmpty) {
    return TextSpan(text: '', style: style);
  }
  if (children.length == 1) {
    return children.first as TextSpan;
  }
  return TextSpan(style: style, children: children);
}

Color overlayTextFillColor({
  required TextOverlayStyle style,
  required Color accent,
}) {
  switch (style) {
    case TextOverlayStyle.plain:
      return accent;
    case TextOverlayStyle.outline:
      return accent.computeLuminance() > 0.6 ? Colors.black : Colors.white;
    case TextOverlayStyle.box:
      return accent.computeLuminance() > 0.55 ? Colors.black : Colors.white;
    case TextOverlayStyle.boxDim:
      return Colors.white;
  }
}

Color overlayStyleBackgroundColor({
  required TextOverlayStyle style,
  required Color accent,
}) {
  switch (style) {
    case TextOverlayStyle.plain:
    case TextOverlayStyle.outline:
      return Colors.transparent;
    case TextOverlayStyle.box:
      return accent;
    case TextOverlayStyle.boxDim:
      return accent.withValues(alpha: 0.55);
  }
}

/// Maps the Shorts A-button cycle onto a [TextStyleTemplate].
TextStyleTemplate templateForBasicStyle(TextOverlayStyle style) {
  switch (style) {
    case TextOverlayStyle.plain:
      return TextStyleTemplateCatalog.classic;
    case TextOverlayStyle.outline:
      return TextStyleTemplateCatalog.outline;
    case TextOverlayStyle.box:
      return TextStyleTemplateCatalog.banner;
    case TextOverlayStyle.boxDim:
      return const TextStyleTemplate(
        id: 'basic_box_dim',
        label: 'Dim',
        fillArgb: 0xFFFFFFFF,
        fillUseAccent: false,
        lineBackground: TextStyleLineBackground(
          useAccent: true,
          opacity: 0.55,
          padHFactor: 0.28,
          padVFactor: 0.16,
          radiusFactor: 0.2,
        ),
      );
  }
}

/// Whether the A button may restyle [overlay] while its text template stays.
/// Multi-slot compositions keep their own look (the look is their layout).
bool overlayPackAllowsStyleCycle(TextOverlay overlay) {
  final pack = TextTemplatePackService.instance.itemById(overlay.packItemId);
  return pack == null || pack.composition == null;
}

/// Layout that paints [overlay] when its template has several lines, with the
/// title in the user's own color once they picked one.
TextComposition? overlayComposition(TextOverlay overlay) {
  final composition = TextTemplatePackService.instance
      .itemById(overlay.packItemId)
      ?.composition;
  return overlay.colorPicked
      ? composition?.withTitleFill(overlay.color.toARGB32())
      : composition;
}

/// The A-button style that paints [overlay]'s glyphs. Over a text template,
/// plain means the template's own look; the other styles repaint the glyphs
/// while the template keeps its motion and effects.
TextOverlayStyle overlayEffectiveBasicStyle(TextOverlay overlay) {
  if (overlay.templateId != null) return TextOverlayStyle.plain;
  if (overlay.packItemId == null) return overlay.style;
  return overlayPackAllowsStyleCycle(overlay)
      ? overlay.style
      : TextOverlayStyle.plain;
}

TextStyleTemplate resolveOverlayTemplate(TextOverlay overlay) {
  final packStyle = TextTemplatePackService.instance.styleFor(
    overlay.packItemId,
  );
  if (packStyle != null) {
    final style = overlayEffectiveBasicStyle(overlay);
    return style == TextOverlayStyle.plain
        ? packStyle
        : templateForBasicStyle(style);
  }
  return overlay.template ?? templateForBasicStyle(overlay.style);
}

double overlayStrokeWidth(double fontSize) =>
    (fontSize * 0.08).clamp(2.0, 12.0);

/// Padding around the laid-out glyphs for box-style backgrounds.
EdgeInsets overlayTextBackgroundPadding(double fontSize) {
  return EdgeInsets.symmetric(
    horizontal: fontSize * 0.22,
    vertical: fontSize * 0.14,
  );
}

/// YouTube Shorts-style: similar line widths → one block; big gap → per line.
/// Ratio of shortest/longest ink width; at or above this → unified rectangle.
const double kOverlayBlockBackgroundMinWidthRatio = 0.78;

bool overlayLineWidthsPreferBlock(Iterable<double> widths) {
  var minW = double.infinity;
  var maxW = 0.0;
  var count = 0;
  for (final w in widths) {
    if (w <= 0) continue;
    count++;
    if (w < minW) minW = w;
    if (w > maxW) maxW = w;
  }
  if (count <= 1) return true;
  if (maxW <= 0) return true;
  return (minW / maxW) >= kOverlayBlockBackgroundMinWidthRatio;
}

void paintCapsuleBackgroundRect({
  required Canvas canvas,
  required Rect rect,
  required Color background,
  required double fontSize,
  required double radiusFactor,
  required double shadowOpacity,
  required double shadowBlurFactor,
}) {
  final radius = Radius.circular((fontSize * radiusFactor).clamp(4.0, 12.0));
  if (shadowOpacity > 0) {
    canvas.drawRRect(
      RRect.fromRectAndRadius(rect.translate(0, fontSize * 0.04), radius),
      Paint()
        ..color = const Color(0xFF000000).withValues(alpha: shadowOpacity)
        ..maskFilter = MaskFilter.blur(
          BlurStyle.normal,
          (fontSize * shadowBlurFactor).clamp(1.0, 24.0),
        ),
    );
  }
  canvas.drawRRect(
    RRect.fromRectAndRadius(rect, radius),
    Paint()..color = background,
  );
}

/// Capsule / brush strip behind glyphs. Capsule uses Shorts-like adaptive
/// block vs per-line; brush (journal) always stays one strip per line.
void paintOverlayLineBackgrounds({
  required Canvas canvas,
  required TextPainter painter,
  required Offset origin,
  required Color background,
  required double fontSize,
  double padHFactor = 0.22,
  double padVFactor = 0.14,
  double radiusFactor = 0.18,
  TextStyleLineShape shape = TextStyleLineShape.capsule,
  double shadowOpacity = 0,
  double shadowBlurFactor = 0.12,
  TextStyleLineBackground? lineBackground,
  Set<int>? visibleLineIndexes,
}) {
  if (background.a <= 0 && !(lineBackground?.hasUnderlayImage ?? false)) {
    return;
  }

  final padH = fontSize * padHFactor;
  final padV = fontSize * padVFactor;
  final lines = painter.computeLineMetrics();
  final indexes = <int>[];
  for (var i = 0; i < lines.length; i++) {
    if (visibleLineIndexes == null || visibleLineIndexes.contains(i)) {
      indexes.add(i);
    }
  }
  if (indexes.isEmpty) return;

  Rect lineRect(int index) {
    final line = lines[index];
    final ink = overlayLineInkY(
      painter: painter,
      lines: lines,
      lineIndex: index,
    );
    return Rect.fromLTWH(
      origin.dx + line.left - padH,
      origin.dy + ink.top - padV,
      line.width + padH * 2,
      (ink.bottom - ink.top) + padV * 2,
    );
  }

  if (shape == TextStyleLineShape.brush) {
    for (final index in indexes) {
      _paintBrushLineBackground(
        canvas: canvas,
        rect: lineRect(index),
        color: background,
        fontSize: fontSize,
        shadowOpacity: shadowOpacity,
        shadowBlurFactor: shadowBlurFactor,
        lineBackground: lineBackground,
        lineIndex: index,
      );
    }
    return;
  }

  final useBlock = overlayLineWidthsPreferBlock(
    indexes.map((i) => lines[i].width),
  );
  if (useBlock) {
    var union = lineRect(indexes.first);
    for (var i = 1; i < indexes.length; i++) {
      union = union.expandToInclude(lineRect(indexes[i]));
    }
    paintCapsuleBackgroundRect(
      canvas: canvas,
      rect: union,
      background: background,
      fontSize: fontSize,
      radiusFactor: radiusFactor,
      shadowOpacity: shadowOpacity,
      shadowBlurFactor: shadowBlurFactor,
    );
    return;
  }

  for (final index in indexes) {
    paintCapsuleBackgroundRect(
      canvas: canvas,
      rect: lineRect(index),
      background: background,
      fontSize: fontSize,
      radiusFactor: radiusFactor,
      shadowOpacity: shadowOpacity,
      shadowBlurFactor: shadowBlurFactor,
    );
  }
}

/// CapCut journal strip: asset nine-slice when available, else procedural path.
void _paintBrushLineBackground({
  required Canvas canvas,
  required Rect rect,
  required Color color,
  required double fontSize,
  required double shadowOpacity,
  required double shadowBlurFactor,
  TextStyleLineBackground? lineBackground,
  int lineIndex = 0,
}) {
  final key = lineBackground?.underlayKeyForLine(lineIndex);
  if (key != null) {
    // Kick decode; when ready cache notifies listeners → preview repaints.
    unawaited(TextPackImageCache.instance.ensure(key));
    final grainKey = lineBackground?.grainAsset;
    if (grainKey != null && grainKey.isNotEmpty) {
      unawaited(TextPackImageCache.instance.ensure(grainKey));
    }
    final image = TextPackImageCache.instance[key];
    if (image != null) {
      _paintUnderlayStrip(
        canvas: canvas,
        rect: rect,
        image: image,
        fontSize: fontSize,
        shadowOpacity: shadowOpacity,
        shadowBlurFactor: shadowBlurFactor,
        nineSlice: NineSliceInsets.fromJson(
          lineBackground?.nineSlice == null
              ? null
              : Map<String, dynamic>.from(lineBackground!.nineSlice!),
        ),
        grainKey: grainKey,
        opacity: color.a.clamp(0.0, 1.0),
      );
      return;
    }
  }

  final path = _tornPaperPath(rect);
  if (shadowOpacity > 0) {
    final shadowPaint = Paint()
      ..color = const Color(0xFF000000).withValues(alpha: shadowOpacity)
      ..maskFilter = MaskFilter.blur(
        BlurStyle.normal,
        (fontSize * shadowBlurFactor).clamp(2.0, 28.0),
      );
    canvas.save();
    canvas.translate(0, fontSize * 0.045);
    canvas.drawPath(path, shadowPaint);
    canvas.restore();
  }

  // Soft fringe so edges read as brush / torn paper, not hard vectors.
  final fringe = Paint()
    ..color = color.withValues(alpha: (color.a * 0.55).clamp(0.0, 1.0))
    ..maskFilter = MaskFilter.blur(
      BlurStyle.normal,
      (fontSize * 0.08).clamp(1.2, 10.0),
    );
  canvas.drawPath(path, fringe);
  canvas.drawPath(path, Paint()..color = color);
}

void _paintUnderlayStrip({
  required Canvas canvas,
  required Rect rect,
  required ui.Image image,
  required double fontSize,
  required double shadowOpacity,
  required double shadowBlurFactor,
  required NineSliceInsets nineSlice,
  String? grainKey,
  double opacity = 1,
}) {
  if (shadowOpacity > 0) {
    final shadowPaint = Paint()
      ..color = const Color(0xFF000000).withValues(alpha: shadowOpacity * 0.85)
      ..maskFilter = MaskFilter.blur(
        BlurStyle.normal,
        (fontSize * shadowBlurFactor).clamp(2.0, 28.0),
      );
    // Approximate paper silhouette for soft drop (image alpha is expensive).
    canvas.drawRRect(
      RRect.fromRectAndRadius(
        rect.translate(0, fontSize * 0.045).inflate(-fontSize * 0.04),
        Radius.circular(fontSize * 0.12),
      ),
      shadowPaint,
    );
  }
  paintNineSliceImage(
    canvas: canvas,
    image: image,
    dst: rect,
    insets: nineSlice,
    opacity: opacity,
  );
  final grain = grainKey == null ? null : TextPackImageCache.instance[grainKey];
  if (grain != null) {
    final paint = Paint()
      ..isAntiAlias = true
      ..filterQuality = FilterQuality.medium
      ..blendMode = BlendMode.softLight
      ..color = const Color.fromRGBO(255, 255, 255, 0.35);
    // Tile grain lightly over the strip.
    const tile = 96.0;
    for (var x = rect.left; x < rect.right; x += tile) {
      for (var y = rect.top; y < rect.bottom; y += tile) {
        final w = (rect.right - x).clamp(0.0, tile);
        final h = (rect.bottom - y).clamp(0.0, tile);
        if (w <= 0 || h <= 0) continue;
        canvas.drawImageRect(
          grain,
          Rect.fromLTWH(0, 0, w, h),
          Rect.fromLTWH(x, y, w, h),
          paint,
        );
      }
    }
  }
}

/// Deterministic irregular strip path (stable across frames / export).
Path _tornPaperPath(Rect rect) {
  final h = rect.height;
  final w = rect.width;
  final seed = (rect.left * 0.13 + rect.top * 0.07).abs();
  double n(double t, double a, double f, double p) =>
      math.sin((t + seed) * f * math.pi * 2 + p) * a;

  final path = Path();
  final leftInset = h * 0.08;
  final rightInset = h * 0.1;
  final topAmp = h * 0.16;
  final botAmp = h * 0.14;

  // Jagged left cap.
  path.moveTo(rect.left + leftInset, rect.top + h * 0.42);
  path.quadraticBezierTo(
    rect.left - h * 0.04,
    rect.top + h * 0.18 + n(0.1, topAmp * 0.4, 1.7, 0.4),
    rect.left + leftInset * 0.6,
    rect.top + n(0.15, topAmp, 2.1, 0.2),
  );

  // Wavy top edge left → right.
  const steps = 10;
  for (var i = 1; i <= steps; i++) {
    final t = i / steps;
    final x = rect.left + leftInset + (w - leftInset - rightInset) * t;
    final y = rect.top + n(t, topAmp, 2.4, 0.6) + n(t, topAmp * 0.35, 5.1, 1.3);
    path.lineTo(x, y);
  }

  // Jagged right cap.
  path.quadraticBezierTo(
    rect.right + h * 0.05,
    rect.top + h * 0.35 + n(0.9, botAmp * 0.5, 1.9, 2.1),
    rect.right - rightInset * 0.35,
    rect.bottom - h * 0.28 + n(1.0, botAmp * 0.3, 2.2, 0.8),
  );
  path.quadraticBezierTo(
    rect.right + h * 0.02,
    rect.bottom - h * 0.08,
    rect.right - rightInset,
    rect.bottom + n(1.05, botAmp, 2.0, 1.7),
  );

  // Wavy bottom edge right → left.
  for (var i = steps - 1; i >= 0; i--) {
    final t = i / steps;
    final x = rect.left + leftInset + (w - leftInset - rightInset) * t;
    final y =
        rect.bottom + n(t, botAmp, 2.2, 2.4) + n(t, botAmp * 0.4, 4.6, 0.9);
    path.lineTo(x, y);
  }

  path.quadraticBezierTo(
    rect.left - h * 0.03,
    rect.bottom - h * 0.25,
    rect.left + leftInset,
    rect.top + h * 0.42,
  );
  path.close();
  return path;
}

/// Style whose face [OverlayInkMetrics] measures for [fontFamily] (the
/// same face and weight the overlay paints with).
TextStyle overlayInkProbeStyle(String? fontFamily) =>
    _baseTextStyle(fontSize: 100, fontFamily: fontFamily);

TextStyle _baseTextStyle({
  required double fontSize,
  String? fontFamily,
  Color? color,
  Paint? foreground,
  List<Shadow>? shadows,
}) {
  final base = TextStyle(
    fontFamily: overlayFontFamily,
    color: foreground == null ? color : null,
    fontSize: fontSize,
    fontWeight: overlayTextWeight,
    foreground: foreground,
    shadows: shadows,
  );
  final resolved = OverlayFonts.resolve(fontFamily, base);
  // CJK then emoji after the pack face — DM Sans / Latin packs otherwise
  // paint Hangul hints and 🔔 as `?`.
  final fallback = <String>[
    ...?resolved.fontFamilyFallback,
    for (final face in overlayCjkFontFallback)
      if (face != resolved.fontFamily &&
          !(resolved.fontFamilyFallback?.contains(face) ?? false))
        face,
    for (final face in overlayEmojiFontFallback)
      if (face != resolved.fontFamily &&
          !(resolved.fontFamilyFallback?.contains(face) ?? false))
        face,
  ];
  return resolved.copyWith(fontFamilyFallback: fallback);
}

/// Fill layer for overlay text (basic style path / editing field).
TextStyle overlayTextFillStyle({
  required Color color,
  required double fontSize,
  TextOverlayStyle style = TextOverlayStyle.plain,
  String? fontFamily,
  TextStyleTemplate? template,
}) {
  final fill = overlayTextFillColor(style: style, accent: color);
  if (style == TextOverlayStyle.plain) {
    return _baseTextStyle(
      fontSize: fontSize,
      fontFamily: fontFamily,
      color: fill,
      shadows: const [Shadow(blurRadius: 8, color: Color(0x8A000000))],
    );
  }
  return _baseTextStyle(
    fontSize: fontSize,
    fontFamily: fontFamily,
    color: fill,
  );
}

/// Stroke layer for outline mode.
TextStyle overlayTextStrokeStyle({
  required Color color,
  required double fontSize,
  double? width,
  String? fontFamily,
}) {
  return _baseTextStyle(
    fontSize: fontSize,
    fontFamily: fontFamily,
    foreground: Paint()
      ..style = PaintingStyle.stroke
      ..strokeWidth = width ?? overlayStrokeWidth(fontSize)
      ..color = color,
  );
}

/// Convenience alias for the fill layer.
TextStyle overlayTextStyle({
  required Color color,
  required double fontSize,
  TextOverlayStyle style = TextOverlayStyle.plain,
  String? fontFamily,
}) {
  return overlayTextFillStyle(
    color: color,
    fontSize: fontSize,
    style: style,
    fontFamily: fontFamily,
  );
}

TextPainter createOverlayTextPainter({
  required String text,
  required TextStyle style,
  required double maxWidth,
  TextAlign textAlign = TextAlign.center,
}) {
  return TextPainter(
    text: buildOverlayTextSpan(text: text, style: style),
    textAlign: textAlign,
    textDirection: TextDirection.ltr,
    textScaler: TextScaler.noScaling,
    textHeightBehavior: const TextHeightBehavior(
      applyHeightToFirstAscent: false,
      applyHeightToLastDescent: false,
    ),
  )..layout(maxWidth: maxWidth);
}

/// Unconstrained single-line width (explicit `\n` still breaks).
///
/// Preview and export must share this so a long line that overflows the video
/// frame is clipped at the edges — not reflowed into the frame on export.
double overlayNaturalLineWidth({
  required String text,
  required TextStyle style,
  TextAlign textAlign = TextAlign.center,
}) {
  if (text.isEmpty) return 0;
  final painter = createOverlayTextPainter(
    text: text,
    style: style,
    maxWidth: double.infinity,
    textAlign: textAlign,
  );
  final width = painter.width;
  painter.dispose();
  return width;
}

/// Layout width for painting overlay text: never tighter than the natural
/// single-line width, so Hangul / long titles do not stack one glyph per line
/// when the selection chrome is capped at [maxOverlayBoxWidth].
double overlayPaintMaxWidth({
  required String text,
  required TextStyle style,
  required double contentMaxWidth,
  TextAlign textAlign = TextAlign.center,
  double? fallbackFontSize,
}) {
  if (text.isEmpty) {
    final floor = fallbackFontSize ?? style.fontSize ?? 14;
    return math.max(contentMaxWidth, floor);
  }
  final natural = overlayNaturalLineWidth(
    text: text,
    style: style,
    textAlign: textAlign,
  );
  return math.max(contentMaxWidth, natural);
}

/// Upward text nudge so glyphs sit nearer the visual center of a metrics-sized
/// line background. Ascent ≫ descent leaves empty space above letterforms;
/// shifting text up by half that imbalance counters the bottom-heavy look.
///
/// [opticalOffsetFactor]: null = auto from metrics; otherwise × [fontSize]
/// (0 disables).
double overlayOpticalTextNudgeY({
  required List<ui.LineMetrics> lines,
  required double fontSize,
  double? opticalOffsetFactor,
  String? fontFamily,
  String text = '',
}) {
  if (opticalOffsetFactor != null) {
    return (fontSize * opticalOffsetFactor).clamp(0.0, fontSize * 0.2);
  }
  if (lines.isEmpty || fontSize <= 0) return 0;
  // Measured ink: move the letter bodies to the middle of the metrics box
  // the background is drawn on, whatever the face's ascent / descent.
  final ink = OverlayInkMetrics.of(
    overlayInkProbeStyle(fontFamily),
  )?.forText(text);
  if (ink != null) {
    final line = lines.first;
    final shift =
        ((line.ascent - line.descent) - fontSize * (ink.top - ink.bottom)) / 2;
    final cap = fontSize * 0.25;
    return shift.clamp(-cap, cap);
  }
  var maxNudge = 0.0;
  final cap = fontSize * 0.15;
  for (final line in lines) {
    final n = ((line.ascent - line.descent) / 2).clamp(0.0, cap);
    if (n > maxNudge) maxNudge = n;
  }
  return maxNudge;
}

/// Prefer tight glyph ink over font ascent/descent so equal [padV] reads as
/// equal margin above/below the letters (many faces leave empty descent).
({double top, double bottom}) overlayLineInkY({
  required TextPainter painter,
  required List<ui.LineMetrics> lines,
  required int lineIndex,
}) {
  final line = lines[lineIndex];
  final metricsTop = line.baseline - line.ascent;
  final metricsBottom = line.baseline + line.descent;
  final plain = painter.text?.toPlainText() ?? '';
  if (plain.isEmpty) {
    return (top: metricsTop, bottom: metricsBottom);
  }
  final boxes = painter.getBoxesForSelection(
    TextSelection(baseOffset: 0, extentOffset: plain.length),
    boxHeightStyle: ui.BoxHeightStyle.tight,
    boxWidthStyle: ui.BoxWidthStyle.tight,
  );
  double? inkTop;
  double? inkBottom;
  for (final box in boxes) {
    final mid = (box.top + box.bottom) / 2;
    if (_lineIndexForY(lines, mid) != lineIndex) continue;
    inkTop = inkTop == null ? box.top : math.min(inkTop, box.top);
    inkBottom = inkBottom == null
        ? box.bottom
        : math.max(inkBottom, box.bottom);
  }
  if (inkTop == null || inkBottom == null || inkBottom <= inkTop) {
    return (top: metricsTop, bottom: metricsBottom);
  }
  return (top: inkTop, bottom: inkBottom);
}

/// Lays text out exactly the way the preview's centred [Text] does.
TextPainter layoutOverlayText({
  required String text,
  required Color color,
  required double fontSize,
  required double maxWidth,
  TextOverlayStyle style = TextOverlayStyle.plain,
  String? fontFamily,
  TextAlign textAlign = TextAlign.center,
}) {
  return createOverlayTextPainter(
    text: text,
    style: overlayTextFillStyle(
      color: color,
      fontSize: fontSize,
      style: style,
      fontFamily: fontFamily,
    ),
    maxWidth: maxWidth,
    textAlign: textAlign,
  );
}

/// Resolves [overlay] into a frame of [frameWidth] x [frameHeight] pixels.
///
/// Text: box hugs the glyphs (including pack brush / stroke pads).
/// Stickers: use stored [TextOverlay.boxWidth]/[TextOverlay.boxHeight] so
/// selection chrome matches the GIF bounds (not the Giphy title string).
OverlayBox overlayBoxForFrame(
  TextOverlay overlay, {
  required double frameWidth,
}) {
  final scale = frameWidth / kOverlayFrameWidth;
  if (!overlay.isText) {
    return OverlayBox(
      width: overlay.boxWidth * scale,
      height: overlay.boxHeight * scale,
      fontSize: overlay.fontSize * scale,
      offset: overlay.offset,
      rotation: overlay.rotation,
    );
  }
  final fitted = measureFittedOverlayBox(
    text: overlay.text,
    fontSize: overlay.fontSize,
    fontFamily: overlay.fontFamily,
    textAlign: overlay.textAlign,
    template: resolveOverlayTemplate(overlay),
    packItemId: overlay.packItemId,
  );
  return OverlayBox(
    width: fitted.width * scale,
    height: fitted.height * scale,
    fontSize: overlay.fontSize * scale,
    offset: overlay.offset,
    rotation: overlay.rotation,
  );
}

/// Frame width the crawl's perspective is written for, in canvas pixels. It
/// bends by the pixel, so without scaling a large export frame looked much
/// flatter than the preview.
const double _crawlPerspectiveWidth = 360;

/// A tilted line this many times smaller than it is counts as gone: where the
/// horizon lies inside the frame, no line ever reaches the top.
const double _crawlGoneAt = 3;

/// [animation] with the way of a crawl or credits scroll fitted to the text:
/// the first line enters at the frame's bottom as the title starts, the last
/// one leaves at the top as it ends. A fixed way left short texts off screen
/// for half of their time and cut long ones off. Every other animation comes
/// back as it is.
TextEntranceAnimation fitScrollToFrame(
  TextEntranceAnimation animation, {
  required TextOverlay overlay,
  required OverlayBox box,
  required double frameWidth,
  required double frameHeight,
}) {
  if (animation.id != TextEntranceIds.crawl ||
      box.fontSize <= 0 ||
      frameWidth <= 0) {
    return animation;
  }
  final centre = OverlayGeometry.boxCenter(
    previewW: frameWidth,
    previewH: frameHeight,
    box: box,
  );
  // The text moves along its own, maybe rotated, upright: everything below is
  // measured on that line from the box centre.
  final sin = math.sin(box.rotation);
  final cos = math.cos(box.rotation);
  final corners = [
    for (final x in [0.0, frameWidth])
      for (final y in [0.0, frameHeight])
        (y - centre.dy) * cos - (x - centre.dx) * sin,
  ];
  final frameTop = corners.reduce(math.min);
  final frameBottom = corners.reduce(math.max);
  // The box stops growing at [maxOverlayBoxHeight]; a long list does not.
  final painter = createOverlayTextPainter(
    text: overlay.text,
    style: _baseTextStyle(
      fontSize: box.fontSize,
      fontFamily: overlay.fontFamily,
      color: overlay.color,
    ),
    maxWidth: double.infinity,
    textAlign: overlay.textAlign,
  );
  final textTop = -painter.height / 2;
  // Half a letter more, so that the shadow is gone too.
  final half = math.max(box.height, painter.height) / 2 + box.fontSize * 0.5;
  painter.dispose();

  // The tilt turns about the text's top. A long list starts far above the
  // frame, where the turn would blow its lines up: then the frame's top.
  final pivot = math.max(textTop, frameTop);
  final tilt = animation.flutterCrawlTiltRadians;
  final perspective =
      animation.crawlPerspective * _crawlPerspectiveWidth / frameWidth;
  final shrink = -math.sin(tilt) * perspective;
  // Where on the tilted plane a point seen [y] below the pivot lies.
  double onPlane(double y) {
    if (tilt == 0) return y;
    final farthest = shrink > 0
        ? -(_crawlGoneAt - 1) / shrink
        : double.negativeInfinity;
    final depth = math.cos(tilt) + shrink * y;
    return depth <= 0 ? farthest : math.max(farthest, y / depth);
  }

  return animation.copyWith(
    perspective: perspective,
    pivotFactor: (pivot - textTop) / box.fontSize,
    scrollStartFactor:
        (onPlane(frameBottom - pivot) + pivot + half) / box.fontSize,
    scrollEndFactor: (onPlane(frameTop - pivot) + pivot - half) / box.fontSize,
  );
}

/// Horizontal padding around glyphs for line backgrounds / strokes / brush.
double overlayTextPadH({
  required double fontSize,
  TextStyleTemplate? template,
}) {
  final strokePad = overlayStrokeWidth(fontSize) * 0.55;
  final softPad = fontSize * 0.06;
  final lineBg = template?.lineBackground;
  final linePadH = lineBg == null ? 0.0 : fontSize * lineBg.padHFactor;
  final brushBleed = lineBg?.shape == TextStyleLineShape.brush
      ? fontSize * 0.2
      : 0.0;
  return (strokePad + softPad + linePadH + brushBleed).clamp(2.0, 80.0);
}

/// Vertical padding around glyphs for line backgrounds / strokes / brush.
double overlayTextPadV({
  required double fontSize,
  TextStyleTemplate? template,
}) {
  final strokePad = overlayStrokeWidth(fontSize) * 0.55;
  final softPad = fontSize * 0.06;
  final lineBg = template?.lineBackground;
  final linePadV = lineBg == null ? 0.0 : fontSize * lineBg.padVFactor;
  final brushBleed = lineBg?.shape == TextStyleLineShape.brush
      ? fontSize * 0.2
      : 0.0;
  return (strokePad + softPad + linePadV + brushBleed).clamp(2.0, 80.0);
}

/// Frame-pixel size that tightly wraps the laid-out text.
///
/// Empty text uses a short horizontal placeholder so the selection box stays
/// wide enough for the on-canvas hint (not one glyph stacked vertically).
/// Multi-slot packs use [measureTextCompositionSize] so chrome hugs bubbles.
Size measureFittedOverlayBox({
  required String text,
  required double fontSize,
  String? fontFamily,
  TextAlign textAlign = TextAlign.center,
  double maxWidth = maxOverlayBoxWidth,
  TextStyleTemplate? template,
  String? emptyPlaceholder,
  String? packItemId,
}) {
  final trimmed = text.trim();
  final sample = trimmed.isEmpty
      ? (emptyPlaceholder?.trim().isNotEmpty == true
            ? emptyPlaceholder!.trim()
            : kEmptyOverlayLayoutSample)
      : text;

  final pack = TextTemplatePackService.instance.itemById(packItemId);
  final composition = pack?.composition;
  if (composition != null && composition.slots.isNotEmpty) {
    final size = measureTextCompositionSize(
      composition: composition,
      text: sample,
      fontSize: fontSize,
      maxWidth: maxWidth,
      fallbackStyle: template ?? pack!.style,
      fontFamily: fontFamily,
    );
    // Small chrome pad so magenta handles clear bubble edges.
    const chromePad = 8.0;
    return Size(
      (size.width + chromePad * 2).clamp(
        minOverlayBoxWidth,
        maxOverlayBoxWidth,
      ),
      (size.height + chromePad * 2).clamp(
        minOverlayBoxHeight,
        maxOverlayBoxHeight,
      ),
    );
  }

  final padH = overlayTextPadH(fontSize: fontSize, template: template);
  final padV = overlayTextPadV(fontSize: fontSize, template: template);
  final chromeMaxW = maxWidth
      .clamp(minOverlayBoxWidth, maxOverlayBoxWidth)
      .toDouble();

  // Single horizontal line (explicit `\n` still wraps). Chrome width may clamp
  // to [chromeMaxW]; paint uses [overlayPaintMaxWidth] so glyphs that spill
  // past the frame are clipped on export — same as the editor preview.
  final painter = createOverlayTextPainter(
    text: sample,
    style: _baseTextStyle(
      fontSize: fontSize,
      fontFamily: fontFamily,
      color: const Color(0xFFFFFFFF),
    ),
    maxWidth: double.infinity,
    textAlign: textAlign,
  );
  final width = (painter.width + padH * 2).clamp(
    minOverlayBoxWidth,
    chromeMaxW,
  );
  final height = (painter.height + padV * 2).clamp(
    minOverlayBoxHeight,
    maxOverlayBoxHeight,
  );
  painter.dispose();
  return Size(width.toDouble(), height.toDouble());
}

/// Loads every face and weight [overlay] is painted in.
Future<void> ensureOverlayFonts(TextOverlay overlay) {
  final base = overlay.fontFamily ?? OverlayFonts.defaultId;
  final faces = {
    base: {overlayTextWeight},
  };
  final template = resolveOverlayTemplate(overlay);
  for (final slot in overlayComposition(overlay)?.slots ?? const []) {
    faces
        .putIfAbsent(
          textCompSlotFont(slot, overlay.fontFamily, template) ?? base,
          () => {},
        )
        .add(textCompFontWeight(slot.fontWeight));
  }
  return Future.wait([
    for (final MapEntry(key: id, value: weights) in faces.entries)
      OverlayFonts.ensureLoaded(id, weights: weights),
  ]);
}

/// Returns [overlay] with [TextOverlay.boxWidth]/[TextOverlay.boxHeight] fitted
/// to the current text and font size (center / offset unchanged).
TextOverlay fitOverlayBoxToText(
  TextOverlay overlay, {
  String? emptyPlaceholder,
}) {
  if (!overlay.isText) return overlay;
  final size = measureFittedOverlayBox(
    text: overlay.text,
    fontSize: overlay.fontSize,
    fontFamily: overlay.fontFamily,
    textAlign: overlay.textAlign,
    template: resolveOverlayTemplate(overlay),
    emptyPlaceholder: emptyPlaceholder,
    packItemId: overlay.packItemId,
  );
  if ((overlay.boxWidth - size.width).abs() < 0.5 &&
      (overlay.boxHeight - size.height).abs() < 0.5) {
    return overlay;
  }
  return overlay.copyWith(boxWidth: size.width, boxHeight: size.height);
}

/// Where the laid-out text block sits inside the frame, in frame pixels.
Offset overlayTextOrigin({
  required TextPainter painter,
  required OverlayBox box,
  required double frameWidth,
  required double frameHeight,
}) {
  final body = OverlayGeometry.bodyRect(
    previewW: frameWidth,
    previewH: frameHeight,
    box: box,
  );
  return Offset(
    body.left + (body.width - painter.width) / 2,
    body.top + (body.height - painter.height) / 2,
  );
}

void _paintStrokeLayer({
  required Canvas canvas,
  required String text,
  required double fontSize,
  required double maxWidth,
  required Offset origin,
  required Color color,
  required double width,
  String? fontFamily,
  TextAlign textAlign = TextAlign.center,
  double blur = 0,
}) {
  final paint = Paint()
    ..style = PaintingStyle.stroke
    ..strokeWidth = width
    ..color = color
    ..strokeJoin = StrokeJoin.round;
  if (blur > 0) {
    paint.maskFilter = ui.MaskFilter.blur(ui.BlurStyle.normal, blur);
  }

  final painter = createOverlayTextPainter(
    text: text,
    style: _baseTextStyle(
      fontSize: fontSize,
      fontFamily: fontFamily,
      foreground: paint,
    ),
    maxWidth: maxWidth,
    textAlign: textAlign,
  );
  painter.paint(canvas, origin);
  painter.dispose();
}

void _paintFillLayer({
  required Canvas canvas,
  required String text,
  required double fontSize,
  required double maxWidth,
  required Offset origin,
  required Color color,
  String? fontFamily,
  TextAlign textAlign = TextAlign.center,
  List<Shadow>? shadows,
  Shader? fillShader,
}) {
  final Paint? foreground = fillShader == null
      ? null
      : (Paint()
          ..shader = fillShader
          ..style = PaintingStyle.fill);
  final painter = createOverlayTextPainter(
    text: text,
    style: _baseTextStyle(
      fontSize: fontSize,
      fontFamily: fontFamily,
      color: foreground == null ? color : null,
      foreground: foreground,
      shadows: shadows,
    ),
    maxWidth: maxWidth,
    textAlign: textAlign,
  );
  painter.paint(canvas, origin);
  painter.dispose();
}

/// Shared paint path for preview + export Word Art / Shorts styles.
void paintTextStyleTemplate({
  required Canvas canvas,
  required String text,
  required Color accent,
  required double fontSize,
  required double maxWidth,
  required Offset origin,
  required TextStyleTemplate template,
  String? fontFamily,
  TextAlign textAlign = TextAlign.center,
  TextEntranceState? entrance,
}) {
  // Dingbats like ✈ must match the TextPainter (emoji presentation + face).
  text = overlayPromoteEmojiPresentation(text);
  final state = entrance ?? TextEntranceState.fullyVisible;
  if (state.isInvisible) return;

  final crawl = state.hasCrawlTransform;
  final layerXform =
      state.hasLayerTransform ||
      (state.layerScale - 1).abs() > 0.001 ||
      state.glowPulse != 1.0;
  if (crawl || layerXform) {
    canvas.save();
  }
  if (crawl) {
    // Keep perspective on an identity matrix (setEntry after translate skews
    // the vanishing point sideways — crawl looked yawed left). Pivot at the
    // top-center so scroll goes bottom → top into the distance.
    final pivotX = origin.dx + maxWidth / 2;
    final pivotY = origin.dy + state.layerPivotDy;
    canvas.translate(pivotX, pivotY);
    final matrix = Matrix4.identity()
      ..setEntry(3, 2, state.layerPerspective)
      ..rotateX(state.layerTilt);
    canvas.transform(matrix.storage);
    canvas.translate(-pivotX, -pivotY + state.layerScroll);
  }
  if (layerXform && !crawl) {
    final pivotX = origin.dx + maxWidth / 2;
    final pivotY = origin.dy + fontSize * 0.5;
    canvas.translate(pivotX + state.layerDx, pivotY + state.layerDy);
    if (state.layerRotation != 0) canvas.rotate(state.layerRotation);
    canvas.scale(
      state.layerScale * state.layerScaleX,
      state.layerScale * state.layerScaleY,
    );
    canvas.translate(-pivotX, -pivotY);
  }

  void paintStatic({required double opacity, required Offset paintOrigin}) {
    if (opacity <= 0.01) return;
    final fillColor = template
        .resolveFill(accent)
        .withValues(
          alpha: (template.resolveFill(accent).a * opacity).clamp(0.0, 1.0),
        );
    final metricsPainter = createOverlayTextPainter(
      text: text,
      style: _baseTextStyle(
        fontSize: fontSize,
        fontFamily: fontFamily,
        color: fillColor,
      ),
      maxWidth: maxWidth,
      textAlign: textAlign,
    );

    final lineBg = template.lineBackground;
    if (lineBg != null) {
      paintOverlayLineBackgrounds(
        canvas: canvas,
        painter: metricsPainter,
        origin: paintOrigin,
        background: lineBg
            .resolveColor(accent)
            .withValues(
              alpha: (lineBg.resolveColor(accent).a * opacity).clamp(0.0, 1.0),
            ),
        fontSize: fontSize,
        padHFactor: lineBg.padHFactor,
        padVFactor: lineBg.padVFactor,
        radiusFactor: lineBg.radiusFactor,
        shape: lineBg.shape,
        shadowOpacity: lineBg.shadowOpacity * opacity,
        shadowBlurFactor: lineBg.shadowBlurFactor,
        lineBackground: lineBg,
      );
    }

    // Background stays on metrics; glyphs shift up for optical centering.
    final textOrigin = lineBg == null
        ? paintOrigin
        : paintOrigin.translate(
            0,
            -overlayOpticalTextNudgeY(
              lines: metricsPainter.computeLineMetrics(),
              fontSize: fontSize,
              opticalOffsetFactor: lineBg.opticalOffsetFactor,
              fontFamily: fontFamily,
              text: text,
            ),
          );

    final glow = template.glow;
    if (glow != null) {
      final glowColor = glow.resolveColor(accent);
      final pulse = state.glowPulse.clamp(0.15, 1.6);
      _paintStrokeLayer(
        canvas: canvas,
        text: text,
        fontSize: fontSize,
        maxWidth: maxWidth,
        origin: textOrigin,
        color: glowColor.withValues(
          alpha: (glowColor.a * opacity * pulse).clamp(0.0, 1.0),
        ),
        width: (fontSize * glow.widthFactor * pulse).clamp(1.0, 48.0),
        fontFamily: fontFamily,
        textAlign: textAlign,
        blur: (fontSize * glow.blurFactor * pulse).clamp(1.0, 64.0),
      );
    }

    final shadow = template.shadow;
    if (shadow != null) {
      final dx = fontSize * shadow.dxFactor;
      final dy = fontSize * shadow.dyFactor;
      final blur = fontSize * shadow.blurFactor;
      final shadowColor = shadow.resolveColor(accent);
      _paintFillLayer(
        canvas: canvas,
        text: text,
        fontSize: fontSize,
        maxWidth: maxWidth,
        origin: textOrigin + Offset(dx, dy),
        color: shadowColor.withValues(
          alpha: (shadowColor.a * opacity).clamp(0.0, 1.0),
        ),
        fontFamily: fontFamily,
        textAlign: textAlign,
        shadows: blur > 0
            ? [
                Shadow(
                  blurRadius: blur,
                  color: shadowColor.withValues(
                    alpha: (shadowColor.a * opacity).clamp(0.0, 1.0),
                  ),
                ),
              ]
            : null,
      );
    }

    final strokes = [...template.strokes]
      ..sort((a, b) => b.widthFactor.compareTo(a.widthFactor));
    for (final stroke in strokes) {
      final strokeColor = stroke.resolveColor(accent);
      _paintStrokeLayer(
        canvas: canvas,
        text: text,
        fontSize: fontSize,
        maxWidth: maxWidth,
        origin: textOrigin,
        color: strokeColor.withValues(
          alpha: (strokeColor.a * opacity).clamp(0.0, 1.0),
        ),
        width: (fontSize * stroke.widthFactor).clamp(1.0, 40.0),
        fontFamily: fontFamily,
        textAlign: textAlign,
      );
    }

    final isKaraoke = state.animationId == TextEntranceIds.karaoke;
    final karaokeProgress = state.highlightProgress.clamp(0.0, 1.0);
    if (isKaraoke) {
      _paintFillLayer(
        canvas: canvas,
        text: text,
        fontSize: fontSize,
        maxWidth: maxWidth,
        origin: textOrigin,
        color: template
            .unsungFill(accent)
            .withValues(
              alpha: (template.unsungFill(accent).a * opacity).clamp(0.0, 1.0),
            ),
        fontFamily: fontFamily,
        textAlign: textAlign,
      );
      if (karaokeProgress > 0.01) {
        final sung = template.sungFill(accent);
        final highlight = sung.withValues(
          alpha: (sung.a * opacity).clamp(0.0, 1.0),
        );
        canvas.save();
        canvas.clipRect(
          Rect.fromLTWH(
            textOrigin.dx,
            textOrigin.dy - fontSize * 0.25,
            metricsPainter.width * karaokeProgress,
            metricsPainter.height + fontSize * 0.5,
          ),
        );
        _paintFillLayer(
          canvas: canvas,
          text: text,
          fontSize: fontSize,
          maxWidth: maxWidth,
          origin: textOrigin,
          color: highlight,
          fontFamily: fontFamily,
          textAlign: textAlign,
        );
        canvas.restore();
      }
    } else {
      _paintFillLayer(
        canvas: canvas,
        text: text,
        fontSize: fontSize,
        maxWidth: maxWidth,
        origin: textOrigin,
        color: fillColor,
        fontFamily: fontFamily,
        textAlign: textAlign,
        fillShader: () {
          final gradient = template.fillGradient;
          if (gradient == null) return null;
          return gradient.createShader(
            Rect.fromLTWH(
              textOrigin.dx,
              textOrigin.dy,
              metricsPainter.width,
              metricsPainter.height,
            ),
            accent: fillColor,
            defaultAccent: template.defaultAccent,
          );
        }(),
      );
    }

    if (template.mirrorReflection) {
      final mirrorH = math.max(fontSize * 0.35, metricsPainter.height);
      final gap = fontSize * template.mirrorGapFactor;
      final mirrorTop = textOrigin.dy + metricsPainter.height + gap;
      canvas.save();
      // Flipped, the text's bottom edge meets [mirrorTop] and its top hangs
      // below it.
      canvas.translate(0, mirrorTop + mirrorH);
      canvas.scale(1.0, -1.0);
      final mirrorBounds = Rect.fromLTWH(
        textOrigin.dx - fontSize * 0.2,
        0,
        metricsPainter.width + fontSize * 0.4,
        mirrorH,
      );
      canvas.saveLayer(mirrorBounds, Paint());
      _paintFillLayer(
        canvas: canvas,
        text: text,
        fontSize: fontSize,
        maxWidth: maxWidth,
        origin: Offset(textOrigin.dx, 0),
        color: fillColor.withValues(
          alpha: (fillColor.a * opacity).clamp(0.0, 1.0),
        ),
        fontFamily: fontFamily,
        textAlign: textAlign,
      );
      canvas.drawRect(
        mirrorBounds,
        Paint()
          ..blendMode = BlendMode.dstIn
          ..shader = ui.Gradient.linear(
            Offset(mirrorBounds.left, mirrorBounds.top),
            Offset(mirrorBounds.left, mirrorBounds.bottom),
            [const Color(0x00000000), const Color(0x73000000)],
          ),
      );
      canvas.restore();
      canvas.restore();
    }

    metricsPainter.dispose();
  }

  if (!state.perGlyph || state.glyphs.isEmpty) {
    final dy = (layerXform && !crawl) ? 0.0 : state.layerDy;
    final dx = (layerXform && !crawl) ? 0.0 : state.layerDx;
    void paintOnce({required Offset shift, required double op}) {
      if (state.layerBlur > 0.5) {
        canvas.saveLayer(
          Rect.fromLTWH(
            origin.dx - fontSize,
            origin.dy - fontSize,
            maxWidth + fontSize * 2,
            fontSize * 8,
          ),
          Paint()
            ..imageFilter = ui.ImageFilter.blur(
              sigmaX: state.layerBlur,
              sigmaY: state.layerBlur,
            ),
        );
      }
      paintStatic(opacity: op, paintOrigin: origin + Offset(dx, dy) + shift);
      if (state.layerBlur > 0.5) canvas.restore();
    }

    if (state.rgbOffset.abs() > 0.5) {
      final o = state.rgbOffset;
      paintOnce(shift: Offset(-o, 0), op: state.layerOpacity * 0.55);
      paintOnce(shift: Offset(o, 0), op: state.layerOpacity * 0.55);
      paintOnce(shift: Offset.zero, op: state.layerOpacity);
    } else {
      paintOnce(shift: Offset.zero, op: state.layerOpacity);
    }
    if (crawl || layerXform) canvas.restore();
    return;
  }

  // Per-grapheme reveal: layout full string, paint visible chars in place.
  final fillColor = template.resolveFill(accent);
  final metricsPainter = createOverlayTextPainter(
    text: text,
    style: _baseTextStyle(
      fontSize: fontSize,
      fontFamily: fontFamily,
      color: fillColor,
    ),
    maxWidth: maxWidth,
    textAlign: textAlign,
  );

  final graphemes = text.characters.toList(growable: false);
  final lines = metricsPainter.computeLineMetrics();
  // Per line: leftmost / rightmost extent of revealed glyphs (painter space).
  final lineLeft = <int, double>{};
  final lineRight = <int, double>{};

  var utf16 = 0;
  for (var i = 0; i < graphemes.length; i++) {
    final g = graphemes[i];
    final opacity = i < state.glyphs.length ? state.glyphs[i].opacity : 1.0;
    if (opacity > 0.01) {
      final caret = metricsPainter.getOffsetForCaret(
        TextPosition(offset: utf16),
        Rect.zero,
      );
      var lineIdx = _lineIndexForY(lines, caret.dy);
      var left = caret.dx;
      var right = caret.dx + fontSize * 0.55;
      final boxes = metricsPainter.getBoxesForSelection(
        TextSelection(baseOffset: utf16, extentOffset: utf16 + g.length),
      );
      if (boxes.isNotEmpty) {
        left = boxes.map((b) => b.left).reduce(math.min);
        right = boxes.map((b) => b.right).reduce(math.max);
        final midY = (boxes.first.top + boxes.first.bottom) / 2;
        lineIdx = _lineIndexForY(lines, midY);
      }
      lineLeft[lineIdx] = math.min(lineLeft[lineIdx] ?? left, left);
      lineRight[lineIdx] = math.max(lineRight[lineIdx] ?? right, right);
    }
    utf16 += g.length;
  }

  final lineBg = template.lineBackground;
  if (lineBg != null && lineRight.isNotEmpty) {
    _paintGrowingLineBackgrounds(
      canvas: canvas,
      painter: metricsPainter,
      lines: lines,
      origin: origin,
      lineLeft: lineLeft,
      lineRight: lineRight,
      background: lineBg.resolveColor(accent),
      fontSize: fontSize,
      padHFactor: lineBg.padHFactor,
      padVFactor: lineBg.padVFactor,
      radiusFactor: lineBg.radiusFactor,
      shape: lineBg.shape,
      shadowOpacity: lineBg.shadowOpacity,
      shadowBlurFactor: lineBg.shadowBlurFactor,
      lineBackground: lineBg,
    );
  }

  final glyphNudgeY = lineBg == null
      ? 0.0
      : overlayOpticalTextNudgeY(
          lines: lines,
          fontSize: fontSize,
          opticalOffsetFactor: lineBg.opticalOffsetFactor,
          fontFamily: fontFamily,
          text: text,
        );

  final blurred = state.layerBlur > 0.5;
  if (blurred) {
    canvas.saveLayer(
      null,
      Paint()
        ..imageFilter = ui.ImageFilter.blur(
          sigmaX: state.layerBlur,
          sigmaY: state.layerBlur,
        ),
    );
  }

  // Layer by layer over the whole text: glyph by glyph, the glow and outline
  // of each letter covered the one before it.
  for (final layer in _GlyphLayer.of(template)) {
    utf16 = 0;
    for (var i = 0; i < graphemes.length; i++) {
      final g = graphemes[i];
      final glyph = i < state.glyphs.length
          ? state.glyphs[i]
          : const TextEntranceGlyph(opacity: 1);
      final nextUtf = utf16 + g.length;
      if (glyph.isVisible && g.trim().isNotEmpty) {
        final caret = metricsPainter.getOffsetForCaret(
          TextPosition(offset: utf16),
          Rect.zero,
        );
        var charOrigin =
            origin + caret + Offset(glyph.dx, glyph.dy - glyphNudgeY);
        // Text FX: pivot at the glyph centre and push bursts outward.
        var pivotX = charOrigin.dx;
        if (state.glyphPivotCenter || glyph.radial != 0) {
          final boxes = metricsPainter.getBoxesForSelection(
            TextSelection(baseOffset: utf16, extentOffset: nextUtf),
          );
          final glyphW = boxes.isEmpty
              ? fontSize * 0.55
              : boxes.map((b) => b.right).reduce(math.max) -
                    boxes.map((b) => b.left).reduce(math.min);
          if (glyph.radial != 0) {
            final cx = caret.dx + glyphW / 2 - metricsPainter.width / 2;
            final cy = caret.dy + fontSize * 0.5 - metricsPainter.height / 2;
            final len = math.sqrt(cx * cx + cy * cy);
            final dir = len < 0.5
                ? const Offset(0, -1)
                : Offset(cx / len, cy / len);
            charOrigin += dir * glyph.radial;
          }
          if (state.glyphPivotCenter) pivotX = charOrigin.dx + glyphW / 2;
        }
        final sx = glyph.scale * glyph.scaleX;
        final sy = glyph.scale * glyph.scaleY;
        final needsGlyphXform =
            (sx - 1).abs() > 0.01 ||
            (sy - 1).abs() > 0.01 ||
            glyph.rotation.abs() > 0.01;
        if (needsGlyphXform) {
          canvas.save();
          canvas.translate(pivotX, charOrigin.dy + fontSize * 0.5);
          canvas.rotate(glyph.rotation);
          canvas.scale(sx, sy);
          canvas.translate(-pivotX, -(charOrigin.dy + fontSize * 0.5));
        }
        _paintStyledGrapheme(
          canvas: canvas,
          layer: layer,
          grapheme: g,
          accent: accent,
          fontSize: fontSize,
          origin: charOrigin,
          template: template,
          fontFamily: fontFamily,
          opacity: glyph.opacity,
          // The gradient spans the whole text and travels with the glyph.
          textRect:
              (charOrigin - caret) &
              Size(metricsPainter.width, metricsPainter.height),
        );
        if (needsGlyphXform) canvas.restore();
      }
      utf16 = nextUtf;
    }
  }

  if (blurred) canvas.restore();

  if (state.cursorVisible) {
    // Caret after the last visible glyph.
    var caretUtf = 0;
    var lastVisibleUtf = 0;
    for (var i = 0; i < graphemes.length; i++) {
      final op = i < state.glyphs.length ? state.glyphs[i].opacity : 1.0;
      caretUtf += graphemes[i].length;
      if (op > 0.01) lastVisibleUtf = caretUtf;
    }
    final caret = metricsPainter.getOffsetForCaret(
      TextPosition(offset: lastVisibleUtf),
      Rect.zero,
    );
    final cx = origin.dx + caret.dx;
    final cy = origin.dy + caret.dy - glyphNudgeY;
    canvas.drawRect(
      Rect.fromLTWH(cx, cy, math.max(2.0, fontSize * 0.06), fontSize * 0.9),
      Paint()..color = fillColor,
    );
  }

  metricsPainter.dispose();
  if (crawl || layerXform) canvas.restore();
}

int _lineIndexForY(List<ui.LineMetrics> lines, double y) {
  for (var i = 0; i < lines.length; i++) {
    final line = lines[i];
    final top = line.baseline - line.ascent;
    final bottom = line.baseline + line.descent;
    if (y >= top && y <= bottom) return i;
  }
  if (lines.isEmpty) return 0;
  // Nearest line by baseline.
  var best = 0;
  var bestDist = double.infinity;
  for (var i = 0; i < lines.length; i++) {
    final d = (y - lines[i].baseline).abs();
    if (d < bestDist) {
      bestDist = d;
      best = i;
    }
  }
  return best;
}

/// Brush/capsule strips that grow with revealed glyph extents (typewriter).
void _paintGrowingLineBackgrounds({
  required Canvas canvas,
  required TextPainter painter,
  required List<ui.LineMetrics> lines,
  required Offset origin,
  required Map<int, double> lineLeft,
  required Map<int, double> lineRight,
  required Color background,
  required double fontSize,
  required double padHFactor,
  required double padVFactor,
  required double radiusFactor,
  required TextStyleLineShape shape,
  required double shadowOpacity,
  required double shadowBlurFactor,
  TextStyleLineBackground? lineBackground,
}) {
  if (background.a <= 0) return;
  final padH = fontSize * padHFactor;
  final padV = fontSize * padVFactor;

  final active =
      lineRight.keys.where((i) => i >= 0 && i < lines.length).toList()..sort();
  if (active.isEmpty) return;

  // Finished (full-line) widths decide block vs strips — same as settled paint.
  final preferBlock =
      shape != TextStyleLineShape.brush &&
      overlayLineWidthsPreferBlock(active.map((i) => lines[i].width));

  if (preferBlock) {
    var left = double.infinity;
    var right = -double.infinity;
    var top = double.infinity;
    var bottom = -double.infinity;
    for (final i in active) {
      final line = lines[i];
      final l = lineLeft[i] ?? line.left;
      final r = lineRight[i]!;
      final ink = overlayLineInkY(painter: painter, lines: lines, lineIndex: i);
      left = math.min(left, l);
      right = math.max(right, r);
      top = math.min(top, ink.top);
      bottom = math.max(bottom, ink.bottom);
    }
    final width = (right - left).clamp(fontSize * 0.2, double.infinity);
    paintCapsuleBackgroundRect(
      canvas: canvas,
      rect: Rect.fromLTWH(
        origin.dx + left - padH,
        origin.dy + top - padV,
        width + padH * 2,
        (bottom - top) + padV * 2,
      ),
      background: background,
      fontSize: fontSize,
      radiusFactor: radiusFactor,
      shadowOpacity: shadowOpacity,
      shadowBlurFactor: shadowBlurFactor,
    );
    return;
  }

  for (final i in active) {
    final line = lines[i];
    final left = lineLeft[i] ?? line.left;
    final right = lineRight[i]!;
    final width = (right - left).clamp(fontSize * 0.2, double.infinity);
    final ink = overlayLineInkY(painter: painter, lines: lines, lineIndex: i);
    final top = origin.dy + ink.top - padV;
    final height = (ink.bottom - ink.top) + padV * 2;
    final rect = Rect.fromLTWH(
      origin.dx + left - padH,
      top,
      width + padH * 2,
      height,
    );
    if (shape == TextStyleLineShape.brush) {
      // Torn paper is one fixed piece: lay it out for the whole line (same
      // rect as the finished look) and reveal it up to the typed glyphs.
      // Regrowing the rect re-spread the torn edge, so the paper stretched.
      final fullRect = Rect.fromLTWH(
        origin.dx + line.left - padH,
        top,
        line.width + padH * 2,
        height,
      );
      final revealRight = origin.dx + right + padH;
      final clipped = revealRight < fullRect.right - 0.5;
      if (clipped) {
        canvas.save();
        canvas.clipPath(
          _tornRevealClip(
            fullRect: fullRect,
            revealRight: revealRight,
            fontSize: fontSize,
          ),
        );
      }
      _paintBrushLineBackground(
        canvas: canvas,
        rect: fullRect,
        color: background,
        fontSize: fontSize,
        shadowOpacity: shadowOpacity,
        shadowBlurFactor: shadowBlurFactor,
        lineBackground: lineBackground,
        lineIndex: i,
      );
      if (clipped) canvas.restore();
    } else {
      paintCapsuleBackgroundRect(
        canvas: canvas,
        rect: rect,
        background: background,
        fontSize: fontSize,
        radiusFactor: radiusFactor,
        shadowOpacity: shadowOpacity,
        shadowBlurFactor: shadowBlurFactor,
      );
    }
  }
}

/// Everything left of [revealRight], with a small torn (zig-zag) cut so the
/// growing end of the paper reads as ripped, not sliced. The teeth depend only
/// on y, so they stay put while the cut moves right.
Path _tornRevealClip({
  required Rect fullRect,
  required double revealRight,
  required double fontSize,
}) {
  final margin = fontSize * 2;
  final top = fullRect.top - margin;
  final bottom = fullRect.bottom + margin;
  final amp = fullRect.height * 0.07;
  const teeth = 7;
  final path = Path()
    ..moveTo(fullRect.left - margin, top)
    ..lineTo(revealRight, top)
    ..lineTo(revealRight, fullRect.top);
  for (var i = 1; i <= teeth; i++) {
    final y = fullRect.top + fullRect.height * i / teeth;
    final x = revealRight + (i.isOdd ? amp : -amp * 0.6);
    path.lineTo(x, y);
  }
  path
    ..lineTo(revealRight, bottom)
    ..lineTo(fullRect.left - margin, bottom)
    ..close();
  return path;
}

/// Back to front parts of a letter's look.
enum _GlyphLayer {
  glow,
  shadow,
  strokes,
  fill;

  static List<_GlyphLayer> of(TextStyleTemplate template) => [
    if (template.glow != null) glow,
    if (template.shadow != null) shadow,
    if (template.strokes.isNotEmpty) strokes,
    fill,
  ];
}

void _paintStyledGrapheme({
  required Canvas canvas,
  required _GlyphLayer layer,
  required String grapheme,
  required Color accent,
  required double fontSize,
  required Offset origin,
  required TextStyleTemplate template,
  String? fontFamily,
  required double opacity,
  required Rect textRect,
}) {
  final fill = template
      .resolveFill(accent)
      .withValues(
        alpha: (template.resolveFill(accent).a * opacity).clamp(0.0, 1.0),
      );

  final glow = template.glow;
  if (layer == _GlyphLayer.glow && glow != null) {
    final glowColor = glow.resolveColor(accent);
    _paintStrokeLayer(
      canvas: canvas,
      text: grapheme,
      fontSize: fontSize,
      maxWidth: fontSize * 4,
      origin: origin,
      color: glowColor.withValues(
        alpha: (glowColor.a * opacity).clamp(0.0, 1.0),
      ),
      width: (fontSize * glow.widthFactor).clamp(1.0, 40.0),
      fontFamily: fontFamily,
      textAlign: TextAlign.left,
      blur: (fontSize * glow.blurFactor).clamp(1.0, 48.0),
    );
  }

  final shadow = template.shadow;
  if (layer == _GlyphLayer.shadow && shadow != null) {
    final shadowColor = shadow.resolveColor(accent);
    final color = shadowColor.withValues(
      alpha: (shadowColor.a * opacity).clamp(0.0, 1.0),
    );
    final blur = (fontSize * shadow.blurFactor).clamp(0.0, 48.0);
    _paintFillLayer(
      canvas: canvas,
      text: grapheme,
      fontSize: fontSize,
      maxWidth: fontSize * 4,
      origin:
          origin +
          Offset(fontSize * shadow.dxFactor, fontSize * shadow.dyFactor),
      color: color,
      fontFamily: fontFamily,
      textAlign: TextAlign.left,
      shadows: blur > 0 ? [Shadow(blurRadius: blur, color: color)] : null,
    );
  }

  final strokes = layer == _GlyphLayer.strokes
      ? ([...template.strokes]
          ..sort((a, b) => b.widthFactor.compareTo(a.widthFactor)))
      : const <TextStyleStroke>[];
  for (final stroke in strokes) {
    final strokeColor = stroke.resolveColor(accent);
    _paintStrokeLayer(
      canvas: canvas,
      text: grapheme,
      fontSize: fontSize,
      maxWidth: fontSize * 4,
      origin: origin,
      color: strokeColor.withValues(
        alpha: (strokeColor.a * opacity).clamp(0.0, 1.0),
      ),
      width: (fontSize * stroke.widthFactor).clamp(1.0, 40.0),
      fontFamily: fontFamily,
      textAlign: TextAlign.left,
    );
  }

  if (layer != _GlyphLayer.fill) return;
  _paintFillLayer(
    canvas: canvas,
    text: grapheme,
    fontSize: fontSize,
    maxWidth: fontSize * 4,
    origin: origin,
    color: fill,
    fontFamily: fontFamily,
    textAlign: TextAlign.left,
    fillShader: template.fillGradient?.createShader(
      textRect,
      accent: fill,
      defaultAccent: template.defaultAccent,
    ),
  );
}

/// Text of one FX frame: the whole text, or the one line on screen big in the
/// middle of [block].
void _paintFxText({
  required TextFxFrame fx,
  required Rect block,
  required Canvas canvas,
  required String text,
  required Color accent,
  required double fontSize,
  required double maxWidth,
  required Offset origin,
  required TextStyleTemplate template,
  required String? fontFamily,
  required TextAlign textAlign,
}) {
  final line = fx.line;
  if (line == null) {
    paintTextStyleTemplate(
      canvas: canvas,
      text: text,
      accent: accent,
      fontSize: fontSize,
      maxWidth: maxWidth,
      origin: origin,
      template: template,
      fontFamily: fontFamily,
      textAlign: textAlign,
      entrance: fx.entrance,
    );
    return;
  }
  final painter = createOverlayTextPainter(
    text: line.text,
    style: _baseTextStyle(fontSize: fontSize, fontFamily: fontFamily),
    maxWidth: double.infinity,
  );
  final width = math.max(1.0, painter.width);
  final height = math.max(1.0, painter.height);
  painter.dispose();
  // Bigger than in the block, but no taller than the block and, for a long
  // line, not much wider than it already is there.
  final fit = [
    line.size,
    math.max(1.0, block.height / height),
    math.max(1.0, math.max(block.width, block.height * 1.2) / width),
  ].reduce(math.min);
  final color = line.color;
  canvas.save();
  canvas.translate(block.center.dx + line.dx, block.center.dy + line.dy);
  canvas.rotate(line.rotation);
  canvas.scale(fit * line.scaleX, fit * line.scaleY);
  paintTextStyleTemplate(
    canvas: canvas,
    text: line.text,
    accent: color == null ? accent : Color(color),
    fontSize: fontSize,
    maxWidth: width + 1,
    origin: Offset(-(width + 1) / 2, -height / 2),
    template: template,
    fontFamily: fontFamily,
    entrance: fx.entrance,
  );
  canvas.restore();
}

/// Paints the style background and text the same way in preview and export.
void paintOverlayTextLayer({
  required Canvas canvas,
  required TextOverlay overlay,
  required OverlayBox box,
  required double frameWidth,
  required double frameHeight,
  TextEntranceState? entrance,
  TextFxFrame? fx,
}) {
  final template = resolveOverlayTemplate(overlay);
  final fillColor = template.resolveFill(overlay.color);
  final metricsStyle = _baseTextStyle(
    fontSize: box.fontSize,
    fontFamily: overlay.fontFamily,
    color: fillColor,
  );
  final padH = overlayTextPadH(fontSize: box.fontSize, template: template);
  final contentMaxWidth = (box.width - padH * 2).clamp(1.0, box.width);
  // Match preview [layoutMaxWidth]: never reflow a long single line into the
  // frame. Overflow past the video edges is clipped by the export canvas.
  final paintMaxWidth = overlayPaintMaxWidth(
    text: overlay.text,
    style: metricsStyle,
    contentMaxWidth: contentMaxWidth,
    textAlign: overlay.textAlign,
    fallbackFontSize: box.fontSize,
  );
  final metricsPainter = createOverlayTextPainter(
    text: overlay.text,
    style: metricsStyle,
    maxWidth: paintMaxWidth,
    textAlign: overlay.textAlign,
  );
  final origin = overlayTextOrigin(
    painter: metricsPainter,
    box: box,
    frameWidth: frameWidth,
    frameHeight: frameHeight,
  );
  final blockSize = Size(metricsPainter.width, metricsPainter.height);
  final fxBlock = fx == null || !fx.hasExtras
      ? null
      : TextFxBlock(
          rect: origin & blockSize,
          fontSize: box.fontSize,
          accent: overlay.color,
          glyphCentersOf: () {
            final painter = createOverlayTextPainter(
              text: overlay.text,
              style: metricsStyle,
              maxWidth: paintMaxWidth,
              textAlign: overlay.textAlign,
            );
            final centers = textFxGlyphCenters(
              painter: painter,
              text: overlay.text,
              origin: origin,
            );
            painter.dispose();
            return centers;
          },
        );
  metricsPainter.dispose();
  if (fx != null) {
    if (fxBlock != null) paintTextFxBack(canvas, fx, fxBlock);
    _paintFxText(
      fx: fx,
      block: origin & blockSize,
      canvas: canvas,
      text: overlay.text,
      accent: overlay.color,
      fontSize: box.fontSize,
      maxWidth: paintMaxWidth,
      origin: origin,
      template: template,
      fontFamily: overlay.fontFamily,
      textAlign: overlay.textAlign,
    );
    if (fxBlock != null) paintTextFxFront(canvas, fx, fxBlock);
    return;
  }

  final anim = resolveOverlayAnimation(overlay);
  final TextEntranceState resolvedEntrance;
  if (entrance != null) {
    resolvedEntrance = entrance;
  } else if (anim.isNone) {
    resolvedEntrance = TextEntranceState.fullyVisible;
  } else {
    // Export static path without an explicit progress → fully revealed.
    resolvedEntrance = evaluateTextEntrance(
      animationId: anim.id,
      animation: anim,
      text: overlay.text,
      progress: 1,
      fontSize: box.fontSize,
    );
  }

  final composition = overlayComposition(overlay);
  if (composition != null && composition.slots.isNotEmpty) {
    // Its slots have their own sizes, spacing and boxes, so the plain text's
    // width and height say nothing about where it sits.
    final maxWidth =
        maxOverlayBoxWidth * math.max(1.0, frameWidth / kOverlayFrameWidth);
    final size = measureTextCompositionSize(
      composition: composition,
      text: overlay.text,
      fontSize: box.fontSize,
      maxWidth: maxWidth,
      fallbackStyle: template,
      fontFamily: overlay.fontFamily,
    );
    final body = OverlayGeometry.bodyRect(
      previewW: frameWidth,
      previewH: frameHeight,
      box: box,
    );
    paintTextComposition(
      canvas: canvas,
      composition: composition,
      text: overlay.text,
      accent: overlay.color,
      fontSize: box.fontSize,
      maxWidth: maxWidth,
      origin: body.center - Offset(size.width / 2, size.height / 2),
      fallbackStyle: template,
      fontFamily: overlay.fontFamily,
      entrance: resolvedEntrance,
    );
    return;
  }

  paintTextStyleTemplate(
    canvas: canvas,
    text: overlay.text,
    accent: overlay.color,
    fontSize: box.fontSize,
    maxWidth: paintMaxWidth,
    origin: origin,
    template: template,
    fontFamily: overlay.fontFamily,
    textAlign: overlay.textAlign,
    entrance: resolvedEntrance,
  );
}

/// Preview widget that paints overlay text the same way as export.
class OverlayTextDisplay extends StatelessWidget {
  const OverlayTextDisplay({
    super.key,
    required this.text,
    required this.color,
    required this.fontSize,
    required this.maxWidth,
    required this.template,
    this.fontFamily,
    this.textAlign = TextAlign.center,
    this.hintColor,
    this.entrance,
    this.composition,
    this.fx,
  });

  final String text;
  final Color color;
  final double fontSize;
  final double maxWidth;
  final TextStyleTemplate template;
  final String? fontFamily;
  final TextAlign textAlign;
  final Color? hintColor;
  final TextEntranceState? entrance;
  final TextComposition? composition;

  /// Text FX frame; wins over [entrance] and paints particles / pictures
  /// around the text (outside the widget's own size).
  final TextFxFrame? fx;

  @override
  Widget build(BuildContext context) {
    final fill = hintColor ?? template.resolveFill(color);
    final hasComp = composition != null && composition!.slots.isNotEmpty;
    // Tight size must match paint — a crude slot-factor estimate was shorter
    // / used full maxWidth, so OverflowBox centering left empty chrome gaps.
    final Size size;
    final double paintMaxWidth;
    if (hasComp) {
      final measured = measureTextCompositionSize(
        composition: composition!,
        text: text.isEmpty ? ' ' : text,
        fontSize: fontSize,
        maxWidth: maxWidth,
        fallbackStyle: template,
        fontFamily: fontFamily,
      );
      // Keep settled layout size fixed (dashboard parity). Staged slotDy is a
      // paint-only offset — expanding height by rise made earlier lines drop
      // as the last bubble eased into place.
      size = measured;
      // Lay out bubbles against their own width so start-align packs don't
      // leave a hollow strip on the right inside a wider constraint.
      paintMaxWidth = measured.width.clamp(1.0, maxWidth);
    } else {
      final style = _baseTextStyle(
        fontSize: fontSize,
        fontFamily: fontFamily,
        color: fill,
      );
      // Prefer natural single-line width when [maxWidth] is a capped chrome
      // budget — same rule as export [paintOverlayTextLayer].
      final resolvedMax = overlayPaintMaxWidth(
        text: text,
        style: style,
        contentMaxWidth: maxWidth,
        textAlign: textAlign,
        fallbackFontSize: fontSize,
      );
      final probe = createOverlayTextPainter(
        text: text,
        style: style,
        maxWidth: resolvedMax,
        textAlign: textAlign,
      );
      size = Size(probe.width, probe.height);
      paintMaxWidth = resolvedMax;
      probe.dispose();
    }

    return CustomPaint(
      size: size,
      painter: _OverlayTextDisplayPainter(
        text: text,
        color: color,
        fontSize: fontSize,
        maxWidth: paintMaxWidth,
        template: template,
        fontFamily: fontFamily,
        textAlign: textAlign,
        hintColor: hintColor,
        entrance: entrance,
        composition: composition,
        fx: fx,
      ),
    );
  }
}

class _OverlayTextDisplayPainter extends CustomPainter {
  _OverlayTextDisplayPainter({
    required this.text,
    required this.color,
    required this.fontSize,
    required this.maxWidth,
    required this.template,
    this.fontFamily,
    this.textAlign = TextAlign.center,
    this.hintColor,
    this.entrance,
    this.composition,
    this.fx,
  }) : super(
         repaint: Listenable.merge([
           TextPackImageCache.instance,
           OverlayInkMetrics.revision,
         ]),
       );

  final String text;
  final Color color;
  final double fontSize;
  final double maxWidth;
  final TextStyleTemplate template;
  final String? fontFamily;
  final TextAlign textAlign;
  final Color? hintColor;
  final TextEntranceState? entrance;
  final TextComposition? composition;
  final TextFxFrame? fx;

  @override
  void paint(Canvas canvas, Size size) {
    if (hintColor != null) {
      _paintFillLayer(
        canvas: canvas,
        text: text,
        fontSize: fontSize,
        maxWidth: maxWidth,
        origin: Offset.zero,
        color: hintColor!,
        fontFamily: fontFamily,
        textAlign: textAlign,
      );
      return;
    }

    if (composition != null && composition!.slots.isNotEmpty) {
      paintTextComposition(
        canvas: canvas,
        composition: composition!,
        text: text,
        accent: color,
        fontSize: fontSize,
        maxWidth: maxWidth,
        origin: Offset.zero,
        fallbackStyle: template,
        fontFamily: fontFamily,
        entrance: entrance,
      );
      return;
    }

    final fxFrame = fx;
    final fxBlock = fxFrame == null || !fxFrame.hasExtras
        ? null
        : TextFxBlock(
            rect: Offset.zero & size,
            fontSize: fontSize,
            accent: color,
            glyphCentersOf: () {
              final painter = createOverlayTextPainter(
                text: text,
                style: _baseTextStyle(
                  fontSize: fontSize,
                  fontFamily: fontFamily,
                  color: color,
                ),
                maxWidth: maxWidth,
                textAlign: textAlign,
              );
              final centers = textFxGlyphCenters(
                painter: painter,
                text: text,
                origin: Offset.zero,
              );
              painter.dispose();
              return centers;
            },
          );
    if (fxFrame != null && fxBlock != null) {
      paintTextFxBack(canvas, fxFrame, fxBlock);
    }
    if (fxFrame != null) {
      _paintFxText(
        fx: fxFrame,
        block: Offset.zero & size,
        canvas: canvas,
        text: text,
        accent: color,
        fontSize: fontSize,
        maxWidth: maxWidth,
        origin: Offset.zero,
        template: template,
        fontFamily: fontFamily,
        textAlign: textAlign,
      );
    } else {
      paintTextStyleTemplate(
        canvas: canvas,
        text: text,
        accent: color,
        fontSize: fontSize,
        maxWidth: maxWidth,
        origin: Offset.zero,
        template: template,
        fontFamily: fontFamily,
        textAlign: textAlign,
        entrance: entrance,
      );
    }
    if (fxFrame != null && fxBlock != null) {
      paintTextFxFront(canvas, fxFrame, fxBlock);
    }
  }

  @override
  bool shouldRepaint(covariant _OverlayTextDisplayPainter oldDelegate) {
    final a = oldDelegate.entrance;
    final b = entrance;
    return oldDelegate.text != text ||
        oldDelegate.color != color ||
        oldDelegate.fontSize != fontSize ||
        oldDelegate.maxWidth != maxWidth ||
        oldDelegate.template.id != template.id ||
        oldDelegate.fontFamily != fontFamily ||
        oldDelegate.textAlign != textAlign ||
        oldDelegate.hintColor != hintColor ||
        oldDelegate.composition != composition ||
        a?.progress != b?.progress ||
        a?.animationId != b?.animationId ||
        a?.layerOpacity != b?.layerOpacity ||
        a?.layerDy != b?.layerDy ||
        a?.layerDx != b?.layerDx ||
        a?.layerScale != b?.layerScale ||
        a?.layerBlur != b?.layerBlur ||
        a?.layerScroll != b?.layerScroll ||
        a?.layerPivotDy != b?.layerPivotDy ||
        a?.layerTilt != b?.layerTilt ||
        a?.layerPerspective != b?.layerPerspective ||
        a?.rgbOffset != b?.rgbOffset ||
        a?.glowPulse != b?.glowPulse ||
        a?.cursorVisible != b?.cursorVisible ||
        a?.perGlyph != b?.perGlyph ||
        a?.layerRotation != b?.layerRotation ||
        a?.layerScaleX != b?.layerScaleX ||
        a?.layerScaleY != b?.layerScaleY ||
        !identical(oldDelegate.fx, fx) ||
        !_listEquals(a?.slotOpacity, b?.slotOpacity) ||
        !_listEquals(a?.slotDy, b?.slotDy) ||
        !_glyphsEqual(a?.glyphs, b?.glyphs);
  }
}

bool _listEquals(List<double>? a, List<double>? b) {
  if (identical(a, b)) return true;
  if (a == null || b == null || a.length != b.length) return false;
  for (var i = 0; i < a.length; i++) {
    if (a[i] != b[i]) return false;
  }
  return true;
}

bool _glyphsEqual(List<TextEntranceGlyph>? a, List<TextEntranceGlyph>? b) {
  if (identical(a, b)) return true;
  if (a == null || b == null || a.length != b.length) return false;
  for (var i = 0; i < a.length; i++) {
    final x = a[i];
    final y = b[i];
    if (x.opacity != y.opacity ||
        x.dx != y.dx ||
        x.dy != y.dy ||
        x.scale != y.scale ||
        x.rotation != y.rotation ||
        x.scaleX != y.scaleX ||
        x.scaleY != y.scaleY ||
        x.radial != y.radial) {
      return false;
    }
  }
  return true;
}

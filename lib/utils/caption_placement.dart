import 'package:aveditor/models/text_overlay.dart';
import 'package:aveditor/models/text_template_pack.dart';
import 'package:aveditor/widgets/overlay_text_layout.dart';
import 'package:flutter/material.dart';

/// Where the bottom of a caption sits until the user moves it: ~8% above the
/// frame's bottom (offsets run from -1 to 1).
const _defaultBottom = 0.84;

/// Caption saying [text] in [pack]'s look (basic white without one), at the
/// default place. [frameHeight] is in overlay units. Load its font first
/// ([TextOverlay.fontFamily]), or Hangul measures too narrow.
TextOverlay captionSample({
  required String text,
  required TextTemplatePackItem? pack,
  required double frameHeight,
}) {
  Color? packColor;
  if (pack != null && !pack.style.fillUseAccent) {
    final style = pack.style;
    final gradient = style.fillGradient?.colorArgb ?? const [];
    if (style.fillArgb != null) {
      packColor = Color(style.fillArgb!);
    } else if (gradient.isNotEmpty) {
      packColor = Color(gradient[gradient.length ~/ 2]);
    }
  }
  final fitted = fitOverlayBoxToText(
    TextOverlay(
      text: text,
      start: Duration.zero,
      end: const Duration(seconds: 6),
      fontSize: 64,
      packItemId: pack?.id,
      fontFamily: pack?.style.preferredFontId,
      color: packColor ?? Colors.white,
    ),
  );
  final dy = _defaultBottom - fitted.boxHeight / frameHeight;
  return fitted.copyWith(offset: Offset(0, dy.clamp(0.0, 0.9)));
}

/// A caption saying [text] with [sample]'s look, size, tilt and place.
///
/// Captions differ in length, so the box grows away from the nearer edge: in
/// the lower half its bottom stays where the sample's is, in the upper half
/// its top. It also stays inside the frame on every side the sample does.
TextOverlay captionLike(
  TextOverlay sample, {
  required String text,
  required Duration start,
  required Duration end,
  required double frameHeight,
}) {
  final caption = fitOverlayBoxToText(
    TextOverlay(
      text: text,
      start: start,
      end: end,
      fontSize: sample.fontSize,
      alignment: sample.alignment,
      offset: sample.offset,
      rotation: sample.rotation,
    ).withLookOf(sample),
  );
  if (sample.rotation != 0) return caption;

  // Half sizes, in offset units.
  final halfW = caption.boxWidth / kOverlayFrameWidth;
  final halfH = caption.boxHeight / frameHeight;
  final sampleHalfW = sample.boxWidth / kOverlayFrameWidth;
  final sampleHalfH = sample.boxHeight / frameHeight;
  final at = sample.offset;
  final dy = at.dy + (sampleHalfH - halfH) * at.dy.sign;
  return caption.copyWith(
    offset: Offset(
      _keepInside(at.dx, halfW, at.dx, sampleHalfW),
      _keepInside(dy, halfH, at.dy, sampleHalfH),
    ),
  );
}

double _keepInside(
  double center,
  double half,
  double sampleCenter,
  double sampleHalf,
) {
  if (half >= 1) return sampleCenter.abs() + sampleHalf <= 1 ? 0 : center;
  var out = center;
  if (sampleCenter + sampleHalf <= 1 && out + half > 1) out = 1 - half;
  if (sampleCenter - sampleHalf >= -1 && out - half < -1) out = half - 1;
  return out;
}

import 'package:aveditor/models/text_overlay.dart';
import 'package:aveditor/models/text_template_pack.dart';
import 'package:aveditor/widgets/overlay_text_layout.dart';
import 'package:flutter/material.dart';

/// Where the bottom of a caption sits until the user moves it: ~8% above the
/// frame's bottom (offsets run from -1 to 1).
const captionBottom = 0.84;

/// Widest a caption gets: leaves a margin on both sides of the frame.
const _widest = kOverlayFrameWidth * 0.88;

/// Caption saying [text] in [pack]'s look (basic white without one), at the
/// default place. [frameHeight] is in overlay units. Load its font first
/// ([TextOverlay.fontFamily]), or Hangul measures too narrow.
TextOverlay captionSample({
  required String text,
  required TextTemplatePackItem? pack,
  required double frameHeight,
}) {
  final fitted = fitOverlayBoxToText(
    TextOverlay(
      text: text,
      start: Duration.zero,
      end: const Duration(seconds: 6),
      fontSize: 64,
      packItemId: pack?.id,
      fontFamily: pack?.style.preferredFontId,
      color: pack?.style.defaultAccent ?? Colors.white,
    ),
  );
  final dy = captionBottom - fitted.boxHeight / frameHeight;
  return fitted.copyWith(offset: Offset(0, dy.clamp(0.0, 0.9)));
}

/// [caption] with its box around the text, at most [_widest] wide: on two
/// lines if one is too long, and smaller only if that is not enough. Load its
/// font first, or Hangul measures too narrow.
TextOverlay fitCaptionToFrame(TextOverlay caption) {
  var fitted = fitOverlayBoxToText(caption);
  if (fitted.boxWidth <= _widest) return fitted;
  if (_canBreak(caption)) {
    fitted = fitOverlayBoxToText(
      fitted.copyWith(text: breakInMiddle(caption.text)),
    );
  }
  // More than once: boxes far too wide are measured shorter than they are.
  for (var i = 0; i < 5 && fitted.boxWidth > _widest; i++) {
    fitted = fitOverlayBoxToText(
      fitted.copyWith(fontSize: fitted.fontSize * _widest / fitted.boxWidth),
    );
  }
  return fitted;
}

/// Not when it has lines already, nor in a template that puts each line in a
/// place of its own (title and subtitle, chat bubbles).
bool _canBreak(TextOverlay caption) {
  if (caption.text.contains('\n')) return false;
  final composition = overlayComposition(caption);
  return composition == null ||
      (composition.slots.length < 2 && !composition.repeatSlots);
}

/// [text] on two lines, broken at the space nearest its middle; without one
/// (ja / zh) in the middle.
String breakInMiddle(String text) {
  final letters = text.characters.toList();
  final middle = letters.length ~/ 2;
  int? best;
  for (var i = 1; i < letters.length - 1; i++) {
    if (letters[i] != ' ') continue;
    if (best == null || (i - middle).abs() < (best - middle).abs()) best = i;
  }
  final first = letters.take(best ?? middle).join();
  final second = letters.skip(best == null ? middle : best + 1).join();
  return '$first\n$second';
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
  final caption = fitCaptionToFrame(
    TextOverlay(
      text: text,
      start: start,
      end: end,
      fontSize: sample.fontSize,
      alignment: sample.alignment,
      offset: sample.offset,
      rotation: sample.rotation,
      madeByAi: true,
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

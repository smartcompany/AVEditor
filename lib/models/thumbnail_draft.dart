import 'dart:typed_data';

import 'package:aveditor/models/text_overlay.dart';
import 'package:aveditor/models/text_overlay_style.dart';
import 'package:flutter/painting.dart';

/// Height of one big line of text, as part of half the frame (the unit of
/// [TextOverlay.offset]). Text is sized by the frame's width, so a line takes
/// more of a low frame.
double _lineGap(double aspect) => 0.16 * aspect * 16 / 9 * _textScale(aspect);

double _textScale(double aspect) => aspect > 1 ? 1 / aspect : 1;

/// Where the picture sits on the thumbnail; the rest is black.
enum ThumbnailLayout {
  /// Covers everything.
  fill,

  /// The whole picture, nothing cut off.
  whole,

  /// Below a black band for a title, with a thin border.
  titleBand;

  BoxFit get fit => this == whole ? BoxFit.contain : BoxFit.cover;

  Rect pictureRect(Size frame) {
    if (this != titleBand) return Offset.zero & frame;
    final border = frame.shortestSide * 0.025;
    // Room for two lines above; Shorts also have their own title below.
    return Rect.fromLTRB(
      border,
      frame.height * 1.16 * _lineGap(frame.aspectRatio),
      frame.width - border,
      frame.width < frame.height ? frame.height * 0.925 : frame.height - border,
    );
  }
}

/// Ready-made texts, each with its own look and place, so several of them make
/// a thumbnail without moving anything first.
enum ThumbnailTextKind {
  title(
    color: Color(0xFFFFFFFF),
    style: TextOverlayStyle.plain,
    font: 'blackHanSans',
    size: 150,
    line: 0,
  ),
  accent(
    color: Color(0xFFFFEB3B),
    style: TextOverlayStyle.plain,
    font: 'blackHanSans',
    size: 150,
    line: 1,
  ),

  /// White with a black outline, low on the picture.
  caption(
    color: Color(0xFF000000),
    style: TextOverlayStyle.outline,
    font: 'doHyeon',
    size: 96,
    top: 0.5,
  ),
  box(
    color: Color(0xFFFF4D4D),
    style: TextOverlayStyle.box,
    font: 'doHyeon',
    size: 88,
    top: 0.2,
  );

  const ThumbnailTextKind({
    required this.color,
    required this.style,
    required this.font,
    required this.size,
    this.line,
    this.top,
  });

  final Color color;
  final TextOverlayStyle style;
  final String font;
  final double size;

  /// Which line from the top, or a height from -1 (top) to 1 (bottom).
  final int? line;
  final double? top;

  /// A new text of this kind, at the first free line from its usual place.
  TextOverlay create(List<TextOverlay> others, {required double aspect}) {
    final gap = _lineGap(aspect);
    bool taken(double y) =>
        others.any((o) => (o.offset.dy - y).abs() < gap * 0.7);
    final wanted = top ?? -1 + gap * (0.75 + line!);
    final lines = [
      for (var y = wanted; y <= 0.9; y += gap) y,
      for (var y = wanted - gap; y >= -0.9; y -= gap) y,
    ];
    return TextOverlay(
      text: '',
      start: Duration.zero,
      end: const Duration(days: 1),
      color: color,
      colorPicked: true,
      style: style,
      fontFamily: font,
      // Sizes count from the frame's width.
      fontSize: size * _textScale(aspect),
      offset: Offset(0, lines.firstWhere((y) => !taken(y), orElse: () => 0)),
    );
  }
}

/// What the thumbnail editor was left with, to go on from there.
class ThumbnailDraft {
  const ThumbnailDraft({
    required this.scrub,
    required this.photo,
    required this.usePhoto,
    required this.layout,
    required this.filterIndex,
    required this.overlays,
  });

  /// Moment of the video, 0–1.
  final double scrub;

  /// The user's own picture, kept while a video frame is used.
  final Uint8List? photo;
  final bool usePhoto;
  final ThumbnailLayout layout;
  final int filterIndex;
  final List<TextOverlay> overlays;
}

class ThumbnailResult {
  const ThumbnailResult({required this.path, required this.draft});

  final String path;
  final ThumbnailDraft draft;
}

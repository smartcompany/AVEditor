import 'package:aveditor/models/clip_segment.dart';
import 'package:aveditor/models/text_entrance_animation.dart';
import 'package:aveditor/models/text_overlay.dart';
import 'package:aveditor/models/text_template_pack.dart';
import 'package:aveditor/services/auto_cut/ai_cut_service.dart';
import 'package:aveditor/utils/caption_placement.dart';
import 'package:aveditor/utils/timeline_math.dart';
import 'package:flutter/painting.dart';

/// Long enough to read a title, short enough not to be in the way.
const _titleTime = Duration(milliseconds: 2800);
const _titleSize = 118.0;
const _lineSize = 72.0;

/// Below the clock and the buttons other apps draw over a video.
const _top = -0.72;

/// The title and the short lines of [plan] over its cut, [segments]: one per
/// shot, then those that only fill it up and get no line. [titlePack] is the title's look, null = plain. [frameHeight] is in
/// overlay units. Load the fonts first, or Hangul measures too narrow.
List<TextOverlay> aiCutTexts(
  AiCutPlan plan,
  List<ClipSegment> segments, {
  required TextTemplatePackItem? titlePack,
  required double frameHeight,
}) {
  final total = segments.fold(Duration.zero, (sum, s) => sum + s.duration);
  final texts = <TextOverlay>[];
  var free = Duration.zero;
  if (plan.title case final title?) {
    free = total < _titleTime ? total : _titleTime;
    texts.add(
      _place(
        _look(
          captionSample(text: title, pack: titlePack, frameHeight: frameHeight),
          fontId: plan.fontId,
          size: _titleSize,
        ).copyWith(end: free, animationId: TextEntranceIds.fade),
        plan.titleAt,
        frameHeight,
      ),
    );
  }
  var at = Duration.zero;
  for (final (i, segment) in segments.take(plan.shots.length).indexed) {
    final start = at < free ? free : at;
    at += segment.duration;
    final shot = plan.shots[i];
    final text = shot.text;
    if (text == null || at - start < minOverlayDuration) continue;
    final line = _look(
      captionSample(text: text, pack: null, frameHeight: frameHeight),
      fontId: plan.fontId,
      size: _lineSize,
    );
    texts.add(
      _place(line.copyWith(start: start, end: at), shot.textAt, frameHeight),
    );
  }
  return texts;
}

/// [text] in this font, inside the frame.
TextOverlay _look(
  TextOverlay text, {
  required String? fontId,
  required double size,
}) => fitCaptionToFrame(text.copyWith(fontFamily: fontId, fontSize: size));

/// [text] moved to [place].
TextOverlay _place(TextOverlay text, AiTextPlace place, double frameHeight) {
  // Half its height, in offset units.
  final half = text.boxHeight / frameHeight;
  return switch (place) {
    AiTextPlace.top => text.copyWith(offset: Offset(0, _top + half)),
    AiTextPlace.center => text.copyWith(offset: Offset.zero),
    AiTextPlace.bottom => text.copyWith(
      offset: Offset(0, captionBottom - half),
    ),
  };
}

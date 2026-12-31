import 'dart:ui';

import 'package:aveditor/models/text_entrance_animation.dart';
import 'package:aveditor/models/text_overlay.dart';
import 'package:aveditor/models/text_template_pack.dart';
import 'package:aveditor/services/all_in_one/all_in_one_plan.dart'
    show SoundWordLook;
import 'package:aveditor/services/auto_cut/ai_cut_service.dart'
    show AiTextPlace;
import 'package:aveditor/utils/caption_placement.dart';
import 'package:aveditor/utils/caption_range.dart';

/// A title that is gone after a few seconds may be big; one that stays leaves
/// the picture its room.
const _titleSize = 118.0;
const _stayingTitleSize = 84.0;
const _titleTime = Duration(seconds: 5);

const _captionSize = 64.0;
const _closingSize = 76.0;
const _soundWordSize = 84.0;
const _soundWordTime = Duration(milliseconds: 1500);

/// Below the clock and the buttons other apps draw over a video.
const _top = -0.72;

/// Between the title and captions under it.
const _titleGap = 0.03;

/// Sound words stand beside the middle, a little askew.
const _soundWordX = 0.45;
const _soundWordY = -0.3;
const _soundWordTilt = 0.12;

/// The texts of one all-in-one video, all in one font but for sound words with
/// a look of their own. Load it and those of
/// the packs first, or Hangul measures too narrow. [frameHeight] is in overlay
/// units.
class AllInOneTexts {
  const AllInOneTexts({
    required this.fontId,
    required this.frameHeight,
    required this.total,
  });

  final String? fontId;
  final double frameHeight;

  /// Length of the video, without its closing.
  final Duration total;

  /// At the top, all the time or only at the start.
  TextOverlay title(
    String text, {
    required TextTemplatePackItem? pack,
    required bool stays,
  }) {
    final title = _sized(
      text,
      pack,
      stays ? _stayingTitleSize : _titleSize,
      font: fontId,
    );
    return title.copyWith(
      offset: Offset(0, _top + _half(title)),
      start: Duration.zero,
      end: stays || total < _titleTime ? total : _titleTime,
      animationId: TextEntranceIds.fade,
    );
  }

  /// [lines] at [place]; under [title] when that is at the top too.
  List<TextOverlay> captions(
    Iterable<(String, CaptionRange)> lines, {
    required AiTextPlace place,
    required TextOverlay? title,
  }) => [
    for (final (text, range) in lines)
      () {
        final caption = _sized(text, null, _captionSize, font: fontId);
        final under = title != null && range.start < title.end;
        final dy = switch (place) {
          AiTextPlace.top =>
            (under ? title.offset.dy + _half(title) + _titleGap : _top) +
                _half(caption),
          AiTextPlace.center => 0.0,
          AiTextPlace.bottom => captionBottom - _half(caption),
        };
        return caption.copyWith(
          offset: Offset(0, dy),
          start: range.start,
          end: range.end,
        );
      }(),
  ];

  /// In the middle of the background it stands on.
  TextOverlay closing(String text, CaptionRange range, {Color? color}) =>
      _sized(text, null, _closingSize, font: fontId).copyWith(
        color: color,
        colorPicked: color == null ? null : true,
        offset: Offset.zero,
        start: range.start,
        end: range.end,
        animationId: TextEntranceIds.fade,
      );

  TextOverlay soundWord(
    String text, {
    required Duration at,
    required bool onLeft,
    required TextTemplatePackItem? pack,
    SoundWordLook? look,
  }) {
    final word = _sized(
      text,
      pack,
      _soundWordSize * (look?.size ?? 1),
      font: look == null ? fontId : look.fontId,
    );
    final side = onLeft ? -1 : 1;
    // Its edge stays inside the frame.
    final room = 0.95 - word.boxWidth / kOverlayFrameWidth;
    final x = room < _soundWordX ? (room < 0 ? 0.0 : room) : _soundWordX;
    final end = at + _soundWordTime;
    return word.copyWith(
      offset: Offset(x * side, look?.y ?? _soundWordY),
      rotation: (look?.tilt ?? _soundWordTilt) * side,
      start: at,
      end: end < total ? end : total,
      animationId: look?.animationId ?? TextEntranceIds.pop,
      animationDurationMs: look?.animation.inMilliseconds,
    );
  }

  TextOverlay _sized(
    String text,
    TextTemplatePackItem? pack,
    double size, {
    required String? font,
  }) {
    final sample = captionSample(
      text: text,
      pack: pack,
      frameHeight: frameHeight,
    );
    return fitCaptionToFrame(sample.copyWith(fontFamily: font, fontSize: size));
  }

  /// Half its height, in offset units.
  double _half(TextOverlay text) => text.boxHeight / frameHeight;
}

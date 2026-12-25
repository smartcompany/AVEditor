import 'package:aveditor/models/text_entrance_animation.dart';
import 'package:aveditor/models/text_overlay.dart';
import 'package:aveditor/utils/text_fx_eval.dart';

/// How long the finished look stays on after the motion.
const _hold = Duration(milliseconds: 700);

/// One frame at 30 fps: a text is no longer drawn at its own end time.
const _frame = Duration(milliseconds: 34);

/// Where the template preview of [overlay] stops, or null when its look does
/// not move.
///
/// The text is still on screen there, unless the template's own outro takes
/// it away: that one plays to the end and leaves the frame empty.
Duration? textPreviewStop(TextOverlay overlay) {
  final span = overlay.end - overlay.start;
  if (span <= Duration.zero) return null;
  final lastFrame = overlay.start + (span > _frame ? span - _frame : span ~/ 2);

  final fx = resolveOverlayFx(overlay);
  if (fx != null) {
    // Text FX: intro, rest and outro — the whole title.
    final timing = TextFxTiming.of(
      fx,
      span.inMilliseconds,
      text: overlay.text,
    );
    return timing.outroMs > 0 ? overlay.end : lastFrame;
  }

  final animation = resolveOverlayAnimation(overlay);
  if (animation.isNone) return null;
  final motion = resolvedEntranceDuration(
    overlay: overlay,
    animation: animation,
  );
  // Hold the finished look a moment; never run past the text itself.
  final held = overlay.start + motion + _hold;
  return held < lastFrame ? held : lastFrame;
}

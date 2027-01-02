import 'dart:math' as math;

import 'package:aveditor/models/text_fx.dart';
import 'package:aveditor/models/text_overlay.dart';
import 'package:aveditor/services/text_template_pack_service.dart';
import 'package:flutter/foundation.dart';

/// Built-in entrance / continuous motion ids the client knows how to paint/export.
abstract final class TextEntranceIds {
  static const typewriter = 'typewriter';
  static const fade = 'fade';
  static const slideUp = 'slide_up';
  static const crawl = 'crawl';
  static const pop = 'pop';
  static const kinetic = 'kinetic';
  static const focus = 'focus';
  static const staged = 'staged';
  static const impact = 'impact';
  static const glitch = 'glitch';
  static const neon = 'neon';
  static const wave = 'wave';
  static const blurSlide = 'blur_slide';
  static const dissolve = 'dissolve';
  static const marquee = 'marquee';
  static const karaoke = 'karaoke';

  static const all = [
    typewriter,
    fade,
    slideUp,
    crawl,
    pop,
    kinetic,
    focus,
    staged,
    impact,
    glitch,
    neon,
    wave,
    blurSlide,
    dissolve,
    marquee,
    karaoke,
  ];

  static bool isKnown(String? id) =>
      id != null && id.isNotEmpty && all.contains(id);

  /// Runs for the whole overlay duration instead of a short entrance hold.
  static bool isContinuous(String? id) =>
      id == crawl || id == marquee || id == wave;
}

/// Pack / overlay entrance descriptor (server-driven).
@immutable
class TextEntranceAnimation {
  const TextEntranceAnimation({
    required this.id,
    this.durationMs = defaultDurationMs,
    this.staggerOverlap = defaultStaggerOverlap,
    this.staggerBy = defaultStaggerBy,
    this.tiltDeg = defaultTiltDeg,
    this.perspective = defaultPerspective,
    this.scrollStartFactor = defaultScrollStartFactor,
    this.scrollEndFactor = defaultScrollEndFactor,
    this.bounce = defaultBounce,
    this.shake = defaultShake,
    this.scaleFrom = defaultScaleFrom,
    this.blurFrom = defaultBlurFrom,
    this.cursor = false,
    this.cursorBlinkHz = defaultCursorBlinkHz,
    this.kineticAmp = defaultKineticAmp,
    this.kineticRotDeg = defaultKineticRotDeg,
    this.slotStagger = defaultSlotStagger,
    this.slotWindow = defaultSlotWindow,
    this.riseFactor = defaultRiseFactor,
    this.glitchAmp = defaultGlitchAmp,
    this.neonFlicker = defaultNeonFlicker,
    this.punch = defaultPunch,
    this.pivotFactor = 0,
  });

  static const defaultDurationMs = 800;
  static const maxContinuousMs = 30000;
  static const defaultStaggerOverlap = 0.55;
  static const defaultStaggerBy = 'auto';
  static const defaultTiltDeg = 54.0;
  static const defaultPerspective = 0.0012;
  static const defaultScrollStartFactor = 14.0;
  static const defaultScrollEndFactor = -32.0;
  static const defaultBounce = 0.18;
  static const defaultShake = 0.0;
  static const defaultScaleFrom = 0.25;
  static const defaultBlurFrom = 0.35;
  static const defaultCursorBlinkHz = 2.0;
  static const defaultKineticAmp = 0.55;
  static const defaultKineticRotDeg = 12.0;
  static const defaultSlotStagger = 0.22;
  /// Staged: each slot's local entrance length as a fraction of 0…1 progress.
  static const defaultSlotWindow = 0.32;
  /// Staged: how far each slot rises (× fontSize), ease-out into place.
  static const defaultRiseFactor = 0.4;
  static const defaultGlitchAmp = 0.08;
  static const defaultNeonFlicker = 0.35;
  static const defaultPunch = 0.12;

  final String id;
  final int durationMs;
  final double staggerOverlap;
  final String staggerBy;
  final double tiltDeg;
  final double perspective;
  final double scrollStartFactor;
  final double scrollEndFactor;

  /// Pop / impact overshoot past 1.0 before settling.
  final double bounce;

  /// Shake amplitude as × fontSize during punch window.
  final double shake;

  /// Starting scale for pop / focus (0…1).
  final double scaleFrom;

  /// Starting blur as × fontSize for focus.
  final double blurFrom;

  /// Typewriter blinking caret after the last visible glyph.
  final bool cursor;
  final double cursorBlinkHz;

  /// Kinetic per-glyph scale excursion and rotation degrees.
  final double kineticAmp;
  final double kineticRotDeg;

  /// Staged: fraction of timeline each slot waits before the next (0…0.8).
  final double slotStagger;

  /// Staged: local progress window per slot (0.15…0.6).
  final double slotWindow;

  /// Staged: rise distance as × fontSize (ease-out cubic into place).
  final double riseFactor;

  /// Glitch RGB / jitter amplitude as × fontSize.
  final double glitchAmp;

  /// Neon flicker strength during entrance (0…1).
  final double neonFlicker;

  /// Impact punch scale peak above 1.0.
  final double punch;

  /// Crawl: how far below the text's top (× fontSize) the tilt turns. Worked
  /// out for the frame at hand, never stored.
  final double pivotFactor;

  double get typewriterStaggerOverlap => staggerOverlap.clamp(0.0, 0.95);

  bool typewriterStaggerByLine(String text) {
    switch (staggerBy) {
      case 'line':
        return true;
      case 'glyph':
        return false;
      default:
        return text.contains('\n');
    }
  }

  Duration get duration => Duration(
        milliseconds: durationMs.clamp(
          100,
          TextEntranceIds.isContinuous(id) ? maxContinuousMs : 10000,
        ),
      );

  bool get isNone => id.isEmpty || !TextEntranceIds.isKnown(id);

  bool get isContinuous => TextEntranceIds.isContinuous(id);

  double get flutterCrawlTiltRadians {
    final deg = tiltDeg.abs() < 0.01 ? 0.0 : tiltDeg.clamp(-80.0, 80.0);
    return -deg * math.pi / 180.0;
  }

  /// The low end leaves room for 4K frames, where a pixel bends less.
  double get crawlPerspective => perspective.clamp(0.00002, 0.005);

  Map<String, dynamic> toJson() {
    final out = <String, dynamic>{
      'id': id,
      'durationMs': durationMs,
    };
    switch (id) {
      case TextEntranceIds.typewriter:
        out['staggerOverlap'] = staggerOverlap;
        out['staggerBy'] = staggerBy;
        if (cursor) {
          out['cursor'] = true;
          out['cursorBlinkHz'] = cursorBlinkHz;
        }
      case TextEntranceIds.crawl:
        out['tiltDeg'] = tiltDeg;
        out['perspective'] = perspective;
        out['scrollStartFactor'] = scrollStartFactor;
        out['scrollEndFactor'] = scrollEndFactor;
      case TextEntranceIds.pop:
        out['bounce'] = bounce;
        out['shake'] = shake;
        out['scaleFrom'] = scaleFrom;
      case TextEntranceIds.kinetic:
        out['staggerOverlap'] = staggerOverlap;
        out['kineticAmp'] = kineticAmp;
        out['kineticRotDeg'] = kineticRotDeg;
      case TextEntranceIds.focus:
        out['scaleFrom'] = scaleFrom;
        out['blurFrom'] = blurFrom;
      case TextEntranceIds.staged:
        out['slotStagger'] = slotStagger;
        out['slotWindow'] = slotWindow;
        out['riseFactor'] = riseFactor;
      case TextEntranceIds.impact:
        out['punch'] = punch;
        out['shake'] = shake;
        out['bounce'] = bounce;
      case TextEntranceIds.glitch:
        out['glitchAmp'] = glitchAmp;
      case TextEntranceIds.neon:
        out['neonFlicker'] = neonFlicker;
      case TextEntranceIds.wave:
        out['kineticAmp'] = kineticAmp;
        out['staggerOverlap'] = staggerOverlap;
      case TextEntranceIds.blurSlide:
        out['blurFrom'] = blurFrom;
        out['scrollStartFactor'] = scrollStartFactor;
      case TextEntranceIds.dissolve:
        out['staggerOverlap'] = staggerOverlap;
        out['kineticAmp'] = kineticAmp;
      case TextEntranceIds.marquee:
        out['scrollStartFactor'] = scrollStartFactor;
        out['scrollEndFactor'] = scrollEndFactor;
      case TextEntranceIds.karaoke:
        out['staggerOverlap'] = staggerOverlap;
    }
    return out;
  }

  factory TextEntranceAnimation.fromJson(Map<String, dynamic>? json) {
    if (json == null) {
      return const TextEntranceAnimation(id: '');
    }
    return TextEntranceAnimation(
      id: json['id'] as String? ?? '',
      durationMs: (json['durationMs'] as num?)?.toInt() ?? defaultDurationMs,
      staggerOverlap: (json['staggerOverlap'] as num?)?.toDouble() ??
          defaultStaggerOverlap,
      staggerBy: json['staggerBy'] as String? ?? defaultStaggerBy,
      tiltDeg: (json['tiltDeg'] as num?)?.toDouble() ?? defaultTiltDeg,
      perspective:
          (json['perspective'] as num?)?.toDouble() ?? defaultPerspective,
      scrollStartFactor: (json['scrollStartFactor'] as num?)?.toDouble() ??
          defaultScrollStartFactor,
      scrollEndFactor: (json['scrollEndFactor'] as num?)?.toDouble() ??
          defaultScrollEndFactor,
      bounce: (json['bounce'] as num?)?.toDouble() ?? defaultBounce,
      shake: (json['shake'] as num?)?.toDouble() ?? defaultShake,
      scaleFrom: (json['scaleFrom'] as num?)?.toDouble() ?? defaultScaleFrom,
      blurFrom: (json['blurFrom'] as num?)?.toDouble() ?? defaultBlurFrom,
      cursor: json['cursor'] as bool? ?? false,
      cursorBlinkHz:
          (json['cursorBlinkHz'] as num?)?.toDouble() ?? defaultCursorBlinkHz,
      kineticAmp:
          (json['kineticAmp'] as num?)?.toDouble() ?? defaultKineticAmp,
      kineticRotDeg:
          (json['kineticRotDeg'] as num?)?.toDouble() ?? defaultKineticRotDeg,
      slotStagger:
          (json['slotStagger'] as num?)?.toDouble() ?? defaultSlotStagger,
      slotWindow:
          (json['slotWindow'] as num?)?.toDouble() ?? defaultSlotWindow,
      riseFactor:
          (json['riseFactor'] as num?)?.toDouble() ?? defaultRiseFactor,
      glitchAmp: (json['glitchAmp'] as num?)?.toDouble() ?? defaultGlitchAmp,
      neonFlicker:
          (json['neonFlicker'] as num?)?.toDouble() ?? defaultNeonFlicker,
      punch: (json['punch'] as num?)?.toDouble() ?? defaultPunch,
    );
  }

  TextEntranceAnimation copyWith({
    String? id,
    int? durationMs,
    double? staggerOverlap,
    String? staggerBy,
    double? tiltDeg,
    double? perspective,
    double? scrollStartFactor,
    double? scrollEndFactor,
    double? bounce,
    double? shake,
    double? scaleFrom,
    double? blurFrom,
    bool? cursor,
    double? cursorBlinkHz,
    double? kineticAmp,
    double? kineticRotDeg,
    double? slotStagger,
    double? slotWindow,
    double? riseFactor,
    double? glitchAmp,
    double? neonFlicker,
    double? punch,
    double? pivotFactor,
  }) {
    return TextEntranceAnimation(
      id: id ?? this.id,
      durationMs: durationMs ?? this.durationMs,
      staggerOverlap: staggerOverlap ?? this.staggerOverlap,
      staggerBy: staggerBy ?? this.staggerBy,
      tiltDeg: tiltDeg ?? this.tiltDeg,
      perspective: perspective ?? this.perspective,
      scrollStartFactor: scrollStartFactor ?? this.scrollStartFactor,
      scrollEndFactor: scrollEndFactor ?? this.scrollEndFactor,
      bounce: bounce ?? this.bounce,
      shake: shake ?? this.shake,
      scaleFrom: scaleFrom ?? this.scaleFrom,
      blurFrom: blurFrom ?? this.blurFrom,
      cursor: cursor ?? this.cursor,
      cursorBlinkHz: cursorBlinkHz ?? this.cursorBlinkHz,
      kineticAmp: kineticAmp ?? this.kineticAmp,
      kineticRotDeg: kineticRotDeg ?? this.kineticRotDeg,
      slotStagger: slotStagger ?? this.slotStagger,
      slotWindow: slotWindow ?? this.slotWindow,
      riseFactor: riseFactor ?? this.riseFactor,
      glitchAmp: glitchAmp ?? this.glitchAmp,
      neonFlicker: neonFlicker ?? this.neonFlicker,
      punch: punch ?? this.punch,
      pivotFactor: pivotFactor ?? this.pivotFactor,
    );
  }

  static const none = TextEntranceAnimation(id: '');
}

/// The pack's text FX for [overlay], or null when the pack has none or the
/// user picked another animation (including none) for this title.
TextFx? resolveOverlayFx(TextOverlay overlay) {
  if (!overlay.isText || overlay.animationId != null) return null;
  return TextTemplatePackService.instance.itemById(overlay.packItemId)?.fx;
}

/// Resolves overlay override → pack default → none.
TextEntranceAnimation resolveOverlayAnimation(TextOverlay overlay) {
  final overrideId = overlay.animationId;
  if (overrideId != null) {
    if (overrideId.isEmpty) return TextEntranceAnimation.none;
    final pack = TextTemplatePackService.instance.itemById(overlay.packItemId);
    final packAnim = pack?.animation;
    // Keep pack geometry/params when only id/duration are overridden.
    if (packAnim != null &&
        !packAnim.isNone &&
        packAnim.id == overrideId) {
      return packAnim.copyWith(
        durationMs: overlay.animationDurationMs ?? packAnim.durationMs,
      );
    }
    return TextEntranceAnimation(
      id: overrideId,
      durationMs:
          overlay.animationDurationMs ?? TextEntranceAnimation.defaultDurationMs,
    );
  }

  final pack = TextTemplatePackService.instance.itemById(overlay.packItemId);
  final packAnim = pack?.animation;
  if (packAnim != null && !packAnim.isNone) {
    return packAnim.copyWith(
      durationMs: overlay.animationDurationMs ?? packAnim.durationMs,
    );
  }

  return TextEntranceAnimation.none;
}

Duration resolvedEntranceDuration({
  required TextOverlay overlay,
  required TextEntranceAnimation animation,
}) {
  if (animation.isNone) return Duration.zero;
  if (animation.isContinuous) {
    final span = overlay.end - overlay.start;
    if (span > Duration.zero) {
      return Duration(
        milliseconds: span.inMilliseconds.clamp(
          100,
          TextEntranceAnimation.maxContinuousMs,
        ),
      );
    }
    final fallback = overlay.animationDurationMs ?? animation.durationMs;
    return Duration(
      milliseconds: fallback.clamp(100, TextEntranceAnimation.maxContinuousMs),
    );
  }
  final overrideMs = overlay.animationDurationMs;
  if (overrideMs != null) {
    return Duration(milliseconds: overrideMs.clamp(100, 30000));
  }
  return Duration(milliseconds: animation.durationMs.clamp(100, 30000));
}

double entranceProgressAt({
  required TextOverlay overlay,
  required Duration position,
  required TextEntranceAnimation animation,
}) {
  if (animation.isNone) return 1;
  if (position < overlay.start) return 0;
  final elapsed = position - overlay.start;
  final totalMs =
      resolvedEntranceDuration(overlay: overlay, animation: animation)
          .inMilliseconds;
  if (totalMs <= 0) return 1;
  return (elapsed.inMilliseconds / totalMs).clamp(0.0, 1.0);
}

int entranceFrameIndex({
  required int elapsedMs,
  required int durationMs,
  required int frameCount,
  bool loop = false,
}) {
  if (frameCount <= 1) return 0;
  if (loop) {
    if (durationMs <= 0) return 0;
    final t = elapsedMs < 0 ? 0 : elapsedMs % durationMs;
    return (t / durationMs * frameCount).floor().clamp(0, frameCount - 1);
  }
  if (durationMs <= 0 || elapsedMs >= durationMs) return frameCount - 1;
  if (elapsedMs <= 0) return 0;
  final progress = elapsedMs / durationMs;
  return (progress * (frameCount - 1)).round().clamp(0, frameCount - 1);
}

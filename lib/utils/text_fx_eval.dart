import 'dart:math' as math;

import 'package:aveditor/models/text_fx.dart';
import 'package:aveditor/widgets/text_entrance.dart';
import 'package:characters/characters.dart';
import 'package:flutter/foundation.dart';

/// Intro / outro lengths for one overlay span (both shrink to fit a short
/// span, keeping their ratio).
@immutable
class TextFxTiming {
  const TextFxTiming({
    required this.spanMs,
    required this.introMs,
    required this.outroMs,
    this.lineMs = 0,
    this.lineCount = 0,
  });

  factory TextFxTiming.of(TextFx fx, int spanMs, {required String text}) {
    final span = math.max(1, spanMs);
    final lines = fx.lines;
    if (lines != null) {
      final count = fxLinesOf(text).length;
      // The last line needs time on screen too, so it counts as a step.
      final outro = math.min(fx.outro?.durationMs ?? 0, span ~/ 4);
      final step = math.max(1, math.min(lines.stepMs, (span - outro) ~/ count));
      return TextFxTiming(
        spanMs: span,
        introMs: step * (count - 1) + _enterMs(lines, step),
        outroMs: outro,
        lineMs: step,
        lineCount: count,
      );
    }
    var intro = fx.intro?.durationMs ?? 0;
    var outro = fx.outro?.durationMs ?? 0;
    final budget = span * 0.9;
    if (intro + outro > budget && intro + outro > 0) {
      final k = budget / (intro + outro);
      intro = (intro * k).floor();
      outro = (outro * k).floor();
    }
    return TextFxTiming(spanMs: span, introMs: intro, outroMs: outro);
  }

  final int spanMs;
  final int introMs;
  final int outroMs;

  /// Time per line and how many, for [TextFx.lines]; 0 otherwise.
  final int lineMs;
  final int lineCount;

  int get outroStartMs => spanMs - outroMs;
}

/// One particle at the sampled time. Offsets / sizes in px.
@immutable
class FxParticleSample {
  const FxParticleSample({
    required this.shape,
    required this.origin,
    required this.ou,
    required this.ov,
    required this.glyphPick,
    required this.dx,
    required this.dy,
    required this.size,
    required this.rotation,
    required this.opacity,
    required this.color,
    required this.blur,
    required this.vx,
    required this.vy,
    required this.stretch,
    this.image,
  });

  final FxShape shape;
  final String? image;
  final FxOrigin origin;

  /// 0…1 point on the text block for box / edge origins.
  final double ou;
  final double ov;

  /// 0…1 pick among painted glyphs for [FxOrigin.glyphs].
  final double glyphPick;
  final double dx;
  final double dy;
  final double size;
  final double rotation;
  final double opacity;

  /// ARGB, or null for the overlay accent colour.
  final int? color;
  final double blur;

  /// Velocity in px/s (spark streak direction).
  final double vx;
  final double vy;
  final double stretch;
}

/// One image layer at the sampled time.
@immutable
class FxImageSample {
  const FxImageSample({
    required this.layer,
    required this.opacity,
    required this.dx,
    required this.dy,
    required this.scale,
    required this.sx,
    required this.sy,
    required this.rotation,
  });

  final FxImageLayer layer;
  final double opacity;

  /// Motion offset in px on top of the layer's own placement.
  final double dx;
  final double dy;
  final double scale;
  final double sx;
  final double sy;

  /// Radians (layer rotation + motion).
  final double rotation;
}

/// The one line on screen with [TextFx.lines]. Painted in the middle of the
/// block instead of the whole text.
@immutable
class TextFxLine {
  const TextFxLine({
    required this.text,
    required this.size,
    required this.dx,
    required this.dy,
    required this.scaleX,
    required this.scaleY,
    required this.rotation,
    this.color,
  });

  final String text;

  /// Size × the line's own, before the motion. Painters lower it to fit.
  final double size;
  final double dx;
  final double dy;
  final double scaleX;
  final double scaleY;
  final double rotation;

  /// ARGB, or null for the overlay colour.
  final int? color;
}

/// Everything the painters need for one frame.
@immutable
class TextFxFrame {
  const TextFxFrame({
    required this.entrance,
    this.line,
    this.back = const [],
    this.front = const [],
    this.images = const [],
  });

  final TextEntranceState entrance;
  final TextFxLine? line;
  final List<FxParticleSample> back;
  final List<FxParticleSample> front;
  final List<FxImageSample> images;

  bool get hasExtras => back.isNotEmpty || front.isNotEmpty || images.isNotEmpty;
}

/// Lines shown one by one: the blank ones are skipped.
List<String> fxLinesOf(String text) {
  final lines = [
    for (final line in text.split('\n'))
      if (line.trim().isNotEmpty) line.trim(),
  ];
  return lines.isEmpty ? const [''] : lines;
}

/// A line comes on within its first 60 % and leaves within its last 40 %.
int _enterMs(FxLines lines, int step) =>
    math.min(lines.enter.durationMs, step * 6 ~/ 10);

/// How long [fx] moves on [text] without a rest: what previews add theirs to.
int textFxMotionMs(TextFx fx, String text) {
  final lines = fx.lines;
  final intro = lines == null
      ? fx.intro?.durationMs ?? 0
      : lines.stepMs * fxLinesOf(text).length;
  return intro + (fx.outro?.durationMs ?? 0);
}

const _mask = 0xFFFFFFFF;

/// 32-bit integer hash (same bits as the dashboard's `text-fx.ts`).
int fxHash32(int x) {
  x &= _mask;
  x = (x ^ 61) ^ (x >> 16);
  x = (x + ((x << 3) & _mask)) & _mask;
  x ^= x >> 4;
  x = (x * 0x27d4eb2d) & _mask;
  x ^= x >> 15;
  return x & _mask;
}

/// Stable 0…1 random from up to three small ints and a channel.
double fxRandom(int a, int b, int c, int channel) {
  final seed = ((a * 73856093) & _mask) ^
      ((b * 19349663) & _mask) ^
      ((c * 83492791) & _mask) ^
      ((channel * 2654435761) & _mask);
  return fxHash32(seed) / 4294967296.0;
}

double _ease(FxEase ease, double t) {
  switch (ease) {
    case FxEase.linear:
      return t;
    case FxEase.easeIn:
      return t * t * t;
    case FxEase.easeOut:
      final u = 1 - t;
      return 1 - u * u * u;
    case FxEase.easeInOut:
      return t < 0.5 ? 4 * t * t * t : 1 - math.pow(-2 * t + 2, 3) / 2;
    case FxEase.back:
      const c1 = 1.70158;
      const c3 = c1 + 1;
      return 1 + c3 * math.pow(t - 1, 3) + c1 * math.pow(t - 1, 2);
    case FxEase.elastic:
      if (t <= 0 || t >= 1) return t;
      const c4 = (2 * math.pi) / 3;
      return math.pow(2, -10 * t) * math.sin((t * 10 - 0.75) * c4) + 1;
    case FxEase.bounce:
      return _bounceOut(t);
    case FxEase.step:
      return t < 1 ? 0 : 1;
  }
}

double _bounceOut(double t) {
  const n1 = 7.5625;
  const d1 = 2.75;
  if (t < 1 / d1) return n1 * t * t;
  if (t < 2 / d1) {
    final u = t - 1.5 / d1;
    return n1 * u * u + 0.75;
  }
  if (t < 2.5 / d1) {
    final u = t - 2.25 / d1;
    return n1 * u * u + 0.9375;
  }
  final u = t - 2.625 / d1;
  return n1 * u * u + 0.984375;
}

double _lerp(double a, double b, double t) => a + (b - a) * t;

/// Interpolated key values at local progress [u].
FxKey sampleFxKeys(List<FxKey> keys, double u) {
  if (keys.isEmpty) return const FxKey(t: 0);
  if (u <= keys.first.t) return keys.first;
  if (u >= keys.last.t) return keys.last;
  for (var i = 1; i < keys.length; i++) {
    final b = keys[i];
    if (u > b.t) continue;
    final a = keys[i - 1];
    final span = b.t - a.t;
    final local = span <= 0 ? 1.0 : (u - a.t) / span;
    final e = _ease(b.ease, local.clamp(0.0, 1.0));
    return FxKey(
      t: u,
      opacity: _lerp(a.opacity, b.opacity, e),
      dx: _lerp(a.dx, b.dx, e),
      dy: _lerp(a.dy, b.dy, e),
      scale: _lerp(a.scale, b.scale, e),
      sx: _lerp(a.sx, b.sx, e),
      sy: _lerp(a.sy, b.sy, e),
      rotation: _lerp(a.rotation, b.rotation, e),
      blur: _lerp(a.blur, b.blur, e),
      r: _lerp(a.r, b.r, e),
    );
  }
  return keys.last;
}

/// Unit index per grapheme and the unit count.
({List<int> units, int count}) fxUnitsOf(List<String> graphemes, FxUnit unit) {
  final units = List<int>.filled(graphemes.length, 0);
  if (unit == FxUnit.all) return (units: units, count: 1);
  var index = -1;
  var line = 0;
  var inWord = false;
  for (var i = 0; i < graphemes.length; i++) {
    final g = graphemes[i];
    final blank = g.trim().isEmpty;
    switch (unit) {
      case FxUnit.glyph:
        if (!blank) index++;
        units[i] = math.max(0, index);
      case FxUnit.word:
        if (!blank && !inWord) index++;
        inWord = !blank;
        units[i] = math.max(0, index);
      case FxUnit.line:
        units[i] = line;
        if (g == '\n') line++;
      case FxUnit.all:
        break;
    }
  }
  final count = switch (unit) {
    FxUnit.line => line + 1,
    _ => math.max(1, index + 1),
  };
  return (units: units, count: count);
}

/// Start rank per unit for [order].
List<int> fxRanks(int count, FxOrder order) {
  final ids = List<int>.generate(count, (i) => i);
  final mid = (count - 1) / 2;
  switch (order) {
    case FxOrder.forward:
      break;
    case FxOrder.reverse:
      ids.sort((a, b) => b.compareTo(a));
    case FxOrder.center:
      ids.sort((a, b) {
        final c = (a - mid).abs().compareTo((b - mid).abs());
        return c != 0 ? c : a.compareTo(b);
      });
    case FxOrder.edges:
      ids.sort((a, b) {
        final c = (b - mid).abs().compareTo((a - mid).abs());
        return c != 0 ? c : a.compareTo(b);
      });
    case FxOrder.random:
      ids.sort((a, b) {
        final c = fxRandom(a, 7, 0, 1).compareTo(fxRandom(b, 7, 0, 1));
        return c != 0 ? c : a.compareTo(b);
      });
  }
  final ranks = List<int>.filled(count, 0);
  for (var r = 0; r < ids.length; r++) {
    ranks[ids[r]] = r;
  }
  return ranks;
}

/// Local 0…1 progress of the unit with [rank] at motion progress [t].
double fxUnitProgress(double t, int rank, int count, double overlap) {
  if (count <= 1) return t.clamp(0.0, 1.0);
  final step = 1 - overlap.clamp(0.0, 1.0);
  final w = 1 / (1 + (count - 1) * step);
  final start = rank * w * step;
  return ((t - start) / w).clamp(0.0, 1.0);
}

class _Pose {
  double opacity = 1;
  double dx = 0;
  double dy = 0;
  double scale = 1;
  double sx = 1;
  double sy = 1;
  double rotation = 0;
  double blur = 0;
  double radial = 0;
}

_Pose _motionPose({
  required FxMotion motion,
  required double t,
  required int unit,
  required int rank,
  required int count,
  required double fontSize,
}) {
  final u = fxUnitProgress(t, rank, count, motion.overlap);
  final k = sampleFxKeys(motion.keys, u);
  final pose = _Pose()
    ..opacity = k.opacity
    ..dx = k.dx * fontSize
    ..dy = k.dy * fontSize
    ..scale = k.scale
    ..sx = k.sx
    ..sy = k.sy
    ..rotation = k.rotation * math.pi / 180
    ..blur = k.blur * fontSize;
  final r = k.r;
  if (r != 0) {
    final j = motion.jitter;
    if (!j.isZero) {
      double rv(int ch) => fxRandom(unit, count, 3, ch) * 2 - 1;
      pose
        ..dx += j.dx * rv(1) * r * fontSize
        ..dy += j.dy * rv(2) * r * fontSize
        ..rotation += j.rotation * rv(3) * r * math.pi / 180
        ..scale += j.scale * rv(4) * r;
    }
    pose.radial = motion.radial * r * fontSize;
  }
  return pose;
}

void _applyHold({
  required _Pose pose,
  required FxHold hold,
  required int holdMs,
  required int unit,
  required int rank,
  required double fontSize,
}) {
  final phase = holdMs / hold.periodMs + rank * hold.phaseStep;
  final s = math.sin(2 * math.pi * phase);
  pose
    ..dx += hold.dx * s * fontSize
    ..dy += hold.dy * s * fontSize
    ..rotation += hold.rotation * s * math.pi / 180
    ..scale *= 1 + hold.scale * s
    ..opacity *= 1 - hold.opacity * (0.5 + 0.5 * s);
  if (hold.shake > 0) {
    final tick = holdMs ~/ 50;
    pose
      ..dx += (fxRandom(tick, unit, 11, 1) * 2 - 1) * hold.shake * fontSize
      ..dy += (fxRandom(tick, unit, 11, 2) * 2 - 1) * hold.shake * fontSize;
  }
  if (hold.flicker > 0) {
    final tick = holdMs ~/ 80;
    if (fxRandom(tick, 0, 13, 1) < hold.flicker) pose.opacity *= 0.3;
  }
}

/// Samples [fx] for [text] at [elapsedMs] since the overlay start.
TextFxFrame evaluateTextFx({
  required TextFx fx,
  required String text,
  required int elapsedMs,
  required int spanMs,
  required double fontSize,
  bool rest = false,
}) {
  final timing = TextFxTiming.of(fx, spanMs, text: text);
  // Rest: the settled look (text editing, paused on the first frame).
  final elapsed = rest ? timing.introMs : elapsedMs.clamp(0, timing.spanMs);
  final graphemes = text.characters.toList(growable: false);

  // Which phase owns the text right now.
  FxMotion? motion;
  var motionT = 1.0;
  var holdMs = -1;
  if (fx.intro != null && elapsed < timing.introMs) {
    motion = fx.intro;
    motionT = timing.introMs <= 0 ? 1 : elapsed / timing.introMs;
  } else if (fx.outro != null && elapsed >= timing.outroStartMs) {
    motion = fx.outro;
    motionT = timing.outroMs <= 0
        ? 1
        : (elapsed - timing.outroStartMs) / timing.outroMs;
  } else {
    holdMs = elapsed - timing.introMs;
  }

  final unitKind = motion?.unit ?? fx.hold?.unit ?? FxUnit.glyph;
  final split = fxUnitsOf(graphemes, unitKind);
  final ranks = fxRanks(split.count, motion?.order ?? FxOrder.forward);
  final holdSplit = fx.hold == null
      ? split
      : fxUnitsOf(graphemes, fx.hold!.unit);

  _Pose poseFor(int unit, int holdUnit) {
    final pose = motion == null
        ? _Pose()
        : _motionPose(
            motion: motion,
            t: motionT.clamp(0.0, 1.0),
            unit: unit,
            rank: ranks[unit],
            count: split.count,
            fontSize: fontSize,
          );
    if (holdMs >= 0 && fx.hold != null) {
      _applyHold(
        pose: pose,
        hold: fx.hold!,
        holdMs: holdMs,
        unit: holdUnit,
        rank: holdUnit,
        fontSize: fontSize,
      );
    }
    return pose;
  }

  TextFxLine? line;
  final TextEntranceState entrance;
  final lines = fx.lines;
  final layerUnit = unitKind == FxUnit.all &&
      (fx.hold == null || fx.hold!.unit == FxUnit.all);
  if (lines != null) {
    // Resting past the end shows the last line, before the start the first.
    final last = timing.lineCount - 1;
    final index = rest
        ? (elapsedMs >= timing.spanMs ? last : 0)
        : math.min(elapsed ~/ timing.lineMs, last);
    final pose = rest
        ? _Pose()
        : _linePose(
            fx: fx,
            lines: lines,
            timing: timing,
            index: index,
            elapsed: elapsed,
            fontSize: fontSize,
          );
    line = TextFxLine(
      text: fxLinesOf(text)[index],
      size: index == last && last > 0 ? lines.lastScale : lines.scale,
      dx: pose.dx,
      dy: pose.dy,
      scaleX: pose.scale * pose.sx,
      scaleY: pose.scale * pose.sy,
      rotation: pose.rotation,
      color: index == last && last > 0 ? lines.lastColor : null,
    );
    entrance = TextEntranceState(
      animationId: 'fx',
      progress: 1,
      glyphs: const [],
      layerOpacity: pose.opacity.clamp(0.0, 1.0),
      perGlyph: false,
    );
  } else if (layerUnit) {
    final pose = poseFor(0, 0);
    entrance = TextEntranceState(
      animationId: 'fx',
      progress: 1,
      glyphs: [
        for (final _ in graphemes)
          TextEntranceGlyph(opacity: pose.opacity.clamp(0.0, 1.0)),
      ],
      layerDx: pose.dx,
      layerDy: pose.dy,
      layerScale: pose.scale,
      layerScaleX: pose.sx,
      layerScaleY: pose.sy,
      layerRotation: pose.rotation,
      layerBlur: pose.blur,
      glyphPivotCenter: true,
    );
  } else {
    final cache = <int, _Pose>{};
    entrance = TextEntranceState(
      animationId: 'fx',
      progress: 1,
      glyphs: [
        for (var i = 0; i < graphemes.length; i++)
          () {
            final unit = split.units[i];
            final holdUnit = holdSplit.units[i];
            final pose = cache.putIfAbsent(
              unit * 100000 + holdUnit,
              () => poseFor(unit, holdUnit),
            );
            return TextEntranceGlyph(
              opacity: pose.opacity.clamp(0.0, 1.0),
              dx: pose.dx,
              dy: pose.dy,
              scale: pose.scale,
              scaleX: pose.sx,
              scaleY: pose.sy,
              rotation: pose.rotation,
              radial: pose.radial,
            );
          }(),
      ],
      glyphPivotCenter: true,
    );
  }

  final back = <FxParticleSample>[];
  final front = <FxParticleSample>[];
  for (var ei = 0; ei < (rest ? 0 : fx.particles.length); ei++) {
    final emitter = fx.particles[ei];
    final out = emitter.z == FxZ.back ? back : front;
    _sampleEmitter(
      emitter: emitter,
      index: ei,
      timing: timing,
      elapsed: elapsed,
      fontSize: fontSize,
      out: out,
    );
  }

  final images = <FxImageSample>[
    for (final layer in fx.images)
      _sampleImage(
        layer: layer,
        timing: timing,
        elapsed: elapsed,
        fontSize: fontSize,
        textGone: motion == fx.outro && motion != null && motionT >= 1,
      ),
  ];

  return TextFxFrame(
    entrance: entrance,
    line: line,
    back: back,
    front: front,
    images: images,
  );
}

/// Motion of line [index]: on, then off again unless it is the last one,
/// which rests and leaves with the outro.
_Pose _linePose({
  required TextFx fx,
  required FxLines lines,
  required TextFxTiming timing,
  required int index,
  required int elapsed,
  required double fontSize,
}) {
  _Pose at(FxMotion motion, double t) => _motionPose(
    motion: motion,
    t: t.clamp(0.0, 1.0),
    unit: 0,
    rank: 0,
    count: 1,
    fontSize: fontSize,
  );
  final local = elapsed - index * timing.lineMs;
  final enterMs = _enterMs(lines, timing.lineMs);
  if (local < enterMs) return at(lines.enter, local / enterMs);
  if (index < timing.lineCount - 1) {
    final exit = lines.exit;
    if (exit == null) return _Pose();
    final exitMs = math.min(exit.durationMs, timing.lineMs * 4 ~/ 10);
    final start = timing.lineMs - exitMs;
    return local < start ? _Pose() : at(exit, (local - start) / exitMs);
  }
  final outro = fx.outro;
  if (outro != null && elapsed >= timing.outroStartMs) {
    return at(outro, (elapsed - timing.outroStartMs) / timing.outroMs);
  }
  final pose = _Pose();
  final hold = fx.hold;
  if (hold != null) {
    _applyHold(
      pose: pose,
      hold: hold,
      holdMs: local - enterMs,
      unit: 0,
      rank: 0,
      fontSize: fontSize,
    );
  }
  return pose;
}

void _sampleEmitter({
  required FxEmitter emitter,
  required int index,
  required TextFxTiming timing,
  required int elapsed,
  required double fontSize,
  required List<FxParticleSample> out,
}) {
  final windowStart = switch (emitter.trigger) {
    FxTrigger.intro || FxTrigger.line => 0,
    FxTrigger.hold => timing.introMs,
    FxTrigger.outro => timing.outroStartMs,
  };
  final windowEnd = switch (emitter.trigger) {
    FxTrigger.intro => timing.spanMs,
    FxTrigger.line => timing.lineMs * (timing.lineCount - 1),
    FxTrigger.hold => timing.outroStartMs,
    FxTrigger.outro => timing.spanMs,
  };
  final local = elapsed - windowStart - emitter.atMs;
  if (local < 0) return;
  if (emitter.trigger == FxTrigger.line && timing.lineCount < 2) return;

  final tail = emitter.emitMs + emitter.lifeMs.max;
  final repeat = switch (emitter.trigger) {
    FxTrigger.hold => emitter.repeatMs,
    FxTrigger.line => timing.lineMs,
    _ => 0,
  };
  var firstCycle = 0;
  var lastCycle = 0;
  if (repeat > 0) {
    firstCycle = math.max(0, ((local - tail) / repeat).floor());
    lastCycle = local ~/ repeat;
  }

  for (var cycle = firstCycle; cycle <= lastCycle; cycle++) {
    final cycleStart = cycle * repeat;
    // Hold bursts never begin once the outro has started.
    if (windowStart + emitter.atMs + cycleStart >= windowEnd) break;
    for (var i = 0; i < emitter.count; i++) {
      double rnd(int ch) => fxRandom(index, i, cycle, ch);
      final spawn = emitter.count <= 1
          ? 0.0
          : emitter.emitMs * (i / (emitter.count - 1));
      final life = emitter.lifeMs.lerp(rnd(1));
      final age = local - cycleStart - spawn;
      if (age < 0 || age > life) continue;
      final frac = life <= 0 ? 1.0 : age / life;
      final angle =
          (emitter.angle + (rnd(2) - 0.5) * emitter.spread) * math.pi / 180;
      final speed = emitter.speed.lerp(rnd(3)) * fontSize;
      final vx0 = math.cos(angle) * speed;
      final vy0 = math.sin(angle) * speed;
      final t = age / 1000;
      final k = emitter.drag;
      final travel = k > 0 ? (1 - math.exp(-k * t)) / k : t;
      final decay = k > 0 ? math.exp(-k * t) : 1.0;
      final g = emitter.gravity * fontSize;
      final dx = vx0 * travel;
      final dy = vy0 * travel + 0.5 * g * t * t;
      final size =
          emitter.size.lerp(rnd(4)) * fontSize * _lerp(1, emitter.grow, frac);
      final spinDir = rnd(6) < 0.5 ? -1.0 : 1.0;
      final rotation = rnd(5) * 2 * math.pi +
          spinDir * emitter.spin * (0.5 + rnd(7) * 0.5) * t * math.pi / 180;
      var opacity = 1.0;
      if (emitter.fadeIn > 0 && frac < emitter.fadeIn) {
        opacity = frac / emitter.fadeIn;
      }
      if (frac > 0.6) opacity *= (1 - (frac - 0.6) / 0.4).clamp(0.0, 1.0);
      final palette = emitter.colors.length + (emitter.useAccent ? 1 : 0);
      int? color;
      if (palette > 0) {
        final pick = (rnd(8) * palette).floor().clamp(0, palette - 1);
        color = pick < emitter.colors.length ? emitter.colors[pick] : null;
      } else {
        color = 0xFFFFFFFF;
      }
      final (ou, ov) = switch (emitter.origin) {
        FxOrigin.center => (0.5, 0.5),
        FxOrigin.glyphs => (0.5, 0.5),
        FxOrigin.box => (rnd(9), rnd(10)),
        FxOrigin.top => (rnd(9), 0.0),
        FxOrigin.bottom => (rnd(9), 1.0),
        FxOrigin.left => (0.0, rnd(10)),
        FxOrigin.right => (1.0, rnd(10)),
      };
      out.add(
        FxParticleSample(
          shape: emitter.shape,
          image: emitter.image,
          origin: emitter.origin,
          ou: ou,
          ov: ov,
          glyphPick: rnd(9),
          dx: dx,
          dy: dy,
          size: size,
          rotation: rotation,
          opacity: opacity,
          color: color,
          blur: emitter.blur * fontSize,
          vx: vx0 * decay,
          vy: vy0 * decay + g * t,
          stretch: emitter.stretch,
        ),
      );
    }
  }
}

FxImageSample _sampleImage({
  required FxImageLayer layer,
  required TextFxTiming timing,
  required int elapsed,
  required double fontSize,
  required bool textGone,
}) {
  _Pose pose = _Pose();
  final intro = layer.intro;
  final outro = layer.outro;
  final introMs = intro == null
      ? 0
      : math.min(intro.durationMs, math.max(timing.introMs, intro.durationMs));
  if (intro != null && elapsed < introMs) {
    pose = _motionPose(
      motion: intro,
      t: introMs <= 0 ? 1 : elapsed / introMs,
      unit: 0,
      rank: 0,
      count: 1,
      fontSize: fontSize,
    );
  } else if (outro != null) {
    final outroMs = math.min(outro.durationMs, timing.spanMs);
    final start = timing.spanMs - outroMs;
    if (elapsed >= start) {
      pose = _motionPose(
        motion: outro,
        t: outroMs <= 0 ? 1 : (elapsed - start) / outroMs,
        unit: 0,
        rank: 0,
        count: 1,
        fontSize: fontSize,
      );
    }
  }
  if (layer.hold != null &&
      elapsed >= timing.introMs &&
      elapsed < timing.outroStartMs) {
    _applyHold(
      pose: pose,
      hold: layer.hold!,
      holdMs: elapsed - timing.introMs,
      unit: 0,
      rank: 0,
      fontSize: fontSize,
    );
  }
  // A layer without its own outro leaves with the text.
  if (outro == null && textGone) pose.opacity = 0;
  return FxImageSample(
    layer: layer,
    opacity: (pose.opacity * layer.opacity).clamp(0.0, 1.0),
    dx: pose.dx,
    dy: pose.dy,
    scale: pose.scale,
    sx: pose.sx,
    sy: pose.sy,
    rotation: pose.rotation + layer.rotation * math.pi / 180,
  );
}

/// Export: how long the intro needs frames (intro motion, intro bursts and
/// image intros), from the overlay start.
int textFxIntroSpanMs(TextFx fx, TextFxTiming timing) {
  var ms = timing.introMs;
  for (final e in fx.particles) {
    if (e.trigger == FxTrigger.intro) ms = math.max(ms, e.tailMs);
  }
  for (final l in fx.images) {
    if (l.intro != null) ms = math.max(ms, l.intro!.durationMs);
  }
  return math.min(ms, timing.spanMs);
}

/// Export: how long before the end the outro needs frames.
int textFxOutroSpanMs(TextFx fx, TextFxTiming timing) {
  var ms = timing.outroMs;
  for (final l in fx.images) {
    if (l.outro != null) ms = math.max(ms, l.outro!.durationMs);
  }
  return math.min(ms, timing.spanMs);
}

import 'package:flutter/foundation.dart';

/// Text FX engine (server-driven motion v2): intro / hold / outro keyframes,
/// particles and image layers on top of a text look.
///
/// The catalog sends `fx` only to clients that ask with `fx=<engine>`; a
/// template needing a newer [TextFx.engine] than [kTextFxEngine] is ignored.
/// 2: [TextFx.lines], one line at a time (countdown).
const int kTextFxEngine = 2;

double _d(Object? v, double fallback) => (v as num?)?.toDouble() ?? fallback;

int _i(Object? v, int fallback) => (v as num?)?.toInt() ?? fallback;

/// [min, max] pair; a single number means both.
@immutable
class FxRange {
  const FxRange(this.min, this.max);

  final double min;
  final double max;

  double lerp(double t) => min + (max - min) * t;

  static FxRange parse(Object? raw, FxRange fallback) {
    if (raw is num) return FxRange(raw.toDouble(), raw.toDouble());
    if (raw is List && raw.length >= 2) {
      return FxRange(_d(raw[0], fallback.min), _d(raw[1], fallback.max));
    }
    return fallback;
  }

  List<double> toJson() => [min, max];
}

/// Easing applied on the segment that ends at a key.
enum FxEase {
  linear,
  easeIn,
  easeOut,
  easeInOut,
  back,
  elastic,
  bounce,
  step;

  static FxEase parse(Object? raw) => switch (raw) {
        'in' => FxEase.easeIn,
        'out' => FxEase.easeOut,
        'inOut' => FxEase.easeInOut,
        'back' => FxEase.back,
        'elastic' => FxEase.elastic,
        'bounce' => FxEase.bounce,
        'step' => FxEase.step,
        _ => FxEase.linear,
      };

  String get wire => switch (this) {
        FxEase.linear => 'linear',
        FxEase.easeIn => 'in',
        FxEase.easeOut => 'out',
        FxEase.easeInOut => 'inOut',
        FxEase.back => 'back',
        FxEase.elastic => 'elastic',
        FxEase.bounce => 'bounce',
        FxEase.step => 'step',
      };
}

/// One keyframe; missing values are the resting value (visible, in place).
/// Distances are × fontSize, rotation in degrees.
@immutable
class FxKey {
  const FxKey({
    required this.t,
    this.ease = FxEase.linear,
    this.opacity = 1,
    this.dx = 0,
    this.dy = 0,
    this.scale = 1,
    this.sx = 1,
    this.sy = 1,
    this.rotation = 0,
    this.blur = 0,
    this.r = 0,
  });

  final double t;
  final FxEase ease;
  final double opacity;
  final double dx;
  final double dy;
  final double scale;
  final double sx;
  final double sy;
  final double rotation;

  /// Layer blur × fontSize (unit `all` only).
  final double blur;

  /// Weight (0…1+) of the motion's per-unit [FxMotion.jitter] and
  /// [FxMotion.radial] offsets at this key.
  final double r;

  factory FxKey.fromJson(Map<String, dynamic> json) => FxKey(
        t: _d(json['t'], 0).clamp(0.0, 1.0),
        ease: FxEase.parse(json['ease']),
        opacity: _d(json['opacity'], 1),
        dx: _d(json['dx'], 0),
        dy: _d(json['dy'], 0),
        scale: _d(json['scale'], 1),
        sx: _d(json['sx'], 1),
        sy: _d(json['sy'], 1),
        rotation: _d(json['rotation'], 0),
        blur: _d(json['blur'], 0),
        r: _d(json['r'], 0),
      );
}

/// Per-unit random offsets (seeded, stable) scaled by [FxKey.r].
@immutable
class FxJitter {
  const FxJitter({this.dx = 0, this.dy = 0, this.rotation = 0, this.scale = 0});

  final double dx;
  final double dy;
  final double rotation;
  final double scale;

  bool get isZero => dx == 0 && dy == 0 && rotation == 0 && scale == 0;

  factory FxJitter.fromJson(Map<String, dynamic>? json) {
    if (json == null) return const FxJitter();
    return FxJitter(
      dx: _d(json['dx'], 0),
      dy: _d(json['dy'], 0),
      rotation: _d(json['rotation'], 0),
      scale: _d(json['scale'], 0),
    );
  }
}

/// What moves as one piece.
enum FxUnit {
  glyph,
  word,
  line,
  all;

  static FxUnit parse(Object? raw) => switch (raw) {
        'word' => FxUnit.word,
        'line' => FxUnit.line,
        'all' => FxUnit.all,
        _ => FxUnit.glyph,
      };
}

/// Which unit starts first.
enum FxOrder {
  forward,
  reverse,
  center,
  edges,
  random;

  static FxOrder parse(Object? raw) => switch (raw) {
        'reverse' => FxOrder.reverse,
        'center' => FxOrder.center,
        'edges' => FxOrder.edges,
        'random' => FxOrder.random,
        _ => FxOrder.forward,
      };
}

/// Intro (ends at rest) or outro (starts at rest) keyframe motion.
@immutable
class FxMotion {
  const FxMotion({
    required this.durationMs,
    required this.keys,
    this.unit = FxUnit.glyph,
    this.order = FxOrder.forward,
    this.overlap = 0.6,
    this.jitter = const FxJitter(),
    this.radial = 0,
  });

  final int durationMs;
  final FxUnit unit;
  final FxOrder order;

  /// 0 = units run one after another, 1 = all at once.
  final double overlap;
  final List<FxKey> keys;
  final FxJitter jitter;

  /// Push away from the text block centre, × fontSize (scaled by key r).
  final double radial;

  static FxMotion? fromJson(Object? raw) {
    if (raw is! Map<String, dynamic>) return null;
    final keys = [
      for (final k in (raw['keys'] as List? ?? const []))
        if (k is Map<String, dynamic>) FxKey.fromJson(k),
    ]..sort((a, b) => a.t.compareTo(b.t));
    if (keys.isEmpty) return null;
    return FxMotion(
      durationMs: _i(raw['durationMs'], 600).clamp(50, 10000),
      unit: FxUnit.parse(raw['unit']),
      order: FxOrder.parse(raw['order']),
      overlap: _d(raw['overlap'], 0.6).clamp(0.0, 1.0),
      keys: keys,
      jitter: FxJitter.fromJson(raw['jitter'] as Map<String, dynamic>?),
      radial: _d(raw['radial'], 0),
    );
  }
}

/// One line of the text at a time, big in the middle of the block. The last
/// line stays until the end.
@immutable
class FxLines {
  const FxLines({
    required this.stepMs,
    required this.scale,
    required this.lastScale,
    required this.enter,
    this.exit,
    this.lastColor,
  });

  /// Time per line; shorter when the title is too short for all of them.
  final int stepMs;

  /// Size of a line × its size in the block.
  final double scale;
  final double lastScale;
  final FxMotion enter;
  final FxMotion? exit;

  /// ARGB of the last line; null = the text colour.
  final int? lastColor;

  static FxLines? fromJson(Object? raw) {
    if (raw is! Map<String, dynamic>) return null;
    final enter = FxMotion.fromJson(raw['enter']);
    final stepMs = (raw['stepMs'] as num?)?.toInt();
    if (enter == null || stepMs == null || stepMs <= 0) return null;
    final scale = _d(raw['scale'], 1);
    return FxLines(
      stepMs: stepMs,
      scale: scale,
      lastScale: _d(raw['lastScale'], scale),
      enter: enter,
      exit: FxMotion.fromJson(raw['exit']),
      lastColor: parseFxColor(raw['lastColor']),
    );
  }
}

/// Looping motion while the text rests between intro and outro.
@immutable
class FxHold {
  const FxHold({
    this.periodMs = 1200,
    this.unit = FxUnit.glyph,
    this.phaseStep = 0,
    this.dx = 0,
    this.dy = 0,
    this.rotation = 0,
    this.scale = 0,
    this.opacity = 0,
    this.shake = 0,
    this.flicker = 0,
  });

  final int periodMs;
  final FxUnit unit;

  /// Phase offset per unit rank (0…1 of a period).
  final double phaseStep;
  final double dx;
  final double dy;
  final double rotation;
  final double scale;

  /// Opacity dip depth (0…1).
  final double opacity;

  /// Random jitter × fontSize.
  final double shake;

  /// Chance (0…1) per tick that the text dims (neon flicker).
  final double flicker;

  static FxHold? fromJson(Object? raw) {
    if (raw is! Map<String, dynamic>) return null;
    return FxHold(
      periodMs: _i(raw['periodMs'], 1200).clamp(100, 20000),
      unit: FxUnit.parse(raw['unit']),
      phaseStep: _d(raw['phaseStep'], 0),
      dx: _d(raw['dx'], 0),
      dy: _d(raw['dy'], 0),
      rotation: _d(raw['rotation'], 0),
      scale: _d(raw['scale'], 0),
      opacity: _d(raw['opacity'], 0).clamp(0.0, 1.0),
      shake: _d(raw['shake'], 0),
      flicker: _d(raw['flicker'], 0).clamp(0.0, 1.0),
    );
  }
}

enum FxTrigger {
  intro,
  hold,
  outro,

  /// Each line of [TextFx.lines] as it comes on, except the last.
  line;

  static FxTrigger parse(Object? raw) => switch (raw) {
        'hold' => FxTrigger.hold,
        'outro' => FxTrigger.outro,
        'line' => FxTrigger.line,
        _ => FxTrigger.intro,
      };
}

enum FxShape {
  circle,
  spark,
  shard,
  star,
  heart,
  confetti,
  smoke,
  ring,
  square,
  image;

  static FxShape parse(Object? raw) => switch (raw) {
        'spark' => FxShape.spark,
        'shard' => FxShape.shard,
        'star' => FxShape.star,
        'heart' => FxShape.heart,
        'confetti' => FxShape.confetti,
        'smoke' => FxShape.smoke,
        'ring' => FxShape.ring,
        'square' => FxShape.square,
        'image' => FxShape.image,
        _ => FxShape.circle,
      };
}

enum FxOrigin {
  center,
  glyphs,
  box,
  top,
  bottom,
  left,
  right;

  static FxOrigin parse(Object? raw) => switch (raw) {
        'glyphs' => FxOrigin.glyphs,
        'box' => FxOrigin.box,
        'top' => FxOrigin.top,
        'bottom' => FxOrigin.bottom,
        'left' => FxOrigin.left,
        'right' => FxOrigin.right,
        _ => FxOrigin.center,
      };
}

enum FxZ {
  front,
  back;

  static FxZ parse(Object? raw) => raw == 'back' ? FxZ.back : FxZ.front;
}

/// Particle emitter. Speeds / sizes are × fontSize (per second for speed),
/// angles in degrees (0 = right, -90 = up).
@immutable
class FxEmitter {
  const FxEmitter({
    this.trigger = FxTrigger.intro,
    this.atMs = 0,
    this.emitMs = 0,
    this.repeatMs = 0,
    this.count = 12,
    this.shape = FxShape.circle,
    this.image,
    this.colors = const [],
    this.useAccent = false,
    this.origin = FxOrigin.center,
    this.angle = -90,
    this.spread = 360,
    this.speed = const FxRange(2, 5),
    this.gravity = 0,
    this.drag = 0,
    this.lifeMs = const FxRange(500, 900),
    this.size = const FxRange(0.06, 0.14),
    this.grow = 1,
    this.spin = 0,
    this.fadeIn = 0,
    this.z = FxZ.front,
    this.blur = 0,
    this.stretch = 0,
  });

  final FxTrigger trigger;

  /// Delay from the trigger window start.
  final int atMs;

  /// Spawn window; 0 spawns all at once (burst).
  final int emitMs;

  /// Hold only: re-emit every [repeatMs] (0 = once).
  final int repeatMs;
  final int count;
  final FxShape shape;

  /// Sprite URL for [FxShape.image] (catalog-relative or absolute).
  final String? image;

  /// ARGB colours picked per particle.
  final List<int> colors;

  /// Adds the overlay colour to [colors].
  final bool useAccent;
  final FxOrigin origin;
  final double angle;
  final double spread;
  final FxRange speed;
  final double gravity;

  /// Velocity decay per second.
  final double drag;
  final FxRange lifeMs;
  final FxRange size;

  /// End size multiplier.
  final double grow;

  /// Max spin in degrees per second (random sign).
  final double spin;

  /// Fraction of life spent fading in.
  final double fadeIn;
  final FxZ z;

  /// Blur × fontSize (smoke / glow).
  final double blur;

  /// Spark streak length × speed (seconds of travel).
  final double stretch;

  static FxEmitter? fromJson(Object? raw) {
    if (raw is! Map<String, dynamic>) return null;
    return FxEmitter(
      trigger: FxTrigger.parse(raw['trigger']),
      atMs: _i(raw['atMs'], 0),
      emitMs: _i(raw['emitMs'], 0),
      repeatMs: _i(raw['repeatMs'], 0),
      count: _i(raw['count'], 12).clamp(1, 160),
      shape: FxShape.parse(raw['shape']),
      image: raw['image'] as String?,
      colors: [
        for (final c in (raw['colors'] as List? ?? const []))
          ?parseFxColor(c),
      ],
      useAccent: raw['accent'] as bool? ?? false,
      origin: FxOrigin.parse(raw['origin']),
      angle: _d(raw['angle'], -90),
      spread: _d(raw['spread'], 360),
      speed: FxRange.parse(raw['speed'], const FxRange(2, 5)),
      gravity: _d(raw['gravity'], 0),
      drag: _d(raw['drag'], 0).clamp(0.0, 30.0),
      lifeMs: FxRange.parse(raw['lifeMs'], const FxRange(500, 900)),
      size: FxRange.parse(raw['size'], const FxRange(0.06, 0.14)),
      grow: _d(raw['grow'], 1),
      spin: _d(raw['spin'], 0),
      fadeIn: _d(raw['fadeIn'], 0).clamp(0.0, 0.9),
      z: FxZ.parse(raw['z']),
      blur: _d(raw['blur'], 0),
      stretch: _d(raw['stretch'], 0),
    );
  }

  /// Longest time a particle can be alive after the window start.
  int get tailMs => atMs + emitMs + lifeMs.max.ceil();
}

enum FxAnchor {
  center,
  top,
  bottom,
  left,
  right,
  topLeft,
  topRight,
  bottomLeft,
  bottomRight;

  static FxAnchor parse(Object? raw) => switch (raw) {
        'top' => FxAnchor.top,
        'bottom' => FxAnchor.bottom,
        'left' => FxAnchor.left,
        'right' => FxAnchor.right,
        'topLeft' => FxAnchor.topLeft,
        'topRight' => FxAnchor.topRight,
        'bottomLeft' => FxAnchor.bottomLeft,
        'bottomRight' => FxAnchor.bottomRight,
        _ => FxAnchor.center,
      };

  /// -1…1 position on the text block.
  ({double x, double y}) get unit => switch (this) {
        FxAnchor.center => (x: 0, y: 0),
        FxAnchor.top => (x: 0, y: -1),
        FxAnchor.bottom => (x: 0, y: 1),
        FxAnchor.left => (x: -1, y: 0),
        FxAnchor.right => (x: 1, y: 0),
        FxAnchor.topLeft => (x: -1, y: -1),
        FxAnchor.topRight => (x: 1, y: -1),
        FxAnchor.bottomLeft => (x: -1, y: 1),
        FxAnchor.bottomRight => (x: 1, y: 1),
      };
}

/// Picture placed on the text block (card, sticker, frame, texture).
@immutable
class FxImageLayer {
  const FxImageLayer({
    required this.url,
    this.z = FxZ.back,
    this.anchor = FxAnchor.center,
    this.width = 0,
    this.widthEm = 0,
    this.aspect = 1,
    this.dx = 0,
    this.dy = 0,
    this.opacity = 1,
    this.rotation = 0,
    this.tint = false,
    this.intro,
    this.outro,
    this.hold,
  });

  final String url;
  final FxZ z;
  final FxAnchor anchor;

  /// Width × text block width (wins when > 0).
  final double width;

  /// Width × fontSize (used when [width] is 0).
  final double widthEm;

  /// Height / width of the picture (layout before it loads).
  final double aspect;
  final double dx;
  final double dy;
  final double opacity;
  final double rotation;

  /// Recolours the picture with the overlay colour.
  final bool tint;
  final FxMotion? intro;
  final FxMotion? outro;
  final FxHold? hold;

  static FxImageLayer? fromJson(Object? raw) {
    if (raw is! Map<String, dynamic>) return null;
    final url = raw['url'] as String?;
    if (url == null || url.isEmpty) return null;
    return FxImageLayer(
      url: url,
      z: FxZ.parse(raw['z']),
      anchor: FxAnchor.parse(raw['anchor']),
      width: _d(raw['width'], 0),
      widthEm: _d(raw['widthEm'], 0),
      aspect: _d(raw['aspect'], 1).clamp(0.05, 20.0),
      dx: _d(raw['dx'], 0),
      dy: _d(raw['dy'], 0),
      opacity: _d(raw['opacity'], 1).clamp(0.0, 1.0),
      rotation: _d(raw['rotation'], 0),
      tint: raw['tint'] as bool? ?? false,
      intro: FxMotion.fromJson(raw['intro']),
      outro: FxMotion.fromJson(raw['outro']),
      hold: FxHold.fromJson(raw['hold']),
    );
  }
}

/// Template FX descriptor (catalog `fx`).
@immutable
class TextFx {
  const TextFx({
    this.engine = kTextFxEngine,
    this.lines,
    this.intro,
    this.outro,
    this.hold,
    this.particles = const [],
    this.images = const [],
  });

  final int engine;

  /// Shows the lines of the text one after another; replaces [intro].
  final FxLines? lines;
  final FxMotion? intro;
  final FxMotion? outro;
  final FxHold? hold;
  final List<FxEmitter> particles;
  final List<FxImageLayer> images;

  bool get isSupported => engine <= kTextFxEngine;

  /// Something keeps moving between intro and outro.
  bool get animatesWhileHolding =>
      lines != null ||
      hold != null ||
      particles.any((e) => e.trigger == FxTrigger.hold) ||
      images.any((l) => l.hold != null);

  Iterable<String> get imageUrls sync* {
    for (final layer in images) {
      yield layer.url;
    }
    for (final e in particles) {
      if (e.shape == FxShape.image && e.image != null) yield e.image!;
    }
  }

  /// Null for a missing, empty or too-new descriptor.
  static TextFx? fromJson(Object? raw) {
    if (raw is! Map<String, dynamic>) return null;
    final fx = TextFx(
      engine: _i(raw['engine'], kTextFxEngine),
      lines: FxLines.fromJson(raw['lines']),
      intro: FxMotion.fromJson(raw['intro']),
      outro: FxMotion.fromJson(raw['outro']),
      hold: FxHold.fromJson(raw['hold']),
      particles: [
        for (final e in (raw['particles'] as List? ?? const []))
          ?FxEmitter.fromJson(e),
      ],
      images: [
        for (final l in (raw['images'] as List? ?? const []))
          ?FxImageLayer.fromJson(l),
      ],
    );
    if (!fx.isSupported) return null;
    if (fx.lines == null &&
        fx.intro == null &&
        fx.outro == null &&
        fx.hold == null &&
        fx.particles.isEmpty &&
        fx.images.isEmpty) {
      return null;
    }
    return fx;
  }
}

/// `#RRGGBB`, `#AARRGGBB` or an ARGB int.
int? parseFxColor(Object? raw) {
  if (raw is int) return raw;
  if (raw is! String) return null;
  var hex = raw.trim();
  if (hex.startsWith('#')) hex = hex.substring(1);
  if (hex.length == 6) hex = 'FF$hex';
  if (hex.length != 8) return null;
  return int.tryParse(hex, radix: 16);
}

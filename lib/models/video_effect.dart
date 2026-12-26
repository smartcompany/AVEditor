import 'dart:ui';

import 'package:aveditor/models/effect_access_tier.dart';
import 'package:flutter/foundation.dart';

/// Drawn shapes a server effect can be made of. Their order is the order of
/// the cells in the sprite sheet (see `VideoEffectSprites`).
enum EffectShape { sparkle, dot, glow, ring, heart, petal, paper }

/// One kind of moving shape in a [VideoEffect].
@immutable
class EffectLayer {
  const EffectLayer({
    required this.shape,
    required this.colors,
    required this.count,
    required this.minSize,
    required this.maxSize,
    required this.opacity,
    required this.cycles,
    required this.drift,
    required this.sway,
    required this.spin,
  });

  final EffectShape shape;
  final List<Color> colors;
  final int count;

  /// Of the frame's short side.
  final double minSize;
  final double maxSize;
  final double opacity;

  /// How often each shape appears and fades within one loop.
  final int cycles;

  /// Way travelled while visible, in frame widths and heights.
  final Offset drift;

  /// Side-to-side swing, in frame widths.
  final double sway;

  /// Turns while visible.
  final double spin;

  static const _maxCount = 400;

  static EffectLayer? tryParse(Object? json) {
    if (json is! Map) return null;
    final shape = EffectShape.values.asNameMap()[json['shape']];
    final colors = parseHexColors(json['colors'], atLeast: 1);
    final count = json['count'];
    final size = _pair(json['size']);
    final opacity = json['opacity'];
    final cycles = json['cycles'];
    final drift = _pair(json['drift']);
    final sway = json['sway'];
    final spin = json['spin'];
    if (shape == null ||
        colors == null ||
        count is! int ||
        count < 1 ||
        count > _maxCount ||
        size == null ||
        size.dx <= 0 ||
        size.dy < size.dx ||
        opacity is! num ||
        opacity <= 0 ||
        opacity > 1 ||
        cycles is! int ||
        cycles < 1 ||
        drift == null ||
        sway is! num ||
        spin is! num) {
      return null;
    }
    return EffectLayer(
      shape: shape,
      colors: colors,
      count: count,
      minSize: size.dx,
      maxSize: size.dy,
      opacity: opacity.toDouble(),
      cycles: cycles,
      drift: drift,
      sway: sway.toDouble(),
      spin: spin.toDouble(),
    );
  }

  Map<String, dynamic> toJson() => {
    'shape': shape.name,
    'colors': [for (final color in colors) hexOf(color)],
    'count': count,
    'size': [minSize, maxSize],
    'opacity': opacity,
    'cycles': cycles,
    'drift': [drift.dx, drift.dy],
    'sway': sway,
    'spin': spin,
  };

  static Offset? _pair(Object? json) {
    if (json is! List || json.length != 2) return null;
    final [a, b] = json;
    return a is num && b is num ? Offset(a.toDouble(), b.toDouble()) : null;
  }
}

/// A moving picture effect over the whole frame (gold glitter, snow, …), from
/// the server. A project keeps the full description, so it looks the same
/// after the server changes or drops the effect.
@immutable
class VideoEffect {
  const VideoEffect({
    required this.id,
    required this.titles,
    required this.colors,
    required this.loop,
    required this.layers,
    required this.accessTier,
  });

  final String id;

  /// Plan it needs. A project keeps the one from when it was picked.
  final EffectAccessTier accessTier;

  /// Name per language code.
  final Map<String, String> titles;

  /// Tile gradient.
  final List<Color> colors;

  /// The movement starts over, without a seam, after this long.
  final Duration loop;
  final List<EffectLayer> layers;

  String? title(String languageCode) => titles[languageCode] ?? titles['en'];

  /// Null when anything is missing or unknown to this app version.
  static VideoEffect? tryParse(Object? json) {
    if (json is! Map) return null;
    final id = json['id'];
    final loopMs = json['loopMs'];
    final layers = json['layers'];
    final colors = parseHexColors(json['colors'], atLeast: 2);
    if (id is! String ||
        id.isEmpty ||
        loopMs is! int ||
        loopMs < 1000 ||
        loopMs > 10000 ||
        layers is! List ||
        layers.isEmpty ||
        colors == null) {
      return null;
    }
    final parsed = layers.map(EffectLayer.tryParse).toList();
    if (parsed.contains(null)) return null;
    return VideoEffect(
      id: id,
      titles: parseTitles(json['titles']),
      colors: colors,
      loop: Duration(milliseconds: loopMs),
      layers: parsed.nonNulls.toList(),
      accessTier: EffectAccessTier.fromJson(json['accessTier']),
    );
  }

  Map<String, dynamic> toJson() => {
    'id': id,
    'titles': titles,
    'colors': [for (final color in colors) hexOf(color)],
    'loopMs': loop.inMilliseconds,
    'layers': [for (final layer in layers) layer.toJson()],
    if (accessTier.isPaid) 'accessTier': accessTier.toJson(),
  };
}

/// Colour grade of the whole video, from the server. Texts, stickers and
/// effects keep their own colours.
@immutable
class VideoLook {
  const VideoLook({
    required this.id,
    required this.titles,
    required this.matrix,
    required this.accessTier,
  });

  final String id;

  /// Plan it needs. A project keeps the one from when it was picked.
  final EffectAccessTier accessTier;

  /// Name per language code.
  final Map<String, String> titles;

  /// 4×5 colour matrix as [ColorFilter.matrix] takes it (offsets 0–255).
  final List<double> matrix;

  String? title(String languageCode) => titles[languageCode] ?? titles['en'];

  static VideoLook? tryParse(Object? json) {
    if (json is! Map) return null;
    final id = json['id'];
    final matrix = json['matrix'];
    if (id is! String ||
        id.isEmpty ||
        matrix is! List ||
        matrix.length != 20 ||
        matrix.any((value) => value is! num)) {
      return null;
    }
    return VideoLook(
      id: id,
      titles: parseTitles(json['titles']),
      matrix: [for (final value in matrix) (value as num).toDouble()],
      accessTier: EffectAccessTier.fromJson(json['accessTier']),
    );
  }

  Map<String, dynamic> toJson() => {
    'id': id,
    'titles': titles,
    'matrix': matrix,
    if (accessTier.isPaid) 'accessTier': accessTier.toJson(),
  };
}

/// `{ko: …, en: …}` without empty or misshapen entries.
Map<String, String> parseTitles(Object? json) => {
  if (json is Map)
    for (final MapEntry(:key, :value) in json.entries)
      if (key is String && value is String && value.isNotEmpty) key: value,
};

/// `#RRGGBB` list; null when shorter than [atLeast] or any entry is not one.
List<Color>? parseHexColors(Object? json, {required int atLeast}) {
  if (json is! List || json.length < atLeast) return null;
  final colors = <Color>[];
  for (final hex in json) {
    if (hex is! String || !RegExp(r'^#[0-9a-fA-F]{6}$').hasMatch(hex)) {
      return null;
    }
    colors.add(Color(0xFF000000 | int.parse(hex.substring(1), radix: 16)));
  }
  return colors;
}

String hexOf(Color color) =>
    '#${(color.toARGB32() & 0xFFFFFF).toRadixString(16).padLeft(6, '0')}';

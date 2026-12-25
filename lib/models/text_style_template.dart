import 'dart:ui' as ui;

import 'package:flutter/material.dart';

/// Whether a style part follows the text color. A part that names its own
/// color without saying keeps that color, as the dashboard shows it.
bool _useAccentFromJson(Map<String, dynamic> json) =>
    json['useAccent'] as bool? ?? json['color'] == null;

/// One outline pass around the glyphs. Width scales with font size.
@immutable
class TextStyleStroke {
  const TextStyleStroke({
    required this.widthFactor,
    this.useAccent = true,
    this.colorArgb,
  });

  /// Stroke width as a fraction of [fontSize].
  final double widthFactor;
  final bool useAccent;
  final int? colorArgb;

  Color resolveColor(Color accent) {
    if (useAccent) return accent;
    return Color(colorArgb ?? 0xFFFFFFFF);
  }

  Map<String, dynamic> toJson() => {
    'widthFactor': widthFactor,
    'useAccent': useAccent,
    if (colorArgb != null) 'color': colorArgb,
  };

  factory TextStyleStroke.fromJson(Map<String, dynamic> json) {
    return TextStyleStroke(
      widthFactor: (json['widthFactor'] as num).toDouble(),
      useAccent: _useAccentFromJson(json),
      colorArgb: (json['color'] as num?)?.toInt(),
    );
  }
}

/// Soft outer glow painted behind the text.
@immutable
class TextStyleGlow {
  const TextStyleGlow({
    required this.blurFactor,
    this.widthFactor = 0.12,
    this.useAccent = true,
    this.colorArgb,
    this.opacity = 0.85,
  });

  final double blurFactor;
  final double widthFactor;
  final bool useAccent;
  final int? colorArgb;
  final double opacity;

  Color resolveColor(Color accent) {
    final base = useAccent ? accent : Color(colorArgb ?? 0xFFFF4D4D);
    return base.withValues(alpha: opacity.clamp(0.0, 1.0));
  }

  Map<String, dynamic> toJson() => {
    'blurFactor': blurFactor,
    'widthFactor': widthFactor,
    'useAccent': useAccent,
    'opacity': opacity,
    if (colorArgb != null) 'color': colorArgb,
  };

  factory TextStyleGlow.fromJson(Map<String, dynamic> json) {
    return TextStyleGlow(
      blurFactor: (json['blurFactor'] as num).toDouble(),
      widthFactor: (json['widthFactor'] as num?)?.toDouble() ?? 0.12,
      useAccent: _useAccentFromJson(json),
      colorArgb: (json['color'] as num?)?.toInt(),
      opacity: (json['opacity'] as num?)?.toDouble() ?? 0.85,
    );
  }
}

/// Hard or soft drop shadow behind the fill.
@immutable
class TextStyleShadow {
  const TextStyleShadow({
    required this.dxFactor,
    required this.dyFactor,
    this.blurFactor = 0,
    this.useAccent = false,
    this.colorArgb = 0xFF000000,
    this.opacity = 0.7,
  });

  final double dxFactor;
  final double dyFactor;
  final double blurFactor;
  final bool useAccent;
  final int? colorArgb;
  final double opacity;

  Color resolveColor(Color accent) {
    final base = useAccent ? accent : Color(colorArgb ?? 0xFF000000);
    return base.withValues(alpha: opacity.clamp(0.0, 1.0));
  }

  Map<String, dynamic> toJson() => {
    'dxFactor': dxFactor,
    'dyFactor': dyFactor,
    'blurFactor': blurFactor,
    'useAccent': useAccent,
    'opacity': opacity,
    if (colorArgb != null) 'color': colorArgb,
  };

  factory TextStyleShadow.fromJson(Map<String, dynamic> json) {
    return TextStyleShadow(
      dxFactor: (json['dxFactor'] as num).toDouble(),
      dyFactor: (json['dyFactor'] as num).toDouble(),
      blurFactor: (json['blurFactor'] as num?)?.toDouble() ?? 0,
      useAccent: json['useAccent'] as bool? ?? false,
      colorArgb: (json['color'] as num?)?.toInt(),
      opacity: (json['opacity'] as num?)?.toDouble() ?? 0.7,
    );
  }
}

/// Per-line rounded background behind the glyphs.
enum TextStyleLineShape {
  /// Soft capsule (Shorts box / banner).
  capsule,

  /// Irregular brush / torn-paper strip (CapCut journal templates).
  brush,
}

@immutable
class TextStyleLineBackground {
  const TextStyleLineBackground({
    this.useAccent = true,
    this.colorArgb,
    this.opacity = 1,
    this.padHFactor = 0.22,
    this.padVFactor = 0.14,
    this.radiusFactor = 0.18,
    this.shape = TextStyleLineShape.capsule,
    this.shadowOpacity = 0,
    this.shadowBlurFactor = 0.12,
    this.opticalOffsetFactor,
    this.underlayAsset,
    this.underlayUrl,
    this.underlayVariants = const [],
    this.grainAsset,
    this.nineSlice,
  });

  final bool useAccent;
  final int? colorArgb;
  final double opacity;
  final double padHFactor;
  final double padVFactor;
  final double radiusFactor;
  final TextStyleLineShape shape;

  /// Soft drop under the strip (journal paper depth).
  final double shadowOpacity;
  final double shadowBlurFactor;

  /// Manual upward text nudge as × fontSize inside the strip.
  /// Null = auto from ascent/descent asymmetry.
  final double? opticalOffsetFactor;

  /// Bundled underlay image (`assets/…` or `text_packs/journal/paper_a.png`).
  /// When set with [shape] brush, paints nine-slice paper instead of procedural.
  final String? underlayAsset;

  /// Remote underlay (absolute or site-relative). Preferred when warmable.
  final String? underlayUrl;

  /// Optional per-line variants (cycle by line index).
  final List<String> underlayVariants;

  /// Optional tiled grain overlay asset/path.
  final String? grainAsset;

  /// Normalized nine-slice insets `{l,t,r,b}` in 0…1 of source size.
  final Map<String, double>? nineSlice;

  bool get hasUnderlayImage {
    final a = underlayAsset?.trim();
    final u = underlayUrl?.trim();
    return (a != null && a.isNotEmpty) ||
        (u != null && u.isNotEmpty) ||
        underlayVariants.isNotEmpty;
  }

  String? underlayKeyForLine(int lineIndex) {
    if (underlayVariants.isNotEmpty) {
      return underlayVariants[lineIndex % underlayVariants.length];
    }
    final u = underlayUrl?.trim();
    if (u != null && u.isNotEmpty) return u;
    final a = underlayAsset?.trim();
    if (a != null && a.isNotEmpty) return a;
    return null;
  }

  Color resolveColor(Color accent) {
    final base = useAccent ? accent : Color(colorArgb ?? 0xFF000000);
    return base.withValues(alpha: opacity.clamp(0.0, 1.0));
  }

  Map<String, dynamic> toJson() => {
    'useAccent': useAccent,
    'opacity': opacity,
    'padHFactor': padHFactor,
    'padVFactor': padVFactor,
    'radiusFactor': radiusFactor,
    'shape': shape.name,
    'shadowOpacity': shadowOpacity,
    'shadowBlurFactor': shadowBlurFactor,
    if (opticalOffsetFactor != null)
      'opticalOffsetFactor': opticalOffsetFactor,
    if (colorArgb != null) 'color': colorArgb,
    if (underlayAsset != null) 'underlayAsset': underlayAsset,
    if (underlayUrl != null) 'underlayUrl': underlayUrl,
    if (underlayVariants.isNotEmpty) 'underlayVariants': underlayVariants,
    if (grainAsset != null) 'grainAsset': grainAsset,
    if (nineSlice != null) 'nineSlice': nineSlice,
  };

  factory TextStyleLineBackground.fromJson(Map<String, dynamic> json) {
    final shapeName = json['shape'] as String?;
    final shape = shapeName == TextStyleLineShape.brush.name
        ? TextStyleLineShape.brush
        : TextStyleLineShape.capsule;
    final variantsRaw = json['underlayVariants'] as List<dynamic>?;
    final nineRaw = json['nineSlice'] as Map<String, dynamic>?;
    return TextStyleLineBackground(
      useAccent: _useAccentFromJson(json),
      colorArgb: (json['color'] as num?)?.toInt(),
      opacity: (json['opacity'] as num?)?.toDouble() ?? 1,
      padHFactor: (json['padHFactor'] as num?)?.toDouble() ?? 0.22,
      padVFactor: (json['padVFactor'] as num?)?.toDouble() ?? 0.14,
      radiusFactor: (json['radiusFactor'] as num?)?.toDouble() ?? 0.18,
      shape: shape,
      shadowOpacity: (json['shadowOpacity'] as num?)?.toDouble() ?? 0,
      shadowBlurFactor: (json['shadowBlurFactor'] as num?)?.toDouble() ?? 0.12,
      opticalOffsetFactor: (json['opticalOffsetFactor'] as num?)?.toDouble(),
      underlayAsset: json['underlayAsset'] as String?,
      underlayUrl: json['underlayUrl'] as String?,
      underlayVariants: variantsRaw
              ?.map((e) => e.toString())
              .where((e) => e.isNotEmpty)
              .toList() ??
          const [],
      grainAsset: json['grainAsset'] as String?,
      nineSlice: nineRaw?.map(
        (k, v) => MapEntry(k, (v as num).toDouble()),
      ),
    );
  }
}

/// Horizontal fill gradient across the glyph block (CapCut pastel effects).
@immutable
class TextStyleFillGradient {
  const TextStyleFillGradient({required this.colorArgb});

  final List<int> colorArgb;

  List<Color> get colors => [
    for (final c in colorArgb) Color(c),
  ];

  /// [defaultAccent] is the template's own text color: with it still in place
  /// the stops paint exactly as designed.
  Shader? createShader(Rect bounds, {Color? accent, Color? defaultAccent}) {
    var painted = colors;
    if (painted.length < 2) return null;
    if (accent != null &&
        defaultAccent != null &&
        accent.withValues(alpha: 1) == defaultAccent.withValues(alpha: 1)) {
      // Only the fade in / out still applies.
      final fade = defaultAccent.a == 0 ? 0.0 : accent.a / defaultAccent.a;
      painted = [
        for (final c in painted)
          c.withValues(alpha: (c.a * fade).clamp(0.0, 1.0)),
      ];
    } else if (accent != null) {
      // Anchor the baked stops on the user color so the color tray recolors
      // pastel-style gradients instead of leaving a fixed palette.
      if (painted.length == 2) {
        painted = [
          Color.lerp(painted[0], accent, 0.35)!,
          accent,
        ];
      } else {
        painted = [
          Color.lerp(painted.first, accent, 0.45)!,
          accent,
          Color.lerp(painted.last, accent, 0.45)!,
        ];
      }
    }
    // Flutter requires colorStops whenever colors.length != 2.
    final stops = painted.length == 2
        ? null
        : <double>[
            for (var i = 0; i < painted.length; i++)
              i / (painted.length - 1),
          ];
    final from = bounds.centerLeft;
    final to = bounds.width <= 0.5
        ? from + const Offset(1, 0)
        : bounds.centerRight;
    return ui.Gradient.linear(from, to, painted, stops);
  }

  Map<String, dynamic> toJson() => {
    'colors': colorArgb,
  };

  factory TextStyleFillGradient.fromJson(Map<String, dynamic> json) {
    final raw = json['colors'] as List<dynamic>? ?? const [];
    return TextStyleFillGradient(
      colorArgb: [for (final c in raw) (c as num).toInt()],
    );
  }
}

/// Declarative Word Art look. Stored as JSON so packs can ship later.
@immutable
class TextStyleTemplate {
  const TextStyleTemplate({
    required this.id,
    required this.label,
    this.fillUseAccent = true,
    this.fillArgb,
    this.highlightArgb,
    this.fillContrastOnAccent = false,
    this.fillGradient,
    this.strokes = const [],
    this.glow,
    this.shadow,
    this.lineBackground,
    this.preferredFontId,
    this.mirrorReflection = false,
    this.mirrorGapFactor = 0.18,
  });

  final String id;

  /// Short UI label (English). Localized titles can map from [id] later.
  final String label;
  final bool fillUseAccent;
  final int? fillArgb;

  /// Karaoke: color of the words already sung (null = the text color).
  final int? highlightArgb;

  /// When true, fill is black/white based on accent luminance.
  final bool fillContrastOnAccent;

  /// Optional left→right fill gradient (overrides solid fill when present).
  final TextStyleFillGradient? fillGradient;

  final List<TextStyleStroke> strokes;
  final TextStyleGlow? glow;
  final TextStyleShadow? shadow;
  final TextStyleLineBackground? lineBackground;

  /// Optional [OverlayFonts] id applied when the user picks this template.
  final String? preferredFontId;

  /// Paint a faded vertical flip of the glyphs below the baseline (Mirror Text).
  final bool mirrorReflection;

  /// Gap between baseline and mirrored copy as × fontSize.
  final double mirrorGapFactor;

  /// Text color a fresh overlay starts with; null when the look follows
  /// whatever color the text already has.
  Color? get defaultAccent {
    if (fillUseAccent) return null;
    final fill = fillArgb;
    if (fill != null) return Color(fill);
    final stops = fillGradient?.colorArgb ?? const [];
    return stops.isEmpty ? null : Color(stops[stops.length ~/ 2]);
  }

  /// Karaoke: the words still to be sung.
  Color unsungFill(Color accent) => highlightArgb != null && fillArgb != null
      ? Color(fillArgb!)
      : resolveFill(accent);

  /// Karaoke: the sung part. The template's own highlight color, until the
  /// user picks a text color.
  Color sungFill(Color accent) => highlightArgb != null &&
          accent.withValues(alpha: 1) == defaultAccent?.withValues(alpha: 1)
      ? Color(highlightArgb!).withValues(alpha: accent.a)
      : accent;

  Color resolveFill(Color accent) {
    if (fillContrastOnAccent) {
      return accent.computeLuminance() > 0.55 ? Colors.black : Colors.white;
    }
    // Overlay accent is the user-facing color (style tray / basic toolbar).
    // Pack defaults are seeded into overlay.color when the pack is applied.
    return accent;
  }

  Map<String, dynamic> toJson() => {
    'id': id,
    'label': label,
    'fillUseAccent': fillUseAccent,
    'fillContrastOnAccent': fillContrastOnAccent,
    if (fillArgb != null) 'fillColor': fillArgb,
    if (highlightArgb != null) 'highlightColor': highlightArgb,
    if (fillGradient != null) 'fillGradient': fillGradient!.toJson(),
    'strokes': strokes.map((s) => s.toJson()).toList(),
    if (glow != null) 'glow': glow!.toJson(),
    if (shadow != null) 'shadow': shadow!.toJson(),
    if (lineBackground != null) 'lineBackground': lineBackground!.toJson(),
    if (preferredFontId != null) 'preferredFontId': preferredFontId,
    if (mirrorReflection) 'mirrorReflection': true,
    if (mirrorReflection && mirrorGapFactor != 0.18)
      'mirrorGapFactor': mirrorGapFactor,
  };

  factory TextStyleTemplate.fromJson(Map<String, dynamic> json) {
    return TextStyleTemplate(
      id: json['id'] as String,
      label: json['label'] as String? ?? json['id'] as String,
      fillUseAccent: json['fillUseAccent'] as bool? ?? true,
      fillArgb: (json['fillColor'] as num?)?.toInt(),
      highlightArgb: (json['highlightColor'] as num?)?.toInt(),
      fillContrastOnAccent: json['fillContrastOnAccent'] as bool? ?? false,
      fillGradient: json['fillGradient'] == null
          ? null
          : TextStyleFillGradient.fromJson(
              json['fillGradient'] as Map<String, dynamic>,
            ),
      strokes: (json['strokes'] as List<dynamic>? ?? const [])
          .map((e) => TextStyleStroke.fromJson(e as Map<String, dynamic>))
          .toList(),
      glow: json['glow'] == null
          ? null
          : TextStyleGlow.fromJson(json['glow'] as Map<String, dynamic>),
      shadow: json['shadow'] == null
          ? null
          : TextStyleShadow.fromJson(json['shadow'] as Map<String, dynamic>),
      lineBackground: json['lineBackground'] == null
          ? null
          : TextStyleLineBackground.fromJson(
              json['lineBackground'] as Map<String, dynamic>,
            ),
      preferredFontId: json['preferredFontId'] as String?,
      mirrorReflection: json['mirrorReflection'] as bool? ?? false,
      mirrorGapFactor:
          (json['mirrorGapFactor'] as num?)?.toDouble() ?? 0.18,
    );
  }
}

/// Built-in Word Art presets shipped with the app.
class TextStyleTemplateCatalog {
  TextStyleTemplateCatalog._();

  /// Used by the Shorts A-button cycle — not listed in the Templates grid.
  static const classic = TextStyleTemplate(
    id: 'classic',
    label: 'Classic',
    fillUseAccent: true,
    shadow: TextStyleShadow(
      dxFactor: 0,
      dyFactor: 0.04,
      blurFactor: 0.12,
      colorArgb: 0xFF000000,
      opacity: 0.55,
    ),
  );

  static const outline = TextStyleTemplate(
    id: 'outline',
    label: 'Outline',
    fillContrastOnAccent: true,
    strokes: [
      TextStyleStroke(widthFactor: 0.1, useAccent: true),
    ],
  );

  static const banner = TextStyleTemplate(
    id: 'banner',
    label: 'Banner',
    fillContrastOnAccent: true,
    lineBackground: TextStyleLineBackground(
      useAccent: true,
      opacity: 1,
      padHFactor: 0.28,
      padVFactor: 0.16,
      radiusFactor: 0.2,
    ),
  );

  static const dimBanner = TextStyleTemplate(
    id: 'dim_banner',
    label: 'Dim',
    fillArgb: 0xFFFFFFFF,
    fillUseAccent: false,
    lineBackground: TextStyleLineBackground(
      useAccent: false,
      colorArgb: 0xFF000000,
      opacity: 0.55,
      padHFactor: 0.28,
      padVFactor: 0.16,
      radiusFactor: 0.2,
    ),
  );

  /// Studio templates come from [TextTemplatePackService] (remote catalog).
  /// This list stays empty so Word Art is not hard-coded into the app binary.
  static const List<TextStyleTemplate> all = [];

  static TextStyleTemplate? byId(String? id) {
    if (id == null || id.isEmpty) return null;
    const extras = [classic, outline, banner, dimBanner];
    for (final template in extras) {
      if (template.id == id) return template;
    }
    return null;
  }
}

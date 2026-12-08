import 'dart:ui' as ui;

import 'package:flutter/foundation.dart';
import 'package:flutter/painting.dart';

/// Where a face's letter bodies actually sit, measured from rendered pixels.
///
/// Font ascent / descent say nothing about the ink: many Korean faces carry
/// a tall ascent or a deep descent, so a background sized from them leaves a
/// thin margin on one side and a thick one on the other, and which side
/// changes from font to font. [top] / [bottom] are the ink of Hangul and
/// capitals above / below the baseline, in em.
@immutable
class OverlayInk {
  const OverlayInk({required this.top, required this.bottom});

  final double top;
  final double bottom;

  OverlayInk union(OverlayInk other) => OverlayInk(
    top: top > other.top ? top : other.top,
    bottom: bottom > other.bottom ? bottom : other.bottom,
  );
}

/// Hangul and Latin bodies of one face. Their heights differ a lot in some
/// faces (Gaegu's capitals tower over its Hangul), so the text decides.
@immutable
class OverlayFaceInk {
  const OverlayFaceInk({required this.hangul, required this.latin});

  final OverlayInk? hangul;
  final OverlayInk? latin;

  static final _hangul = RegExp(r'[\u1100-\u11FF\u3130-\u318F\uAC00-\uD7AF]');
  static final _latinOrDigit = RegExp(r'[A-Za-z0-9]');

  /// Ink for [text]: the scripts it uses, or Hangul when it has neither.
  OverlayInk? forText(String text) {
    final h = _hangul.hasMatch(text) ? hangul : null;
    final l = _latinOrDigit.hasMatch(text) ? latin : null;
    if (h != null && l != null) return h.union(l);
    return h ?? l ?? hangul ?? latin;
  }
}

class OverlayInkMetrics {
  OverlayInkMetrics._();

  /// Bumps when a measurement lands (or fonts change), so painters redraw.
  static final ValueNotifier<int> revision = ValueNotifier(0);

  static final Map<String, OverlayFaceInk> _byFace = {};
  static final Map<String, Future<void>> _pending = {};
  static bool _watchingFonts = false;

  // Letter bodies without descenders or accents: what a box should frame.
  static const _hangulSample = '가나다';
  static const _latinSample = 'HEk0';
  static const _probeSize = 100.0;
  static const _pad = 24.0;

  static String _key(TextStyle style) =>
      '${style.fontFamily}|${style.fontWeight?.value}';

  /// Cached ink of [style]'s face, or null while it is being measured.
  static OverlayFaceInk? of(TextStyle style) {
    final key = _key(style);
    final hit = _byFace[key];
    if (hit == null) ensure(style);
    return hit;
  }

  /// Measures [style]'s face once (export awaits this before painting).
  static Future<void> ensure(TextStyle style) {
    _watchFonts();
    final key = _key(style);
    if (_byFace.containsKey(key)) return Future.value();
    return _pending[key] ??= _measure(
      key,
      style,
    ).whenComplete(() => _pending.remove(key));
  }

  static void _watchFonts() {
    if (_watchingFonts) return;
    _watchingFonts = true;
    // A face that finishes loading after it was measured with a fallback
    // face must be measured again.
    PaintingBinding.instance.systemFonts.addListener(() {
      _byFace.clear();
      revision.value++;
    });
  }

  static Future<void> _measure(String key, TextStyle style) async {
    try {
      final hangul = await _measureSample(style, _hangulSample);
      final latin = await _measureSample(style, _latinSample);
      if (hangul == null && latin == null) return;
      _byFace[key] = OverlayFaceInk(hangul: hangul, latin: latin);
      revision.value++;
    } catch (e) {
      debugPrint('OverlayInkMetrics: measure $key failed: $e');
    }
  }

  static Future<OverlayInk?> _measureSample(
    TextStyle style,
    String sample,
  ) async {
    final painter = TextPainter(
      text: TextSpan(
        text: sample,
        style: TextStyle(
          fontFamily: style.fontFamily,
          fontFamilyFallback: style.fontFamilyFallback,
          fontWeight: style.fontWeight,
          fontSize: _probeSize,
          color: const Color(0xFFFFFFFF),
        ),
      ),
      textDirection: TextDirection.ltr,
      textScaler: TextScaler.noScaling,
    )..layout();
    try {
      final lines = painter.computeLineMetrics();
      if (lines.isEmpty) return null;
      final baseline = _pad + lines.first.baseline;
      final width = (painter.width + _pad * 2).ceil();
      final height = (painter.height + _pad * 2).ceil();
      final recorder = ui.PictureRecorder();
      painter.paint(Canvas(recorder), const Offset(_pad, _pad));
      final picture = recorder.endRecording();
      final image = await picture.toImage(width, height);
      picture.dispose();
      final data = await image.toByteData(format: ui.ImageByteFormat.rawRgba);
      image.dispose();
      if (data == null) return null;
      int? first;
      int? last;
      for (var y = 0; y < height; y++) {
        final row = y * width * 4;
        for (var x = 0; x < width; x++) {
          if (data.getUint8(row + x * 4 + 3) > 64) {
            first ??= y;
            last = y;
            break;
          }
        }
      }
      if (first == null || last == null) return null;
      return OverlayInk(
        top: (baseline - first) / _probeSize,
        bottom: (last + 1 - baseline) / _probeSize,
      );
    } finally {
      painter.dispose();
    }
  }
}

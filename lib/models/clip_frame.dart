import 'dart:ui';

import 'package:flutter/foundation.dart';

/// How a clip's picture is turned and which part of it shows.
///
/// [crop] is in the turned picture, 0–1 from its top left corner, so what the
/// crop page shows is what is stored.
@immutable
class ClipFrame {
  const ClipFrame({this.quarterTurns = 0, this.crop = whole})
    : assert(quarterTurns >= 0 && quarterTurns < 4);

  /// The picture as it was recorded.
  static const none = ClipFrame();

  static const whole = Rect.fromLTWH(0, 0, 1, 1);

  /// Clockwise turns of 90°.
  final int quarterTurns;
  final Rect crop;

  bool get isNone => this == none;

  bool get _sideways => quarterTurns.isOdd;

  /// Width / height of the turned, uncropped picture.
  double turnedAspect(double sourceAspect) =>
      _sideways ? 1 / sourceAspect : sourceAspect;

  /// Pixels left of a [width] × [height] picture.
  ({int width, int height}) sizeOf(int width, int height) {
    if (isNone) return (width: width, height: height);
    final w = _sideways ? height : width;
    final h = _sideways ? width : height;
    int part(int whole, double share) =>
        (whole * share).round().clamp(1, whole);
    return (width: part(w, crop.width), height: part(h, crop.height));
  }

  /// One more turn; the same part of the picture stays chosen.
  ClipFrame turned() => ClipFrame(
    quarterTurns: (quarterTurns + 1) % 4,
    crop: Rect.fromLTRB(1 - crop.bottom, crop.left, 1 - crop.top, crop.right),
  );

  ClipFrame withCrop(Rect crop) =>
      ClipFrame(quarterTurns: quarterTurns, crop: crop);

  /// Project file and native renderers read the same shape.
  Map<String, Object> toJson() => {
    'turns': quarterTurns,
    'left': crop.left,
    'top': crop.top,
    'width': crop.width,
    'height': crop.height,
  };

  /// [none] when absent or unusable (older projects have no frame).
  factory ClipFrame.fromJson(Object? raw) {
    if (raw is! Map) return none;
    double? number(String key) => switch (raw[key]) {
      final num value when value.isFinite => value.toDouble(),
      _ => null,
    };
    final turns = raw['turns'];
    final left = number('left');
    final top = number('top');
    final width = number('width');
    final height = number('height');
    if (turns is! int || turns < 0 || turns > 3) return none;
    if (left == null || top == null || width == null || height == null) {
      return none;
    }
    final crop = Rect.fromLTWH(left, top, width, height).intersect(whole);
    if (crop.width <= 0 || crop.height <= 0) return none;
    return ClipFrame(quarterTurns: turns, crop: crop);
  }

  @override
  bool operator ==(Object other) =>
      other is ClipFrame &&
      other.quarterTurns == quarterTurns &&
      other.crop == crop;

  @override
  int get hashCode => Object.hash(quarterTurns, crop);
}

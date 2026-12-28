import 'dart:math' as math;
import 'dart:ui';

import 'package:aveditor/models/clip_frame.dart';

/// Crop rectangles, 0–1 of the picture. A ratio here is width / height in
/// those units: pixel ratio divided by the picture's own.

/// Shortest side a crop may have.
const minCropSide = 0.1;

/// Largest rectangle of [ratio] around the middle of [crop].
Rect cropForRatio(Rect crop, double ratio) {
  final width = math.min(1.0, ratio);
  return moveCrop(
    Rect.fromCenter(center: crop.center, width: width, height: width / ratio),
    Offset.zero,
  );
}

/// [crop] moved by [by], kept inside the picture.
Rect moveCrop(Rect crop, Offset by) => Rect.fromLTWH(
  (crop.left + by.dx).clamp(0.0, 1 - crop.width),
  (crop.top + by.dy).clamp(0.0, 1 - crop.height),
  crop.width,
  crop.height,
);

/// [crop] with one corner dragged by [by]; the opposite corner stays. With a
/// [ratio] the shape is kept and the longer way of the drag counts.
Rect resizeCrop(
  Rect crop,
  Offset by, {
  required bool left,
  required bool top,
  double? ratio,
}) {
  final fixedX = left ? crop.right : crop.left;
  final fixedY = top ? crop.bottom : crop.top;
  final roomX = left ? fixedX : 1 - fixedX;
  final roomY = top ? fixedY : 1 - fixedY;
  var width = crop.width + (left ? -by.dx : by.dx);
  var height = crop.height + (top ? -by.dy : by.dy);
  if (ratio == null) {
    width = width.clamp(math.min(minCropSide, roomX), roomX);
    height = height.clamp(math.min(minCropSide, roomY), roomY);
  } else {
    final most = math.min(roomX, roomY * ratio);
    final least = math.min(math.max(minCropSide, minCropSide * ratio), most);
    width = math.max(width, height * ratio).clamp(least, most);
    height = width / ratio;
  }
  return Rect.fromLTWH(
    left ? fixedX - width : fixedX,
    top ? fixedY - height : fixedY,
    width,
    height,
  ).intersect(ClipFrame.whole);
}

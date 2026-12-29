import 'package:aveditor/theme/app_theme.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';

/// Lines on a video strip where it is split.
class SplitPointsPainter extends CustomPainter {
  const SplitPointsPainter(this.points);

  /// Parts of the width, 0–1.
  final List<double> points;

  @override
  void paint(Canvas canvas, Size size) {
    final line = Paint()
      ..color = AppTheme.accent
      ..strokeWidth = 3
      ..strokeCap = StrokeCap.round;
    for (final at in points) {
      final x = size.width * at;
      canvas.drawLine(Offset(x, 2), Offset(x, size.height - 2), line);
    }
  }

  @override
  bool shouldRepaint(SplitPointsPainter old) => !listEquals(old.points, points);
}

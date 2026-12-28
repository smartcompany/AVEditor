import 'package:flutter/material.dart';

/// Look of the trim bars: a strip with the picked range in a yellow frame, a
/// grip at each end, the rest dimmed, and a playhead. Positions are parts of
/// the strip's width (0..1); the strip starts [handleWidth] from the left.
class TrimRangeFrame extends StatelessWidget {
  const TrimRangeFrame({
    super.key,
    required this.strip,
    required this.start,
    required this.end,
    required this.playhead,
    this.removes = false,
  });

  final Widget strip;
  final double start;
  final double end;
  final double playhead;

  /// The picked range is what goes: it is dimmed instead of the rest.
  final bool removes;

  static const handleWidth = 18.0;
  static const _color = Color(0xFFFFC400);

  /// Width the strip gets inside a bar [width] wide.
  static double stripWidth(double width) =>
      (width - handleWidth * 2).clamp(1.0, double.infinity);

  /// How far from the middle of a grip a finger still takes it.
  static const _reach = handleWidth * 2;

  /// The end a finger at [x] on the strip takes hold of: true the start, false
  /// the end, null neither. [startX] and [endX] are the range on the strip;
  /// the grips are just outside it. The nearer one wins.
  static bool? gripAt(
    double x, {
    required double startX,
    required double endX,
  }) {
    final toStart = (x - (startX - handleWidth / 2)).abs();
    final toEnd = (x - (endX + handleWidth / 2)).abs();
    if (toStart > _reach && toEnd > _reach) return null;
    return toStart <= toEnd;
  }

  @override
  Widget build(BuildContext context) {
    const hw = handleWidth;
    return LayoutBuilder(
      builder: (context, constraints) {
        final width = stripWidth(constraints.maxWidth);
        final startX = width * start;
        final endX = width * end;
        return Stack(
          clipBehavior: Clip.none,
          children: [
            Positioned(
              left: hw,
              width: width,
              top: 4,
              bottom: 4,
              child: ClipRRect(
                borderRadius: BorderRadius.circular(4),
                child: strip,
              ),
            ),
            // Dim what is left out.
            for (final (from, to) in [
              if (removes)
                (startX, endX)
              else ...[
                (0.0, startX),
                (endX, width),
              ],
            ])
              Positioned(
                left: hw + from,
                width: to - from,
                top: 4,
                bottom: 4,
                child: const ColoredBox(color: Colors.black54),
              ),
            // Yellow frame with a grip at each end.
            Positioned(
              left: startX,
              width: endX - startX + hw * 2,
              top: 0,
              bottom: 0,
              child: IgnorePointer(
                child: Container(
                  decoration: BoxDecoration(
                    border: const Border.symmetric(
                      horizontal: BorderSide(color: _color, width: 4),
                    ),
                    borderRadius: BorderRadius.circular(6),
                  ),
                  child: Row(
                    children: [
                      _grip(left: true),
                      const Spacer(),
                      _grip(left: false),
                    ],
                  ),
                ),
              ),
            ),
            // Playhead.
            Positioned(
              left: hw + width * playhead - 1.5,
              top: 0,
              bottom: 0,
              width: 3,
              child: IgnorePointer(
                child: DecoratedBox(
                  decoration: BoxDecoration(
                    color: Colors.white,
                    borderRadius: BorderRadius.circular(2),
                    boxShadow: const [
                      BoxShadow(color: Colors.black45, blurRadius: 2),
                    ],
                  ),
                ),
              ),
            ),
          ],
        );
      },
    );
  }

  Widget _grip({required bool left}) {
    return Container(
      width: handleWidth,
      decoration: BoxDecoration(
        color: _color,
        borderRadius: BorderRadius.horizontal(
          left: left ? const Radius.circular(6) : Radius.zero,
          right: left ? Radius.zero : const Radius.circular(6),
        ),
      ),
      child: Icon(
        left ? Icons.chevron_left_rounded : Icons.chevron_right_rounded,
        color: Colors.black87,
        size: 18,
      ),
    );
  }
}

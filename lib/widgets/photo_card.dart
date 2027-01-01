import 'package:flutter/material.dart';

/// A picture as a small print lying on the page: rounded, turned a little,
/// with a shadow.
class PhotoCard extends StatelessWidget {
  const PhotoCard({
    super.key,
    required this.width,
    required this.height,
    this.turn = 0,
    this.radius = 14,
    required this.child,
  });

  final double width;
  final double height;

  /// Radians.
  final double turn;
  final double radius;
  final Widget child;

  @override
  Widget build(BuildContext context) {
    final corners = BorderRadius.circular(radius);
    return Transform.rotate(
      angle: turn,
      child: Container(
        width: width,
        height: height,
        decoration: BoxDecoration(
          borderRadius: corners,
          boxShadow: const [
            BoxShadow(
              color: Color(0x47000000),
              blurRadius: 14,
              offset: Offset(0, 6),
            ),
          ],
        ),
        child: ClipRRect(borderRadius: corners, child: child),
      ),
    );
  }
}

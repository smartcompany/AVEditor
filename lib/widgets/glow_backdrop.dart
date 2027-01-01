import 'package:aveditor/theme/app_theme.dart';
import 'package:flutter/material.dart';

/// Colours that run out into the app's background at the bottom.
class GlowBackdrop extends StatelessWidget {
  const GlowBackdrop({
    super.key,
    required this.colors,
    this.fadeFrom = 0.55,
    this.child,
  });

  final List<Color> colors;

  /// Share of the height from which the colours go.
  final double fadeFrom;
  final Widget? child;

  @override
  Widget build(BuildContext context) => DecoratedBox(
    decoration: BoxDecoration(
      gradient: LinearGradient(
        begin: Alignment.topLeft,
        end: Alignment.bottomRight,
        colors: colors,
      ),
    ),
    child: DecoratedBox(
      decoration: BoxDecoration(
        gradient: LinearGradient(
          begin: Alignment.topCenter,
          end: Alignment.bottomCenter,
          stops: [fadeFrom, 1],
          colors: [
            AppTheme.background.withValues(alpha: 0),
            AppTheme.background,
          ],
        ),
      ),
      child: child,
    ),
  );
}

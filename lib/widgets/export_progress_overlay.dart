import 'dart:math' as math;

import 'package:aveditor/l10n/app_localizations.dart';
import 'package:aveditor/theme/app_theme.dart';
import 'package:aveditor/utils/export_eta.dart';
import 'package:aveditor/widgets/background_work_hint.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';

/// How far a running export is.
@immutable
class ExportStatus {
  const ExportStatus({required this.progress, this.minutesLeft});

  /// 0–1.
  final double progress;

  /// Whole minutes left, 1 meaning a minute or less; null while unknown.
  final int? minutesLeft;

  /// One decimal, so a long export is seen moving. Never "100.0" early.
  String get percentText => progress >= 1
      ? '100'
      : ((progress * 1000).floor() / 10).toStringAsFixed(1);

  @override
  bool operator ==(Object other) =>
      other is ExportStatus &&
      other.progress == progress &&
      other.minutesLeft == minutesLeft;

  @override
  int get hashCode => Object.hash(progress, minutesLeft);
}

/// Rising fill, percent and time left over the video preview.
class ExportPreviewProgress extends StatelessWidget {
  const ExportPreviewProgress({super.key, required this.status});

  final ValueListenable<ExportStatus> status;

  static const _shadows = [Shadow(blurRadius: 18, color: Colors.black54)];

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    return ValueListenableBuilder(
      valueListenable: status,
      builder: (context, value, _) {
        final minutes = value.minutesLeft;
        return Stack(
          fit: StackFit.expand,
          children: [
            ColoredBox(color: Colors.black.withValues(alpha: 0.35)),
            Align(
              alignment: Alignment.bottomCenter,
              child: FractionallySizedBox(
                widthFactor: 1,
                heightFactor: value.progress.clamp(0.02, 1.0),
                child: ColoredBox(
                  color: AppTheme.accent.withValues(alpha: 0.4),
                ),
              ),
            ),
            Center(
              child: FittedBox(
                fit: BoxFit.scaleDown,
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Text(
                      '${value.percentText}%',
                      style: const TextStyle(
                        fontSize: 48,
                        fontWeight: FontWeight.w700,
                        letterSpacing: -1.2,
                        color: Colors.white,
                        shadows: _shadows,
                        // Digits keep their place while they change.
                        fontFeatures: [FontFeature.tabularFigures()],
                      ),
                    ),
                    if (minutes != null && value.progress < 1)
                      Text(
                        exportTimeLeft(l10n, minutes),
                        style: AppType.headline.copyWith(
                          color: Colors.white,
                          shadows: _shadows,
                        ),
                      ),
                  ],
                ),
              ),
            ),
          ],
        );
      },
    );
  }
}

/// Dimmed timeline dock while the editor exports: snipping scissors, label,
/// a bar and what may stop the export.
class ExportDockOverlay extends StatefulWidget {
  const ExportDockOverlay({super.key, required this.status});

  final ValueListenable<ExportStatus> status;

  @override
  State<ExportDockOverlay> createState() => _ExportDockOverlayState();
}

class _ExportDockOverlayState extends State<ExportDockOverlay>
    with SingleTickerProviderStateMixin {
  late final AnimationController _motion = AnimationController(
    vsync: this,
    duration: const Duration(milliseconds: 1100),
  )..repeat();

  @override
  void dispose() {
    _motion.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    return AbsorbPointer(
      child: ColoredBox(
        color: AppTheme.background.withValues(alpha: 0.86),
        child: LayoutBuilder(
          builder: (context, constraints) {
            // Full-video collapse leaves only a few pixels of dock.
            if (constraints.maxHeight < 24) return const SizedBox.expand();
            final showLabel = constraints.maxHeight >= 110;
            final showMascot = constraints.maxHeight >= 210;
            final barWidth = math.min(220.0, constraints.maxWidth * 0.6);
            return Center(
              // Large text shrinks to the dock instead of overflowing it.
              child: FittedBox(
                fit: BoxFit.scaleDown,
                child: SizedBox(
                  width: math.min(320, constraints.maxWidth - AppSpace.l * 2),
                  child: Column(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      if (showMascot) ...[
                        RepaintBoundary(child: _mascot()),
                        const SizedBox(height: AppSpace.s),
                      ],
                      if (showLabel) ...[
                        Text(
                          l10n.exporting,
                          textAlign: TextAlign.center,
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: AppType.headline,
                        ),
                        const SizedBox(height: AppSpace.l),
                      ],
                      SizedBox(
                        width: barWidth,
                        child: ValueListenableBuilder(
                          valueListenable: widget.status,
                          builder: (context, value, _) =>
                              LinearProgressIndicator(
                                value: value.progress,
                                minHeight: 4,
                                borderRadius: BorderRadius.circular(
                                  AppRadius.pill,
                                ),
                              ),
                        ),
                      ),
                      if (showLabel) ...[
                        const SizedBox(height: AppSpace.m),
                        const BackgroundWorkHint(),
                      ],
                    ],
                  ),
                ),
              ),
            );
          },
        ),
      ),
    );
  }

  Widget _mascot() {
    return AnimatedBuilder(
      animation: _motion,
      builder: (context, _) {
        final t = _motion.value;
        return Transform.translate(
          offset: Offset(0, math.sin(t * math.pi * 2) * 5),
          child: Transform.rotate(
            angle: math.sin(t * math.pi * 4) * 0.18,
            child: CustomPaint(
              size: const Size.square(72),
              painter: _ScissorsMascotPainter(phase: t),
            ),
          ),
        );
      },
    );
  }
}

/// Little scissors character snipping while the export runs.
class _ScissorsMascotPainter extends CustomPainter {
  _ScissorsMascotPainter({required this.phase});

  final double phase;

  static const _bladeGradient = LinearGradient(
    colors: [Colors.white, AppTheme.accent],
  );

  @override
  void paint(Canvas canvas, Size size) {
    final cx = size.width / 2;
    final cy = size.height / 2 + 4;
    final open = 0.35 + math.sin(phase * math.pi * 2) * 0.22;

    final blade = Paint()
      ..shader = _bladeGradient.createShader(
        Rect.fromLTWH(0, 0, size.width, size.height),
      );
    final grip = Paint()..color = const Color(0xFFFF8A3D);
    final rivet = Paint()..color = Colors.white;
    final spark = Paint()..color = Colors.white.withValues(alpha: 0.9);

    void bladePath(double angle, {required bool mirror}) {
      canvas.save();
      canvas.translate(cx, cy);
      canvas.rotate(angle);
      final path = Path()
        ..moveTo(0, 0)
        ..quadraticBezierTo(18, mirror ? -10 : 10, 34, mirror ? -4 : 4)
        ..quadraticBezierTo(22, mirror ? -2 : 2, 8, 0)
        ..close();
      canvas.drawPath(path, blade);
      canvas.drawCircle(Offset(-10, mirror ? -8 : 8), 7, grip);
      canvas.drawCircle(
        Offset(-10, mirror ? -8 : 8),
        3.2,
        Paint()..color = const Color(0xFF0B0610),
      );
      canvas.restore();
    }

    bladePath(-open, mirror: false);
    bladePath(open, mirror: true);
    canvas.drawCircle(Offset(cx, cy), 4.5, rivet);

    // Tiny sparkles near the tips.
    final sparkY = cy - 22 - math.sin(phase * math.pi * 2) * 4;
    canvas.drawCircle(Offset(cx + 26, sparkY), 2.2, spark);
    canvas.drawCircle(Offset(cx - 22, sparkY + 8), 1.6, spark);
  }

  @override
  bool shouldRepaint(covariant _ScissorsMascotPainter oldDelegate) {
    return oldDelegate.phase != phase;
  }
}

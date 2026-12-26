import 'package:aveditor/models/clip_segment.dart';
import 'package:aveditor/theme/app_theme.dart';
import 'package:flutter/material.dart';

/// `2x`, `1.5x` — the same in every language.
String clipSpeedLabel(double speed) {
  final whole = speed == speed.roundToDouble();
  return '${whole ? speed.toStringAsFixed(0) : speed}x';
}

/// Speed choices for the selected clip, drawn over the bottom of the video.
/// A tap applies immediately.
class ClipSpeedBar extends StatelessWidget {
  const ClipSpeedBar({
    super.key,
    required this.selected,
    required this.isAvailable,
    required this.onSelected,
    required this.onClose,
  });

  final double selected;

  /// False for speeds that would leave the clip too short.
  final bool Function(double speed) isAvailable;
  final ValueChanged<double> onSelected;
  final VoidCallback onClose;

  @override
  Widget build(BuildContext context) {
    return Material(
      color: AppTheme.background.withValues(alpha: 0.88),
      child: Padding(
        padding: const EdgeInsets.fromLTRB(8, 6, 0, 6),
        child: Row(
          children: [
            for (final speed in kClipSpeeds)
              Expanded(
                child: _SpeedChip(
                  key: ValueKey('clip-speed-${clipSpeedLabel(speed)}'),
                  label: clipSpeedLabel(speed),
                  selected: speed == selected,
                  onTap: isAvailable(speed) ? () => onSelected(speed) : null,
                ),
              ),
            IconButton(
              key: const ValueKey('clip-speed-close'),
              onPressed: onClose,
              icon: const Icon(Icons.close),
              color: AppTheme.ink,
              tooltip: MaterialLocalizations.of(context).closeButtonTooltip,
            ),
          ],
        ),
      ),
    );
  }
}

class _SpeedChip extends StatelessWidget {
  const _SpeedChip({
    super.key,
    required this.label,
    required this.selected,
    required this.onTap,
  });

  final String label;
  final bool selected;
  final VoidCallback? onTap;

  @override
  Widget build(BuildContext context) {
    final color = selected
        ? AppTheme.background
        : onTap == null
        ? AppTheme.muted.withValues(alpha: 0.4)
        : AppTheme.ink;
    return Semantics(
      button: true,
      selected: selected,
      child: InkWell(
        onTap: onTap,
        borderRadius: BorderRadius.circular(AppRadius.m),
        child: Container(
          height: 40,
          margin: const EdgeInsets.symmetric(horizontal: 3),
          alignment: Alignment.center,
          decoration: BoxDecoration(
            color: selected ? AppTheme.ink : AppTheme.surfaceElevated,
            borderRadius: BorderRadius.circular(AppRadius.m),
          ),
          child: Text(
            label,
            style: AppType.caption.copyWith(
              color: color,
              fontWeight: FontWeight.w700,
            ),
          ),
        ),
      ),
    );
  }
}

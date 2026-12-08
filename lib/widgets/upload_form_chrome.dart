import 'package:aveditor/theme/app_theme.dart';
import 'package:flutter/material.dart';
import 'package:google_fonts/google_fonts.dart';

/// Shared chrome for YouTube / TikTok upload screens — matches [AppTheme].
abstract final class UploadFormChrome {
  static InputDecoration fieldDecoration({
    required String label,
    String? hint,
  }) {
    return InputDecoration(
      labelText: label,
      hintText: hint,
      filled: true,
      fillColor: AppTheme.surfaceElevated,
      labelStyle: GoogleFonts.dmSans(color: AppTheme.muted, fontSize: 13),
      hintStyle: GoogleFonts.dmSans(
        color: AppTheme.muted.withValues(alpha: 0.7),
        fontSize: 14,
      ),
      contentPadding: const EdgeInsets.symmetric(horizontal: 14, vertical: 14),
      border: OutlineInputBorder(
        borderRadius: BorderRadius.circular(12),
        borderSide: BorderSide(color: AppTheme.muted.withValues(alpha: 0.22)),
      ),
      enabledBorder: OutlineInputBorder(
        borderRadius: BorderRadius.circular(12),
        borderSide: BorderSide(color: AppTheme.muted.withValues(alpha: 0.22)),
      ),
      focusedBorder: OutlineInputBorder(
        borderRadius: BorderRadius.circular(12),
        borderSide: const BorderSide(color: AppTheme.accent, width: 1.4),
      ),
    );
  }
}

class UploadAmbientScaffold extends StatelessWidget {
  const UploadAmbientScaffold({
    super.key,
    required this.title,
    required this.body,
    this.actions,
    this.automaticallyImplyLeading = true,
    this.bottom,
  });

  final String title;
  final Widget body;
  final List<Widget>? actions;
  final bool automaticallyImplyLeading;
  final Widget? bottom;

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: AppTheme.background,
      appBar: AppBar(
        backgroundColor: Colors.transparent,
        automaticallyImplyLeading: automaticallyImplyLeading,
        title: Text(
          title,
          style: GoogleFonts.spaceGrotesk(
            fontSize: 17,
            fontWeight: FontWeight.w600,
            color: AppTheme.ink,
          ),
        ),
        actions: actions,
      ),
      body: DecoratedBox(
        decoration: AppTheme.ambientBackgroundDecoration(),
        // Edge-to-edge: keep the last list item (upload button) and the
        // keyboard bar clear of the system navigation bar.
        child: SafeArea(
          top: false,
          child: Column(
            children: [
              Expanded(child: body),
              ?bottom,
            ],
          ),
        ),
      ),
    );
  }
}

class UploadSectionLabel extends StatelessWidget {
  const UploadSectionLabel(this.text, {super.key, this.help});

  final String text;
  final String? help;

  @override
  Widget build(BuildContext context) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(
          text,
          style: GoogleFonts.spaceGrotesk(
            fontSize: 14,
            fontWeight: FontWeight.w700,
            color: AppTheme.ink,
            letterSpacing: 0.2,
          ),
        ),
        if (help != null) ...[
          const SizedBox(height: 4),
          Text(
            help!,
            style: GoogleFonts.dmSans(
              fontSize: 12,
              height: 1.35,
              color: AppTheme.muted,
            ),
          ),
        ],
      ],
    );
  }
}

class UploadSurfaceCard extends StatelessWidget {
  const UploadSurfaceCard({
    super.key,
    required this.child,
    this.padding = const EdgeInsets.all(14),
  });

  final Widget child;
  final EdgeInsetsGeometry padding;

  @override
  Widget build(BuildContext context) {
    // Material (not DecoratedBox) so ListTile / CheckboxListTile ink & splash
    // paint on this ancestor instead of being covered by a colored box.
    return Material(
      color: AppTheme.surface.withValues(alpha: 0.92),
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(16),
        side: BorderSide(color: AppTheme.muted.withValues(alpha: 0.22)),
      ),
      clipBehavior: Clip.antiAlias,
      child: Padding(padding: padding, child: child),
    );
  }
}

class UploadChoiceChips<T> extends StatelessWidget {
  const UploadChoiceChips({
    super.key,
    required this.options,
    required this.value,
    required this.onChanged,
    this.enabled = true,
  });

  final List<(T value, String label)> options;
  final T? value;
  final ValueChanged<T>? onChanged;
  final bool enabled;

  @override
  Widget build(BuildContext context) {
    return Wrap(
      spacing: 8,
      runSpacing: 8,
      children: [
        for (final (option, label) in options)
          _Chip(
            label: label,
            selected: value == option,
            enabled: enabled,
            onTap: onChanged == null ? null : () => onChanged!(option),
          ),
      ],
    );
  }
}

class _Chip extends StatelessWidget {
  const _Chip({
    required this.label,
    required this.selected,
    required this.enabled,
    required this.onTap,
  });

  final String label;
  final bool selected;
  final bool enabled;
  final VoidCallback? onTap;

  @override
  Widget build(BuildContext context) {
    final fg = selected
        ? AppTheme.ink
        : enabled
        ? AppTheme.ink.withValues(alpha: 0.85)
        : AppTheme.muted;
    return Material(
      color: Colors.transparent,
      child: InkWell(
        onTap: enabled ? onTap : null,
        borderRadius: BorderRadius.circular(20),
        child: AnimatedContainer(
          duration: const Duration(milliseconds: 160),
          padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 9),
          decoration: BoxDecoration(
            borderRadius: BorderRadius.circular(20),
            gradient: selected ? AppTheme.brandGradientHorizontal : null,
            color: selected ? null : AppTheme.surfaceElevated,
            border: selected
                ? null
                : Border.all(color: AppTheme.muted.withValues(alpha: 0.28)),
          ),
          child: Text(
            label,
            style: GoogleFonts.dmSans(
              fontSize: 13,
              fontWeight: selected ? FontWeight.w700 : FontWeight.w600,
              color: fg,
            ),
          ),
        ),
      ),
    );
  }
}

/// Checkbox to also post to a second platform (YouTube ↔ TikTok).
class UploadCrossPostToggle extends StatelessWidget {
  const UploadCrossPostToggle({
    super.key,
    required this.title,
    required this.value,
    required this.onChanged,
    this.enabled = true,
  });

  final String title;
  final bool value;
  final bool enabled;
  final ValueChanged<bool> onChanged;

  @override
  Widget build(BuildContext context) {
    return Opacity(
      opacity: enabled ? 1 : 0.45,
      child: CheckboxListTile(
        contentPadding: EdgeInsets.zero,
        controlAffinity: ListTileControlAffinity.leading,
        activeColor: AppTheme.accent,
        title: Text(
          title,
          style: GoogleFonts.dmSans(
            fontWeight: FontWeight.w700,
            color: AppTheme.ink,
          ),
        ),
        value: value,
        onChanged: enabled
            ? (next) => onChanged(next ?? false)
            : null,
      ),
    );
  }
}

class UploadToggleTile extends StatelessWidget {
  const UploadToggleTile({
    super.key,
    required this.title,
    required this.value,
    required this.onChanged,
    this.subtitle,
    this.enabled = true,
  });

  final String title;
  final String? subtitle;
  final bool value;
  final bool enabled;
  final ValueChanged<bool>? onChanged;

  @override
  Widget build(BuildContext context) {
    return Opacity(
      opacity: enabled ? 1 : 0.45,
      child: Padding(
        padding: const EdgeInsets.symmetric(vertical: 4),
        child: Row(
          children: [
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    title,
                    style: GoogleFonts.dmSans(
                      fontSize: 14,
                      fontWeight: FontWeight.w600,
                      color: AppTheme.ink,
                    ),
                  ),
                  if (subtitle != null) ...[
                    const SizedBox(height: 2),
                    Text(
                      subtitle!,
                      style: GoogleFonts.dmSans(
                        fontSize: 12,
                        color: AppTheme.muted,
                        height: 1.3,
                      ),
                    ),
                  ],
                ],
              ),
            ),
            Switch.adaptive(
              value: value,
              onChanged: enabled ? onChanged : null,
              activeThumbColor: AppTheme.ink,
              activeTrackColor: AppTheme.accent,
            ),
          ],
        ),
      ),
    );
  }
}

/// Percent / phase text shown on [UploadGradientButton] while posting.
class UploadBusyStatusLabel extends StatelessWidget {
  const UploadBusyStatusLabel(this.text, {super.key});

  final String text;

  @override
  Widget build(BuildContext context) {
    return Text(
      text,
      textAlign: TextAlign.center,
      style: GoogleFonts.spaceGrotesk(
        fontWeight: FontWeight.w700,
        color: AppTheme.ink,
      ),
    );
  }
}

class UploadGradientButton extends StatelessWidget {
  const UploadGradientButton({
    super.key,
    required this.label,
    required this.onPressed,
    this.busy = false,
    this.busyLabel,
    this.busyProgress,
  });

  final String label;
  final VoidCallback? onPressed;
  final bool busy;
  final Widget? busyLabel;

  /// Overall job progress `0…1` while [busy]. Cross-post maps each
  /// platform to half so YouTube 100% reads as ~50% until TikTok finishes.
  final double? busyProgress;

  @override
  Widget build(BuildContext context) {
    final enabled = onPressed != null && !busy;
    return Opacity(
      opacity: enabled || busy ? 1 : 0.4,
      child: Material(
        color: Colors.transparent,
        child: InkWell(
          onTap: enabled ? onPressed : null,
          borderRadius: BorderRadius.circular(14),
          child: ClipRRect(
            borderRadius: BorderRadius.circular(14),
            child: SizedBox(
              width: double.infinity,
              height: 52,
              child: busy
                  ? _BusyFill(
                      progress: busyProgress ?? 0,
                      child: busyLabel ??
                          const SizedBox(
                            width: 22,
                            height: 22,
                            child: CircularProgressIndicator(
                              strokeWidth: 2.2,
                              color: AppTheme.ink,
                            ),
                          ),
                    )
                  : DecoratedBox(
                      decoration: AppTheme.brandGradientDecoration(
                        borderRadius: 14,
                      ),
                      child: Center(
                        child: Text(
                          label,
                          style: GoogleFonts.spaceGrotesk(
                            fontSize: 16,
                            fontWeight: FontWeight.w700,
                            color: AppTheme.ink,
                          ),
                        ),
                      ),
                    ),
            ),
          ),
        ),
      ),
    );
  }
}

/// Full-width secondary action under [UploadGradientButton]: outlined, same
/// size, with a strong pressed highlight so taps read in screen recordings.
class UploadOutlinedButton extends StatelessWidget {
  const UploadOutlinedButton({
    super.key,
    required this.label,
    required this.icon,
    required this.onPressed,
  });

  final String label;
  final IconData icon;
  final VoidCallback? onPressed;

  static const _radius = 14.0;
  static const _height = 52.0;

  @override
  Widget build(BuildContext context) {
    return SizedBox(
      width: double.infinity,
      child: OutlinedButton.icon(
        onPressed: onPressed,
        icon: Icon(icon, size: 20),
        // Large system text (e.g. 1.35× on a 13 mini) must shrink to fit the
        // button instead of being clipped.
        label: FittedBox(
          fit: BoxFit.scaleDown,
          child: Text(
            label,
            maxLines: 1,
            style: GoogleFonts.spaceGrotesk(
              fontSize: 16,
              fontWeight: FontWeight.w700,
            ),
          ),
        ),
        style: ButtonStyle(
          minimumSize: const WidgetStatePropertyAll(Size.fromHeight(_height)),
          padding: const WidgetStatePropertyAll(
            EdgeInsets.symmetric(horizontal: 16, vertical: 12),
          ),
          foregroundColor: WidgetStateProperty.resolveWith(
            (states) => states.contains(WidgetState.disabled)
                ? AppTheme.muted.withValues(alpha: 0.5)
                : AppTheme.ink,
          ),
          side: WidgetStateProperty.resolveWith(
            (states) => BorderSide(
              color: states.contains(WidgetState.disabled)
                  ? AppTheme.muted.withValues(alpha: 0.2)
                  : AppTheme.accentCyan.withValues(alpha: 0.6),
              width: 1.2,
            ),
          ),
          overlayColor: WidgetStateProperty.resolveWith((states) {
            if (states.contains(WidgetState.pressed)) {
              return AppTheme.accentCyan.withValues(alpha: 0.3);
            }
            if (states.contains(WidgetState.hovered) ||
                states.contains(WidgetState.focused)) {
              return AppTheme.accentCyan.withValues(alpha: 0.08);
            }
            return null;
          }),
          shape: const WidgetStatePropertyAll(
            RoundedRectangleBorder(
              borderRadius: BorderRadius.all(Radius.circular(_radius)),
            ),
          ),
        ),
      ),
    );
  }
}

class _BusyFill extends StatelessWidget {
  const _BusyFill({required this.progress, required this.child});

  final double progress;
  final Widget child;

  @override
  Widget build(BuildContext context) {
    final target = progress.clamp(0.0, 1.0);
    return TweenAnimationBuilder<double>(
      tween: Tween<double>(end: target),
      duration: const Duration(milliseconds: 280),
      curve: Curves.easeOutCubic,
      builder: (context, value, label) {
        final fill = value <= 0 ? 0.0 : value.clamp(0.04, 1.0);
        return Stack(
          fit: StackFit.expand,
          children: [
            const ColoredBox(color: AppTheme.surfaceElevated),
            Align(
              alignment: Alignment.centerLeft,
              child: FractionallySizedBox(
                widthFactor: fill,
                heightFactor: 1,
                child: const DecoratedBox(
                  decoration: BoxDecoration(
                    gradient: AppTheme.brandGradientHorizontal,
                  ),
                ),
              ),
            ),
            if (fill > 0 && fill < 1)
              Align(
                alignment: Alignment.centerLeft,
                child: FractionallySizedBox(
                  widthFactor: fill,
                  heightFactor: 1,
                  child: Align(
                    alignment: Alignment.centerRight,
                    child: Container(
                      width: 20,
                      decoration: BoxDecoration(
                        gradient: LinearGradient(
                          colors: [
                            Colors.white.withValues(alpha: 0.0),
                            Colors.white.withValues(alpha: 0.2),
                            Colors.white.withValues(alpha: 0.0),
                          ],
                        ),
                      ),
                    ),
                  ),
                ),
              ),
            Center(child: label),
          ],
        );
      },
      child: child,
    );
  }
}

class UploadCheckBadge extends StatelessWidget {
  const UploadCheckBadge({super.key});

  @override
  Widget build(BuildContext context) {
    return Container(
      width: 76,
      height: 76,
      decoration: BoxDecoration(
        shape: BoxShape.circle,
        gradient: AppTheme.brandGradient,
        boxShadow: [
          BoxShadow(
            color: AppTheme.accent.withValues(alpha: 0.35),
            blurRadius: 24,
            offset: const Offset(0, 8),
          ),
        ],
      ),
      child: const Icon(Icons.check_rounded, size: 42, color: AppTheme.ink),
    );
  }
}

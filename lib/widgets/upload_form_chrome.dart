import 'package:aveditor/theme/app_theme.dart';
import 'package:aveditor/widgets/app_ui.dart';
import 'package:flutter/material.dart';

/// Shared chrome for YouTube / TikTok upload screens — matches [AppTheme].
abstract final class UploadFormChrome {
  static OutlineInputBorder _border(BorderSide side) => OutlineInputBorder(
    borderRadius: BorderRadius.circular(AppRadius.m),
    borderSide: side,
  );

  static InputDecoration fieldDecoration({
    required String label,
    String? hint,
  }) {
    return InputDecoration(
      labelText: label,
      hintText: hint,
      filled: true,
      fillColor: AppTheme.surface,
      labelStyle: AppType.caption,
      hintStyle: AppType.body.copyWith(color: AppTheme.muted),
      contentPadding: const EdgeInsets.all(AppSpace.l),
      border: _border(BorderSide.none),
      enabledBorder: _border(BorderSide.none),
      focusedBorder: _border(const BorderSide(color: AppTheme.muted)),
    );
  }
}

class UploadScaffold extends StatelessWidget {
  const UploadScaffold({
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
      appBar: AppBar(
        automaticallyImplyLeading: automaticallyImplyLeading,
        title: Text(title),
        actions: actions,
      ),
      // Edge-to-edge: keep the last list item (upload button) and the
      // keyboard bar clear of the system navigation bar.
      body: SafeArea(
        top: false,
        child: Column(
          children: [
            Expanded(child: body),
            ?bottom,
          ],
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
  Widget build(BuildContext context) => AppSectionLabel(text, help: help);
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
      color: AppTheme.surface,
      borderRadius: BorderRadius.circular(AppRadius.l),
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
          AppPill(
            label: label,
            selected: value == option,
            enabled: enabled,
            onTap: onChanged == null ? null : () => onChanged!(option),
          ),
      ],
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
          style: TextStyle(fontWeight: FontWeight.w700, color: AppTheme.ink),
        ),
        value: value,
        onChanged: enabled ? (next) => onChanged(next ?? false) : null,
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
                    style: TextStyle(
                      fontSize: 14,
                      fontWeight: FontWeight.w600,
                      color: AppTheme.ink,
                    ),
                  ),
                  if (subtitle != null) ...[
                    const SizedBox(height: 2),
                    Text(
                      subtitle!,
                      style: TextStyle(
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
              activeTrackColor: AppTheme.accent,
            ),
          ],
        ),
      ),
    );
  }
}

/// Percent / phase text shown on [UploadPrimaryButton] while posting.
class UploadBusyStatusLabel extends StatelessWidget {
  const UploadBusyStatusLabel(this.text, {super.key});

  final String text;

  @override
  Widget build(BuildContext context) {
    return Text(
      text,
      textAlign: TextAlign.center,
      style: TextStyle(fontWeight: FontWeight.w700, color: AppTheme.ink),
    );
  }
}

class UploadPrimaryButton extends StatelessWidget {
  const UploadPrimaryButton({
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
          borderRadius: BorderRadius.circular(AppRadius.m),
          child: ClipRRect(
            borderRadius: BorderRadius.circular(AppRadius.m),
            child: SizedBox(
              width: double.infinity,
              height: 52,
              child: busy
                  ? _BusyFill(
                      progress: busyProgress ?? 0,
                      child:
                          busyLabel ??
                          const SizedBox(
                            width: 22,
                            height: 22,
                            child: CircularProgressIndicator(
                              strokeWidth: 2.2,
                              color: AppTheme.ink,
                            ),
                          ),
                    )
                  : ColoredBox(
                      color: AppTheme.accent,
                      child: Center(
                        child: Text(
                          label,
                          style: TextStyle(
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

/// Full-width secondary action under [UploadPrimaryButton]: outlined, same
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

  static const _radius = AppRadius.m;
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
            style: TextStyle(fontSize: 16, fontWeight: FontWeight.w700),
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
          side: const WidgetStatePropertyAll(BorderSide.none),
          backgroundColor: const WidgetStatePropertyAll(
            AppTheme.surfaceElevated,
          ),
          overlayColor: WidgetStateProperty.resolveWith((states) {
            if (states.contains(WidgetState.pressed)) {
              return AppTheme.ink.withValues(alpha: 0.24);
            }
            if (states.contains(WidgetState.hovered) ||
                states.contains(WidgetState.focused)) {
              return AppTheme.ink.withValues(alpha: 0.06);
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
                child: const ColoredBox(color: AppTheme.accent),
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
      decoration: const BoxDecoration(
        shape: BoxShape.circle,
        color: AppTheme.accent,
      ),
      child: const Icon(Icons.check_rounded, size: 42, color: AppTheme.ink),
    );
  }
}

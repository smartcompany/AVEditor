import 'package:aveditor/theme/app_theme.dart';
import 'package:flutter/material.dart';

/// Shared building blocks of the app chrome. Screens compose these instead of
/// drawing their own cards, rows and buttons.

/// Small heading above a group of rows.
class AppSectionLabel extends StatelessWidget {
  const AppSectionLabel(this.text, {super.key, this.help});

  final String text;
  final String? help;

  @override
  Widget build(BuildContext context) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(
          text,
          style: AppType.caption.copyWith(fontWeight: FontWeight.w600),
        ),
        if (help != null) ...[
          const SizedBox(height: AppSpace.xs),
          Text(help!, style: AppType.caption),
        ],
      ],
    );
  }
}

/// A flat group of rows with hairlines between them (iOS inset list).
class AppGroup extends StatelessWidget {
  const AppGroup({super.key, required this.children, this.dividerIndent = 52});

  final List<Widget> children;

  /// Where the hairline starts: the text column of [AppRow] by default.
  final double dividerIndent;

  @override
  Widget build(BuildContext context) {
    return Material(
      color: AppTheme.surface,
      borderRadius: BorderRadius.circular(AppRadius.l),
      clipBehavior: Clip.antiAlias,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          for (var i = 0; i < children.length; i++) ...[
            if (i > 0) Divider(indent: dividerIndent),
            children[i],
          ],
        ],
      ),
    );
  }
}

/// One row of an [AppGroup]: icon, title, optional second line, trailing.
class AppRow extends StatelessWidget {
  const AppRow({
    super.key,
    this.icon,
    required this.title,
    this.subtitle,
    this.trailing,
    this.onTap,
    this.enabled = true,
    this.destructive = false,
  });

  final IconData? icon;
  final String title;
  final Widget? subtitle;
  final Widget? trailing;
  final VoidCallback? onTap;
  final bool enabled;
  final bool destructive;

  /// Trailing mark of rows that open another page.
  static const chevron = Icon(
    Icons.chevron_right_rounded,
    size: 22,
    color: AppTheme.muted,
  );

  @override
  Widget build(BuildContext context) {
    final color = destructive ? AppTheme.danger : AppTheme.ink;
    return InkWell(
      onTap: enabled ? onTap : null,
      child: Opacity(
        opacity: enabled ? 1 : 0.45,
        child: ConstrainedBox(
          constraints: const BoxConstraints(minHeight: 54),
          child: Padding(
            padding: const EdgeInsets.symmetric(
              horizontal: AppSpace.l,
              vertical: AppSpace.m,
            ),
            child: Row(
              children: [
                if (icon != null) ...[
                  Icon(icon, size: 22, color: color),
                  const SizedBox(width: 14),
                ],
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        title,
                        style: AppType.body.copyWith(
                          color: color,
                          fontWeight: FontWeight.w500,
                        ),
                      ),
                      if (subtitle != null) ...[
                        const SizedBox(height: 2),
                        DefaultTextStyle.merge(
                          style: AppType.caption,
                          child: subtitle!,
                        ),
                      ],
                    ],
                  ),
                ),
                if (trailing != null) ...[
                  const SizedBox(width: AppSpace.s),
                  trailing!,
                ],
              ],
            ),
          ),
        ),
      ),
    );
  }
}

/// Filter / choice pill. Selected = light fill, so the accent stays free for
/// the screen's main action.
class AppPill extends StatelessWidget {
  const AppPill({
    super.key,
    required this.label,
    required this.selected,
    required this.onTap,
    this.enabled = true,
  });

  final String label;
  final bool selected;
  final bool enabled;
  final VoidCallback? onTap;

  @override
  Widget build(BuildContext context) {
    return Material(
      color: selected ? AppTheme.ink : AppTheme.surfaceElevated,
      borderRadius: BorderRadius.circular(AppRadius.pill),
      child: InkWell(
        onTap: enabled ? onTap : null,
        borderRadius: BorderRadius.circular(AppRadius.pill),
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 9),
          // Centred even where a fixed-height row stretches the pill.
          child: Center(
            widthFactor: 1,
            heightFactor: 1,
            child: Text(
              label,
              style: TextStyle(
                fontSize: 14,
                height: 1.2,
                fontWeight: FontWeight.w600,
                color: selected
                    ? AppTheme.background
                    : enabled
                    ? AppTheme.ink
                    : AppTheme.muted,
              ),
            ),
          ),
        ),
      ),
    );
  }
}

/// Two or three short choices side by side over the whole width.
class AppSegments extends StatelessWidget {
  const AppSegments({
    super.key,
    required this.labels,
    required this.selected,
    required this.onPick,
    this.keyOf,
  });

  final List<String> labels;
  final int selected;
  final ValueChanged<int> onPick;
  final Key Function(int index)? keyOf;

  @override
  Widget build(BuildContext context) => DecoratedBox(
    decoration: BoxDecoration(
      color: AppTheme.background,
      borderRadius: BorderRadius.circular(AppRadius.m),
    ),
    child: Padding(
      padding: const EdgeInsets.all(3),
      child: Row(
        children: [
          for (final (i, label) in labels.indexed)
            Expanded(
              child: Semantics(
                button: true,
                selected: i == selected,
                child: Material(
                  key: keyOf?.call(i),
                  color: i == selected
                      ? const Color(0xFF3A3A40)
                      : Colors.transparent,
                  borderRadius: BorderRadius.circular(AppRadius.m - 3),
                  child: InkWell(
                    onTap: () => onPick(i),
                    borderRadius: BorderRadius.circular(AppRadius.m - 3),
                    child: Padding(
                      padding: const EdgeInsets.symmetric(
                        horizontal: AppSpace.s,
                        vertical: 10,
                      ),
                      child: OneLineText(
                        label,
                        style: TextStyle(
                          fontSize: 14,
                          height: 1.2,
                          fontWeight: FontWeight.w600,
                          color: i == selected ? AppTheme.ink : AppTheme.muted,
                        ),
                      ),
                    ),
                  ),
                ),
              ),
            ),
        ],
      ),
    ),
  );
}

/// Small pill button inside a row ("사용", "로그아웃").
class AppPillButton extends StatelessWidget {
  const AppPillButton({
    super.key,
    required this.label,
    required this.onPressed,
  });

  final String label;
  final VoidCallback? onPressed;

  @override
  Widget build(BuildContext context) {
    return FilledButton(
      onPressed: onPressed,
      style: FilledButton.styleFrom(
        backgroundColor: AppTheme.surfaceElevated,
        foregroundColor: AppTheme.ink,
        minimumSize: const Size(0, 34),
        padding: const EdgeInsets.symmetric(horizontal: 14),
        tapTargetSize: MaterialTapTargetSize.padded,
        textStyle: const TextStyle(fontSize: 14, fontWeight: FontWeight.w600),
        shape: const StadiumBorder(),
      ),
      child: Text(label),
    );
  }
}

/// Keeps a page readable on a tablet or a Mac window.
class AppPageWidth extends StatelessWidget {
  const AppPageWidth({super.key, required this.child});

  final Widget child;

  @override
  Widget build(BuildContext context) => Center(
    heightFactor: 1,
    child: ConstrainedBox(
      constraints: const BoxConstraints(maxWidth: 560),
      child: child,
    ),
  );
}

/// Short label on one line. Where a language needs more room than there is,
/// the text shrinks instead of being cut ("Photo e…").
class OneLineText extends StatelessWidget {
  const OneLineText(
    this.text, {
    super.key,
    this.style,
    this.alignment = Alignment.center,
  });

  final String text;
  final TextStyle? style;
  final Alignment alignment;

  @override
  Widget build(BuildContext context) {
    return FittedBox(
      fit: BoxFit.scaleDown,
      alignment: alignment,
      child: Text(text, maxLines: 1, style: style),
    );
  }
}

/// Editor tool: icon over a one-word label, no outline.
class AppToolButton extends StatelessWidget {
  const AppToolButton({
    super.key,
    required this.icon,
    required this.label,
    required this.onPressed,
    this.tooltip,
    this.active = false,
  });

  final Widget icon;
  final String label;
  final String? tooltip;
  final VoidCallback? onPressed;
  final bool active;

  @override
  Widget build(BuildContext context) {
    final color = onPressed == null
        ? AppTheme.muted.withValues(alpha: 0.4)
        : active
        ? AppTheme.accent
        : AppTheme.ink;
    return Tooltip(
      message: tooltip ?? label,
      child: InkWell(
        onTap: onPressed,
        borderRadius: BorderRadius.circular(AppRadius.m),
        child: SizedBox(
          height: 52,
          child: Column(
            mainAxisAlignment: MainAxisAlignment.center,
            children: [
              IconTheme(
                data: IconThemeData(size: 24, color: color),
                child: icon,
              ),
              const SizedBox(height: 5),
              OneLineText(label, style: AppType.micro.copyWith(color: color)),
            ],
          ),
        ),
      ),
    );
  }
}

/// Grab handle on top of bottom sheets.
class AppSheetHandle extends StatelessWidget {
  const AppSheetHandle({super.key});

  @override
  Widget build(BuildContext context) {
    return Center(
      child: Container(
        width: 36,
        height: 4,
        decoration: BoxDecoration(
          color: AppTheme.muted.withValues(alpha: 0.45),
          borderRadius: BorderRadius.circular(AppRadius.pill),
        ),
      ),
    );
  }
}

import 'package:aveditor/theme/app_theme.dart';
import 'package:flutter/material.dart';

/// Shared look for docked editor studios (text, stickers, transitions).
/// One flat [AppTheme.surface] panel.
abstract final class EditorDockChrome {
  static const headerHeight = 48.0;

  static const _corners = BorderRadius.vertical(
    top: Radius.circular(AppRadius.l),
  );

  static Widget shell({required Widget child}) {
    return Material(
      color: AppTheme.surface,
      borderRadius: _corners,
      clipBehavior: Clip.antiAlias,
      child: child,
    );
  }

  static Widget closeButton({
    required VoidCallback onPressed,
    required String tooltip,
  }) {
    return IconButton(
      onPressed: onPressed,
      tooltip: tooltip,
      icon: const Icon(Icons.close_rounded),
    );
  }

  static Widget progressBar() {
    return const LinearProgressIndicator(
      minHeight: 2,
      backgroundColor: AppTheme.hairline,
      color: AppTheme.accent,
    );
  }

  static Widget loadingSpinner() {
    return const Center(
      child: SizedBox(
        width: 28,
        height: 28,
        child: CircularProgressIndicator(
          strokeWidth: 2.5,
          color: AppTheme.accent,
        ),
      ),
    );
  }
}

/// Underline tab used in text / sticker / transition docks.
class EditorDockTabLabel extends StatelessWidget {
  const EditorDockTabLabel({
    super.key,
    required this.label,
    required this.selected,
    required this.onTap,
  });

  final String label;
  final bool selected;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    return InkWell(
      onTap: onTap,
      borderRadius: BorderRadius.circular(10),
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 12),
        child: Column(
          mainAxisAlignment: MainAxisAlignment.center,
          mainAxisSize: MainAxisSize.min,
          children: [
            Text(
              label,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: TextStyle(
                fontSize: 15,
                height: 1.2,
                fontWeight: FontWeight.w600,
                color: selected ? AppTheme.ink : AppTheme.muted,
              ),
            ),
            const SizedBox(height: 4),
            AnimatedContainer(
              duration: const Duration(milliseconds: 160),
              height: 2,
              width: selected ? 20 : 8,
              decoration: BoxDecoration(
                borderRadius: BorderRadius.circular(AppRadius.pill),
                color: selected ? AppTheme.ink : Colors.transparent,
              ),
            ),
          ],
        ),
      ),
    );
  }
}

/// Grid tile chrome for catalog / sticker cells.
class EditorDockTile extends StatelessWidget {
  const EditorDockTile({
    super.key,
    required this.selected,
    required this.onTap,
    required this.child,
    this.label,
    this.badge,
  });

  final bool selected;
  final VoidCallback? onTap;
  final Widget child;
  final String? label;
  final Widget? badge;

  @override
  Widget build(BuildContext context) {
    return Material(
      color: Colors.transparent,
      child: InkWell(
        onTap: onTap,
        borderRadius: BorderRadius.circular(AppRadius.m),
        child: AnimatedContainer(
          duration: const Duration(milliseconds: 160),
          decoration: BoxDecoration(
            borderRadius: BorderRadius.circular(AppRadius.m),
            color: AppTheme.surfaceElevated,
            border: Border.all(
              color: selected ? AppTheme.accent : Colors.transparent,
              width: 2,
            ),
          ),
          child: Stack(
            children: [
              Padding(
                padding: EdgeInsets.fromLTRB(5, 7, 5, 5),
                child: Column(
                  children: [
                    Expanded(
                      child: Center(child: ClipRect(child: child)),
                    ),
                    if (label != null) ...[
                      const SizedBox(height: 4),
                      Text(
                        label!,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        textAlign: TextAlign.center,
                        style: TextStyle(
                          color: selected ? AppTheme.ink : AppTheme.muted,
                          fontSize: 11,
                          fontWeight: selected
                              ? FontWeight.w600
                              : FontWeight.w500,
                        ),
                      ),
                    ],
                  ],
                ),
              ),
              if (badge != null) Positioned(right: 5, top: 5, child: badge!),
            ],
          ),
        ),
      ),
    );
  }
}

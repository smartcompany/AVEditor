import 'package:aveditor/theme/app_theme.dart';
import 'package:flutter/material.dart';

class SelectionAction {
  const SelectionAction({
    required this.icon,
    required this.label,
    required this.onPressed,
    this.key,
    this.isOn,
  });

  final Key? key;
  final IconData icon;
  final String label;
  final VoidCallback onPressed;

  /// For a switch: whether it is on. Null for a plain action.
  final bool? isOn;

  Color get color => isOn ?? false ? AppTheme.accent : AppTheme.ink;
}

/// What can be done with the selected timeline item. Floats over the bottom
/// of the video while something is selected, so the tools under the timeline
/// stay the same few.
class SelectionActionBar extends StatelessWidget {
  const SelectionActionBar({super.key, required this.actions});

  final List<SelectionAction> actions;

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.all(AppSpace.s),
      // Long words on a small phone shrink instead of running off the edge.
      child: FittedBox(
        fit: BoxFit.scaleDown,
        child: Material(
          color: AppTheme.surfaceElevated.withValues(alpha: 0.96),
          borderRadius: BorderRadius.circular(AppRadius.pill),
          clipBehavior: Clip.antiAlias,
          elevation: 3,
          child: Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              for (final (i, action) in actions.indexed) ...[
                if (i > 0)
                  Container(width: 1, height: 20, color: AppTheme.hairline),
                Semantics(
                  toggled: action.isOn,
                  child: InkWell(
                    key: action.key,
                    onTap: action.onPressed,
                    child: Container(
                      height: 44,
                      padding: const EdgeInsets.symmetric(
                        horizontal: AppSpace.l,
                      ),
                      child: Row(
                        children: [
                          Icon(action.icon, size: 20, color: action.color),
                          const SizedBox(width: 6),
                          Text(
                            action.label,
                            style: AppType.caption.copyWith(
                              color: action.color,
                              fontWeight: FontWeight.w600,
                            ),
                          ),
                        ],
                      ),
                    ),
                  ),
                ),
              ],
            ],
          ),
        ),
      ),
    );
  }
}

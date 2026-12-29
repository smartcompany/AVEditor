import 'package:aveditor/theme/app_theme.dart';
import 'package:flutter/material.dart';

/// Where the video of a page goes, while there is none: the button to add it.
class AddMediaCard extends StatelessWidget {
  const AddMediaCard({
    super.key,
    required this.label,
    required this.busy,
    required this.onTap,
  });

  final String label;

  /// The gallery is open, or what was picked is still on its way.
  final bool busy;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.fromLTRB(
        AppSpace.page,
        AppSpace.s,
        AppSpace.page,
        0,
      ),
      child: Center(
        child: AspectRatio(
          aspectRatio: 9 / 16,
          child: Material(
            color: AppTheme.surface,
            borderRadius: BorderRadius.circular(AppRadius.l),
            clipBehavior: Clip.antiAlias,
            child: InkWell(
              onTap: busy ? null : onTap,
              child: Center(
                child: busy
                    ? const CircularProgressIndicator(strokeWidth: 2.5)
                    : Padding(
                        padding: const EdgeInsets.all(AppSpace.m),
                        child: FittedBox(
                          fit: BoxFit.scaleDown,
                          child: AddMediaLabel(label: label),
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

/// The round "+" with what it adds below.
class AddMediaLabel extends StatelessWidget {
  const AddMediaLabel({super.key, required this.label});

  final String label;

  @override
  Widget build(BuildContext context) {
    return Column(
      mainAxisSize: MainAxisSize.min,
      children: [
        const DecoratedBox(
          decoration: BoxDecoration(
            color: AppTheme.accent,
            shape: BoxShape.circle,
          ),
          child: Padding(
            padding: EdgeInsets.all(AppSpace.m),
            child: Icon(Icons.add_rounded, color: Colors.white, size: 32),
          ),
        ),
        const SizedBox(height: AppSpace.m),
        Text(label, style: AppType.headline),
      ],
    );
  }
}

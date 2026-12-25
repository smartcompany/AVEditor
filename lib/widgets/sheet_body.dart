import 'package:aveditor/theme/app_theme.dart';
import 'package:flutter/material.dart';

/// Content of a tall bottom sheet: the title and a close button stay put
/// while [child] scrolls under them, so a small phone can always close the
/// sheet. Open it with `useSafeArea: true`, or the header ends up under the
/// notch.
class SheetBody extends StatelessWidget {
  const SheetBody({super.key, required this.title, required this.child});

  final String title;
  final Widget child;

  @override
  Widget build(BuildContext context) => SafeArea(
    top: false,
    child: Column(
      mainAxisSize: MainAxisSize.min,
      children: [
        Padding(
          padding: const EdgeInsets.fromLTRB(24, 0, 12, 4),
          child: Row(
            children: [
              Expanded(child: Text(title, style: AppType.title)),
              IconButton(
                key: const Key('sheet-close'),
                tooltip: MaterialLocalizations.of(context).closeButtonTooltip,
                onPressed: () => Navigator.of(context).pop(),
                icon: const Icon(Icons.close_rounded),
              ),
            ],
          ),
        ),
        Flexible(
          child: SingleChildScrollView(
            // Keeps fields and buttons above the keyboard.
            padding: EdgeInsets.fromLTRB(
              24,
              0,
              24,
              16 + MediaQuery.viewInsetsOf(context).bottom,
            ),
            child: child,
          ),
        ),
      ],
    ),
  );
}

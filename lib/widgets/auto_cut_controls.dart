import 'package:aveditor/l10n/app_localizations.dart';
import 'package:aveditor/l10n/l10n_extensions.dart';
import 'package:aveditor/services/auto_cut/auto_cut_style.dart';
import 'package:aveditor/theme/app_theme.dart';
import 'package:aveditor/widgets/sheet_body.dart';
import 'package:flutter/material.dart';

/// Asks for the look of an auto cut. Null when closed without a choice.
Future<AutoCutStyle?> showAutoCutStyleSheet(
  BuildContext context, {
  AutoCutStyle? current,
}) {
  return showModalBottomSheet<AutoCutStyle>(
    context: context,
    isScrollControlled: true,
    useSafeArea: true,
    showDragHandle: true,
    builder: (sheetContext) {
      final l10n = sheetContext.l10n;
      return SheetBody(
        title: l10n.autoCutStyleTitle,
        child: Column(
          children: [
            for (final style in AutoCutStyle.values)
              ListTile(
                key: Key('auto-cut-style-${style.name}'),
                contentPadding: EdgeInsets.zero,
                leading: Icon(_icon(style), color: AppTheme.accent),
                title: Text(_name(l10n, style), style: AppType.headline),
                subtitle: Text(_hint(l10n, style), style: AppType.caption),
                trailing: style == current
                    ? const Icon(Icons.check_rounded, color: AppTheme.accent)
                    : null,
                onTap: () => Navigator.of(sheetContext).pop(style),
              ),
          ],
        ),
      );
    },
  );
}

IconData _icon(AutoCutStyle style) => switch (style) {
  AutoCutStyle.travel => Icons.flight_takeoff_rounded,
  AutoCutStyle.daily => Icons.local_cafe_outlined,
  AutoCutStyle.upbeat => Icons.bolt_rounded,
};

String _name(AppLocalizations l10n, AutoCutStyle style) => switch (style) {
  AutoCutStyle.travel => l10n.autoCutStyleTravel,
  AutoCutStyle.daily => l10n.autoCutStyleDaily,
  AutoCutStyle.upbeat => l10n.autoCutStyleUpbeat,
};

String _hint(AppLocalizations l10n, AutoCutStyle style) => switch (style) {
  AutoCutStyle.travel => l10n.autoCutStyleTravelHint,
  AutoCutStyle.daily => l10n.autoCutStyleDailyHint,
  AutoCutStyle.upbeat => l10n.autoCutStyleUpbeatHint,
};

/// Strip above the preview of a fresh auto cut: change the style or try again.
class AutoCutBar extends StatelessWidget {
  const AutoCutBar({
    super.key,
    required this.busy,
    required this.onOtherStyle,
    required this.onAgain,
  });

  /// A new cut is being made.
  final bool busy;
  final VoidCallback onOtherStyle;
  final VoidCallback onAgain;

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    if (busy) {
      return Padding(
        padding: const EdgeInsets.all(AppSpace.m),
        child: Column(
          children: [
            Text(l10n.autoCutMaking, style: AppType.caption),
            const SizedBox(height: AppSpace.s),
            const LinearProgressIndicator(),
          ],
        ),
      );
    }
    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: AppSpace.m),
      child: Row(
        children: [
          Expanded(
            child: TextButton.icon(
              key: const Key('auto-cut-other-style'),
              onPressed: onOtherStyle,
              icon: const Icon(Icons.style_outlined, size: 18),
              label: Text(l10n.autoCutOtherStyle, maxLines: 1),
            ),
          ),
          Expanded(
            child: TextButton.icon(
              key: const Key('auto-cut-again'),
              onPressed: onAgain,
              icon: const Icon(Icons.refresh_rounded, size: 18),
              label: Text(l10n.autoCutAgain, maxLines: 1),
            ),
          ),
        ],
      ),
    );
  }
}

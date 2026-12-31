import 'package:aveditor/l10n/l10n_extensions.dart';
import 'package:aveditor/theme/app_theme.dart';
import 'package:flutter/material.dart';
import 'package:shared_preferences/shared_preferences.dart';

/// Set once the user said they know what the popup below teaches.
@visibleForTesting
const allInOneTipKnownKey = 'all_in_one_done_tip_known';

/// Before the finished AI video plays, which would draw the eye away from
/// this: what is [missing] or else to check the captions, and how to move them
/// all ([tip]) when there are some. Once the user knows the tip, only what is
/// missing is still told.
Future<void> tellAllInOneDone(
  BuildContext context, {
  required String? missing,
  required String? tip,
}) async {
  final prefs = await SharedPreferences.getInstance();
  final known = prefs.getBool(allInOneTipKnownKey) ?? false;
  if (!context.mounted || (known && missing == null)) return;
  final understood = await _show(
    context,
    note: missing ?? context.l10n.allInOneDone,
    tip: known ? null : tip,
  );
  if (understood ?? false) await prefs.setBool(allInOneTipKnownKey, true);
}

/// True: the button under the [tip] was tapped, not beside the popup.
Future<bool?> _show(
  BuildContext context, {
  required String note,
  required String? tip,
}) => showDialog<bool>(
  context: context,
  builder: (context) {
    final l10n = context.l10n;
    return AlertDialog(
      title: Text(l10n.allInOneDoneTitle),
      scrollable: true,
      content: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Text(note),
          if (tip != null) ...[
            const SizedBox(height: 16),
            DecoratedBox(
              decoration: BoxDecoration(
                color: AppTheme.accent.withValues(alpha: 0.16),
                borderRadius: BorderRadius.circular(AppRadius.m),
              ),
              child: Padding(
                padding: const EdgeInsets.all(12),
                child: Row(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    const Icon(
                      Icons.lightbulb_outline_rounded,
                      size: 20,
                      color: AppTheme.accent,
                    ),
                    const SizedBox(width: 8),
                    Expanded(
                      child: Text(
                        tip,
                        style: const TextStyle(color: AppTheme.ink),
                      ),
                    ),
                  ],
                ),
              ),
            ),
          ],
          const SizedBox(height: 20),
          FilledButton(
            key: const Key('all-in-one-done-play'),
            onPressed: () => Navigator.pop(context, tip != null),
            child: Text(
              tip == null ? l10n.allInOneDonePlay : l10n.allInOneDoneUnderstood,
            ),
          ),
        ],
      ),
    );
  },
);

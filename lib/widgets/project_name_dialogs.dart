import 'package:aveditor/l10n/l10n_extensions.dart';
import 'package:aveditor/theme/app_theme.dart';
import 'package:flutter/material.dart';

/// Asks for a project's name, [initial] filled in and fully selected, so
/// typing replaces it in one go. Null when cancelled.
Future<String?> askProjectName(
  BuildContext context, {
  required String initial,
}) => showDialog<String>(
  context: context,
  builder: (_) => _ProjectNameDialog(initial: initial),
);

/// What to do with a project that would be gone after leaving the editor.
sealed class UnsavedExit {
  const UnsavedExit();
}

class SaveAndLeave extends UnsavedExit {
  const SaveAndLeave(this.name);

  final String name;
}

class LeaveUnsaved extends UnsavedExit {
  const LeaveUnsaved();
}

/// Null = stay in the editor. [name] is filled in, so saving is one tap.
Future<UnsavedExit?> askUnsavedExit(
  BuildContext context, {
  required String name,
}) => showDialog<UnsavedExit>(
  context: context,
  builder: (_) => _UnsavedExitDialog(initial: name),
);

/// Dialogs own the [TextEditingController] so the field stays valid through
/// the closing animation; disposing it right after `showDialog` returned
/// crashed the fading TextField (red error screen on back).
mixin _NameField<T extends StatefulWidget> on State<T> {
  String get initial;

  late final TextEditingController _controller = TextEditingController(
    text: initial,
  )..selection = TextSelection(baseOffset: 0, extentOffset: initial.length);

  /// What was typed; the name filled in when it was emptied.
  String get name {
    final value = _controller.text.trim();
    return value.isEmpty ? initial : value;
  }

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  Widget buildNameField({required bool autofocus}) => TextField(
    controller: _controller,
    autofocus: autofocus,
    maxLength: 80,
    maxLines: null,
    minLines: 1,
    keyboardType: TextInputType.multiline,
    textInputAction: TextInputAction.newline,
    decoration: InputDecoration(hintText: context.l10n.projectNameHint),
  );
}

class _ProjectNameDialog extends StatefulWidget {
  const _ProjectNameDialog({required this.initial});

  final String initial;

  @override
  State<_ProjectNameDialog> createState() => _ProjectNameDialogState();
}

class _ProjectNameDialogState extends State<_ProjectNameDialog>
    with _NameField {
  @override
  String get initial => widget.initial;

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    return AlertDialog(
      title: Text(l10n.projectNameTitle),
      content: buildNameField(autofocus: true),
      actions: [
        TextButton(
          onPressed: () => Navigator.pop(context),
          child: Text(l10n.cancel),
        ),
        FilledButton(
          onPressed: () => Navigator.pop(context, name),
          child: Text(l10n.save),
        ),
      ],
    );
  }
}

class _UnsavedExitDialog extends StatefulWidget {
  const _UnsavedExitDialog({required this.initial});

  final String initial;

  @override
  State<_UnsavedExitDialog> createState() => _UnsavedExitDialogState();
}

class _UnsavedExitDialogState extends State<_UnsavedExitDialog>
    with _NameField {
  @override
  String get initial => widget.initial;

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    return AlertDialog(
      scrollable: true,
      // The X sits in the corner, its icon level with the first title line.
      titlePadding: const EdgeInsets.fromLTRB(24, 12, 8, 0),
      title: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Expanded(
            child: Padding(
              padding: const EdgeInsets.only(top: 12),
              child: Text(l10n.projectUnsavedTitle),
            ),
          ),
          IconButton(
            key: const Key('unsaved-exit-stay'),
            onPressed: () => Navigator.pop(context),
            tooltip: l10n.cancel,
            color: AppTheme.muted,
            icon: const Icon(Icons.close_rounded),
          ),
        ],
      ),
      content: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Text(l10n.projectUnsavedExit),
          const SizedBox(height: AppSpace.l),
          // The keyboard would cover the answers: it opens on a tap.
          buildNameField(autofocus: false),
          const SizedBox(height: AppSpace.s),
          FilledButton(
            key: const Key('unsaved-exit-save'),
            onPressed: () => Navigator.pop(context, SaveAndLeave(name)),
            child: Text(l10n.projectSaveAndExit),
          ),
          TextButton(
            key: const Key('unsaved-exit-leave'),
            onPressed: () => Navigator.pop(context, const LeaveUnsaved()),
            style: TextButton.styleFrom(foregroundColor: AppTheme.danger),
            child: Text(l10n.deleteProject),
          ),
        ],
      ),
    );
  }
}

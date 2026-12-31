import 'package:aveditor/l10n/l10n_extensions.dart';
import 'package:aveditor/theme/app_theme.dart';
import 'package:flutter/material.dart';

/// Longest request typed for the AI (the server keeps as much).
const aiRequestMaxChars = 100;

/// What the user asks of the AI about their video, in their own words.
class AiRequestField extends StatefulWidget {
  const AiRequestField({
    super.key,
    required this.initial,
    this.hint,
    required this.onChanged,
  });

  final String initial;

  /// An example; null = one for captions.
  final String? hint;
  final ValueChanged<String> onChanged;

  @override
  State<AiRequestField> createState() => _AiRequestFieldState();
}

class _AiRequestFieldState extends State<AiRequestField> {
  late final _controller = TextEditingController(text: widget.initial);

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => TextField(
    controller: _controller,
    maxLength: aiRequestMaxChars,
    minLines: 1,
    maxLines: 3,
    textInputAction: TextInputAction.done,
    onChanged: widget.onChanged,
    decoration: InputDecoration(
      isDense: true,
      filled: true,
      fillColor: AppTheme.surface,
      hintText: widget.hint ?? context.l10n.sceneCaptionsFocusHint,
      border: OutlineInputBorder(
        borderRadius: BorderRadius.circular(AppRadius.m),
        borderSide: BorderSide.none,
      ),
    ),
  );
}

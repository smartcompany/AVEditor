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
    this.title,
    this.note,
    required this.onChanged,
  });

  final String initial;

  /// An example; null = one for captions.
  final String? hint;

  /// Stands in the field's own card, above what is typed; null = a plain
  /// field with its name elsewhere on the page.
  final String? title;

  /// Below what is typed, with a [title] only.
  final String? note;
  final ValueChanged<String> onChanged;

  @override
  State<AiRequestField> createState() => _AiRequestFieldState();
}

class _AiRequestFieldState extends State<AiRequestField> {
  late final _controller = TextEditingController(text: widget.initial);

  final _focus = FocusNode();

  @override
  void dispose() {
    _focus.dispose();
    _controller.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final title = widget.title;
    final hint = widget.hint ?? context.l10n.sceneCaptionsFocusHint;
    if (title == null) {
      return _field(
        InputDecoration(
          isDense: true,
          filled: true,
          fillColor: AppTheme.surface,
          hintText: hint,
          border: OutlineInputBorder(
            borderRadius: BorderRadius.circular(AppRadius.m),
            borderSide: BorderSide.none,
          ),
        ),
      );
    }
    return Material(
      color: AppTheme.surface,
      borderRadius: BorderRadius.circular(AppRadius.l),
      child: InkWell(
        onTap: _focus.requestFocus,
        borderRadius: BorderRadius.circular(AppRadius.l),
        child: Padding(
          padding: const EdgeInsets.all(AppSpace.l),
          child: Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              ShaderMask(
                blendMode: BlendMode.srcIn,
                shaderCallback: AppTheme.magic.createShader,
                child: const Icon(Icons.chat_bubble_outline_rounded, size: 22),
              ),
              const SizedBox(width: 14),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    Text(
                      title,
                      style: AppType.body.copyWith(fontWeight: FontWeight.w500),
                    ),
                    const SizedBox(height: AppSpace.xs),
                    _field(
                      InputDecoration.collapsed(
                        hintText: hint,
                        hintStyle: AppType.body.copyWith(color: AppTheme.muted),
                      ),
                      countsWhenTyped: true,
                    ),
                    if (widget.note case final note?) ...[
                      const SizedBox(height: AppSpace.xs),
                      Text(note, style: AppType.caption.copyWith(fontSize: 12)),
                    ],
                  ],
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }

  Widget _field(InputDecoration decoration, {bool countsWhenTyped = false}) =>
      TextField(
        controller: _controller,
        focusNode: _focus,
        maxLength: aiRequestMaxChars,
        minLines: 1,
        maxLines: 3,
        textInputAction: TextInputAction.done,
        onChanged: widget.onChanged,
        decoration: decoration,
        buildCounter: countsWhenTyped
            ? (
                context, {
                required currentLength,
                required isFocused,
                required maxLength,
              }) => currentLength == 0
                  ? null
                  : Text('$currentLength/$maxLength', style: AppType.micro)
            : null,
      );
}

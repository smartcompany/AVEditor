import 'dart:async';

import 'package:aveditor/theme/app_theme.dart';
import 'package:flutter/material.dart';

/// Small stepper button: one step per tap, and steps on while held.
class RepeatIconButton extends StatefulWidget {
  const RepeatIconButton({
    super.key,
    required this.icon,
    required this.tooltip,
    required this.onPressed,
  });

  final IconData icon;

  /// Read by screen readers; a long press is taken by the repeating.
  final String tooltip;
  final VoidCallback onPressed;

  @override
  State<RepeatIconButton> createState() => _RepeatIconButtonState();
}

class _RepeatIconButtonState extends State<RepeatIconButton> {
  static const _interval = Duration(milliseconds: 80);

  Timer? _repeat;

  void _stop() {
    _repeat?.cancel();
    _repeat = null;
  }

  @override
  void dispose() {
    _stop();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return Semantics(
      button: true,
      label: widget.tooltip,
      child: GestureDetector(
        behavior: HitTestBehavior.opaque,
        onTap: widget.onPressed,
        onLongPressStart: (_) =>
            _repeat = Timer.periodic(_interval, (_) => widget.onPressed()),
        onLongPressEnd: (_) => _stop(),
        onLongPressCancel: _stop,
        child: SizedBox(
          width: 36,
          height: 44,
          child: Icon(widget.icon, size: 20, color: AppTheme.ink),
        ),
      ),
    );
  }
}

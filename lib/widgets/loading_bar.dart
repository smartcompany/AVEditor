import 'dart:async';

import 'package:aveditor/theme/app_theme.dart';
import 'package:flutter/material.dart';

/// A bar that runs until something from the server is here.
class LoadingBar extends StatelessWidget {
  const LoadingBar({super.key});

  @override
  Widget build(BuildContext context) => SizedBox(
    width: 160,
    child: ClipRRect(
      borderRadius: BorderRadius.circular(AppRadius.l),
      child: const LinearProgressIndicator(minHeight: 4),
    ),
  );
}

/// Waits for [work] with a bar over the screen that keeps taps away. What is
/// here already shows nothing: the bar only comes after a moment.
Future<T> whileLoading<T>(BuildContext context, Future<T> work) async {
  final navigator = Navigator.of(context, rootNavigator: true);
  DialogRoute<void>? bar;
  final timer = Timer(const Duration(milliseconds: 150), () {
    if (!context.mounted) return;
    bar = DialogRoute<void>(
      context: context,
      barrierDismissible: false,
      builder: (_) =>
          const PopScope(canPop: false, child: Center(child: LoadingBar())),
    );
    unawaited(navigator.push(bar!));
  });
  try {
    return await work;
  } finally {
    timer.cancel();
    if (bar case final route? when route.isActive) navigator.removeRoute(route);
  }
}

import 'dart:async';

import 'package:flutter/services.dart';
import 'package:flutter/widgets.dart';

/// Error code of a native export that iOS stopped because the app left the
/// screen (NativeVideoEnginePlugin.swift).
const exportInterruptedCode = 'export_interrupted';

/// Runs [export], and runs it again when iOS stopped it while the app was
/// away (phone locked, another app opened). The new run waits until the app
/// is back on screen, where the encoder may work again.
///
/// An interruption with the app on screen all along is a real failure: it is
/// thrown, so this never repeats by itself.
Future<T> retryInterruptedExport<T>(
  Future<T> Function() export, {
  required void Function(PlatformException error) onRestart,
}) async {
  while (true) {
    var away = !_onScreen;
    final lifecycle = AppLifecycleListener(onInactive: () => away = true);
    try {
      return await export();
    } on PlatformException catch (error) {
      if (error.code != exportInterruptedCode || !away) rethrow;
      await _untilOnScreen();
      onRestart(error);
    } finally {
      lifecycle.dispose();
    }
  }
}

/// Null until the system has reported a state: the app has just started.
bool get _onScreen => switch (WidgetsBinding.instance.lifecycleState) {
  null || AppLifecycleState.resumed => true,
  _ => false,
};

Future<void> _untilOnScreen() async {
  if (_onScreen) return;
  final back = Completer<void>();
  final lifecycle = AppLifecycleListener(onResume: back.complete);
  await back.future;
  lifecycle.dispose();
}

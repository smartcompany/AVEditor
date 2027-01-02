import 'dart:async';

import 'package:flutter/services.dart';
import 'package:flutter/widgets.dart';

/// Error code of a native export that iOS stopped because the app left the
/// screen (NativeVideoEnginePlugin.swift).
const exportInterruptedCode = 'export_interrupted';

/// How long iOS gets to bring its video service back before the next try. Tries
/// right after the interruption failed again within seconds.
const _recovery = Duration(seconds: 5);

/// The waits after interruptions with the app on screen; then it is a failure.
const _onScreenWaits = [_recovery, Duration(seconds: 15)];

/// Runs [export], and runs it again when iOS stopped it: because the app left
/// the screen (phone locked, another app opened), or because iOS restarted its
/// video service. The new run waits until the app is on screen, where the
/// encoder may work again, and until the service has had time to recover.
///
/// Leaving the app never counts as a failure. Interruptions with the app on
/// screen all along do: after [_onScreenWaits] the error is thrown.
///
/// [onRestart] is called before the wait; [wait] is replaced in tests.
Future<T> retryInterruptedExport<T>(
  Future<T> Function() export, {
  required void Function(PlatformException error, {required bool away})
  onRestart,
  Future<void> Function(Duration duration) wait = Future<void>.delayed,
}) async {
  var onScreenFailures = 0;
  while (true) {
    var away = !_onScreen;
    final lifecycle = AppLifecycleListener(onInactive: () => away = true);
    try {
      return await export();
    } on PlatformException catch (error) {
      if (error.code != exportInterruptedCode) rethrow;
      if (!away && onScreenFailures == _onScreenWaits.length) rethrow;
      final pause = away ? _recovery : _onScreenWaits[onScreenFailures++];
      onRestart(error, away: away);
      await _untilOnScreen();
      await wait(pause);
      await _untilOnScreen();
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

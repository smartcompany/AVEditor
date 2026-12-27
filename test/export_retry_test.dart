import 'package:aveditor/services/export_retry.dart';
import 'package:aveditor/utils/export_eta.dart';
import 'package:flutter/services.dart';
import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  final binding = TestWidgetsFlutterBinding.ensureInitialized();

  void go(List<AppLifecycleState> states) =>
      states.forEach(binding.handleAppLifecycleStateChanged);
  void leave() => go([
    AppLifecycleState.inactive,
    AppLifecycleState.hidden,
    AppLifecycleState.paused,
  ]);
  void comeBack() => go([
    AppLifecycleState.hidden,
    AppLifecycleState.inactive,
    AppLifecycleState.resumed,
  ]);

  final interrupted = PlatformException(code: exportInterruptedCode);
  setUp(() => go([AppLifecycleState.resumed]));

  test('locked during the export: runs again once the app is back', () async {
    var runs = 0;
    var restarts = 0;
    final result = retryInterruptedExport(() async {
      runs++;
      if (runs == 1) {
        leave();
        throw interrupted;
      }
      return 'done';
    }, onRestart: (_) => restarts++);
    await pumpEventQueue();
    expect(runs, 1, reason: 'the app is still away');
    comeBack();
    expect(await result, 'done');
    expect((runs, restarts), (2, 1));
  });

  test('every time the app was left, also if back before the error', () async {
    var runs = 0;
    final result = await retryInterruptedExport(() async {
      runs++;
      if (runs == 3) return 'done';
      leave();
      comeBack();
      throw interrupted;
    }, onRestart: (_) {});
    expect((result, runs), ('done', 3));
  });

  test('interrupted with the app on screen: fails', () async {
    var runs = 0;
    await expectLater(
      retryInterruptedExport(() async {
        runs++;
        throw interrupted;
      }, onRestart: (_) {}),
      throwsA(interrupted),
    );
    expect(runs, 1);
  });

  test('another error while away: fails', () async {
    final full = PlatformException(code: 'export_failed');
    await expectLater(
      retryInterruptedExport(() async {
        leave();
        throw full;
      }, onRestart: (_) {}),
      throwsA(full),
    );
  });

  test('the time left starts over with the export', () {
    final eta = ExportEta();
    Duration s(int seconds) => Duration(seconds: seconds);
    for (var t = 0; t <= 100; t++) {
      eta.add(s(t), 0.05 + t * 0.95 / 200);
    }
    expect(eta.minutesLeft(s(100)), 2);
    eta.add(s(400), 0.05);
    expect(eta.minutesLeft(s(400)), isNull);
    for (var t = 1; t <= 20; t++) {
      eta.add(s(400 + t), 0.05 + t * 0.95 / 200);
    }
    expect(eta.minutesLeft(s(420)), 3);
  });
}

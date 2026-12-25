import 'package:aveditor/services/background_task_service.dart';
import 'package:aveditor/services/background_work_bridge.dart';
import 'package:flutter/services.dart';
import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';

/// The display stays on exactly while a task runs, on its own screen or on the ring.
void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  final tasks = BackgroundTaskService.instance;
  final screenOn = <bool>[];
  Map<Object?, Object?>? begin;

  setUp(() {
    tasks.debugReset();
    tasks.host = BackgroundWorkBridge.instance;
    screenOn.clear();
    begin = null;
    TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
        .setMockMethodCallHandler(
          const MethodChannel('aveditor/background_work'),
          (call) async {
            final args = call.arguments as Map<Object?, Object?>;
            if (call.method == 'keepScreenOn') screenOn.add(args['on']! as bool);
            if (call.method == 'begin') begin = args;
            return null;
          },
        );
    TestWidgetsFlutterBinding.instance.handleAppLifecycleStateChanged(
      AppLifecycleState.resumed,
    );
  });
  tearDown(tasks.debugReset);

  test('on while exporting, off when it ends', () async {
    final id = tasks.start(BackgroundTaskKind.export);
    await pumpEventQueue();
    expect(screenOn, [true]);
    // Native refuses a begin without these.
    for (final key in ['title', 'subtitle', 'pausedTitle', 'pausedSubtitle']) {
      expect(begin![key], isA<String>(), reason: key);
    }
    tasks.finish(id);
    await pumpEventQueue();
    expect(screenOn, [true, false]);
  });

  test('off when it fails', () async {
    tasks.fail(tasks.start(BackgroundTaskKind.export));
    await pumpEventQueue();
    expect(screenOn, [true, false]);
  });

  test('stays on while the ring shows it, off when it ends', () async {
    for (final end in [tasks.finish, tasks.fail]) {
      screenOn.clear();
      final id = tasks.start(BackgroundTaskKind.youtube);
      tasks.detach(id);
      tasks.progress(id, 0.5);
      await pumpEventQueue();
      expect(screenOn, [true]);
      end(id);
      await pumpEventQueue();
      expect(screenOn, [true, false]);
    }
  });
}

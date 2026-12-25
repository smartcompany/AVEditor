import 'package:aveditor/l10n/app_localizations.dart';
import 'package:aveditor/services/background_task_service.dart';
import 'package:aveditor/theme/app_theme.dart';
import 'package:aveditor/widgets/background_task_ring.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  final tasks = BackgroundTaskService.instance;

  setUp(tasks.debugReset);

  group('BackgroundTaskService', () {
    test('host hears start, fine progress and one end', () {
      final host = _RecordingHost();
      tasks.host = host;
      final id = tasks.start(BackgroundTaskKind.youtube);
      tasks.progress(id, 0.101);
      tasks.progress(id, 0.1014); // same tenth of a percent: not passed on
      tasks.progress(id, 0.25);
      tasks.finish(id);
      tasks.fail(id); // already ended
      expect(host.events, [
        'start youtube',
        'progress 10',
        'progress 25',
        'end done',
      ]);
    });

    test('host hears a failure of a detached task', () {
      final host = _RecordingHost();
      tasks.host = host;
      final id = tasks.start(BackgroundTaskKind.export);
      tasks.detach(id);
      tasks.fail(id);
      expect(host.events.last, 'end failed');
      expect(tasks.ringTask?.state, BackgroundTaskState.failed);
    });

    test('a detached ring rebuilds per percent, the host hears more', () {
      final host = _RecordingHost();
      tasks.host = host;
      final id = tasks.start(BackgroundTaskKind.export);
      tasks.detach(id);
      var rebuilds = 0;
      void count() => rebuilds++;
      tasks.addListener(count);
      addTearDown(() => tasks.removeListener(count));
      host.events.clear();
      for (final v in [0.1001, 0.1012, 0.1023, 0.1101]) {
        tasks.progress(id, v);
      }
      expect(host.events, hasLength(4));
      expect(rebuilds, 2);
    });

    test('a task finished on its own screen leaves nothing behind', () {
      final id = tasks.start(BackgroundTaskKind.export);
      expect(tasks.isBusy, isTrue);
      expect(tasks.ringTask, isNull);
      tasks.progress(id, 0.5);
      tasks.finish(id);
      expect(tasks.task, isNull);
      expect(tasks.isBusy, isFalse);
    });

    test('a detached task stays on the ring until opened', () {
      BackgroundTask? announced;
      tasks.onDetachedEnd = (t) => announced = t;
      var opened = 0;
      final id = tasks.start(BackgroundTaskKind.youtube);
      tasks.detach(id);
      tasks.progress(id, 0.42);
      expect(tasks.ringTask?.progress, closeTo(0.42, 1e-9));
      tasks.finish(id, onOpen: () => opened++);
      expect(tasks.isBusy, isFalse);
      expect(tasks.ringTask?.state, BackgroundTaskState.done);
      expect(announced?.state, BackgroundTaskState.done);
      tasks.ringTask!.onOpen!();
      expect(opened, 1);
      tasks.dismiss(id);
      expect(tasks.task, isNull);
    });

    test('a failed detached task shows as failed; a running one stays', () {
      final id = tasks.start(BackgroundTaskKind.tiktok);
      tasks.detach(id);
      tasks.dismiss(id); // still running: ignored
      expect(tasks.ringTask, isNotNull);
      tasks.fail(id);
      expect(tasks.ringTask?.state, BackgroundTaskState.failed);
    });

    test('calls for an older task are ignored', () {
      final old = tasks.start(BackgroundTaskKind.export);
      tasks.fail(old);
      final current = tasks.start(BackgroundTaskKind.export);
      tasks.finish(old);
      tasks.progress(old, 0.9);
      expect(tasks.task?.id, current);
      expect(tasks.task?.progress, 0);
    });
  });

  Future<void> pumpApp(WidgetTester tester) => tester.pumpWidget(
    MaterialApp(
      locale: const Locale('ko'),
      theme: AppTheme.dark(),
      localizationsDelegates: AppLocalizations.localizationsDelegates,
      supportedLocales: AppLocalizations.supportedLocales,
      builder: (context, child) => Stack(
        children: [
          Positioned.fill(child: child!),
          const BackgroundTaskRing(),
        ],
      ),
      home: const Scaffold(body: SizedBox.expand()),
    ),
  );

  testWidgets('the ring shows only after its screen closed', (tester) async {
    await pumpApp(tester);
    final id = tasks.start(BackgroundTaskKind.export);
    await tester.pump();
    expect(find.byKey(const Key('background-task-ring')), findsNothing);

    tasks.detach(id);
    tasks.progress(id, 0.37);
    await tester.pump();
    expect(find.byKey(const Key('background-task-ring')), findsOneWidget);
    expect(find.text('37%'), findsOneWidget);
    final painter = tester
        .widgetList<CustomPaint>(find.byType(CustomPaint))
        .map((w) => w.painter)
        .whereType<RingProgressPainter>()
        .single;
    expect(painter.progress, closeTo(0.37, 1e-9));

    // Tap while running: says how far it is.
    await tester.tap(find.byKey(const Key('background-task-ring')));
    await tester.pump();
    expect(find.text('내보내는 중 37%'), findsOneWidget);
  });

  testWidgets('done: a snack offers to open; tapping the ring opens it', (
    tester,
  ) async {
    await pumpApp(tester);
    var opened = 0;
    final id = tasks.start(BackgroundTaskKind.export);
    tasks.detach(id);
    await tester.pump();
    tasks.finish(id, onOpen: () => opened++);
    await tester.pump();
    expect(find.text('내보내기가 끝났어요'), findsOneWidget);
    expect(find.text('열기'), findsOneWidget);
    expect(find.byIcon(Icons.check_rounded), findsOneWidget);

    await tester.tap(find.byKey(const Key('background-task-ring')));
    await tester.pump();
    expect(opened, 1);
    expect(find.byKey(const Key('background-task-ring')), findsNothing);
  });
}

class _RecordingHost implements BackgroundTaskHost {
  final events = <String>[];

  @override
  void started(BackgroundTask task) => events.add('start ${task.kind.name}');

  @override
  void progressed(BackgroundTask task) =>
      events.add('progress ${(task.progress * 100).floor()}');

  @override
  void ended(BackgroundTask task) => events.add('end ${task.state.name}');
}

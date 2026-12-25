import 'package:flutter/foundation.dart';

/// What a background task is doing (icon and texts of the floating ring).
enum BackgroundTaskKind { export, youtube, tiktok }

enum BackgroundTaskState { running, done, failed }

/// One export or upload, followed while it runs and after it ends.
@immutable
class BackgroundTask {
  const BackgroundTask({
    required this.id,
    required this.kind,
    required this.progress,
    required this.state,
    required this.detached,
    this.minutesLeft,
    this.onOpen,
  });

  final int id;
  final BackgroundTaskKind kind;

  /// 0–1 of the current step.
  final double progress;

  /// Whole minutes left, 1 meaning a minute or less; null while unknown.
  final int? minutesLeft;
  final BackgroundTaskState state;

  /// True once the screen that started it closed: only then the floating
  /// ring shows (that screen draws its own progress).
  final bool detached;

  /// Shows the result (share page, the posted video) once [state] is done.
  final VoidCallback? onOpen;

  BackgroundTask copyWith({
    double? progress,
    int? minutesLeft,
    BackgroundTaskState? state,
    bool? detached,
    VoidCallback? onOpen,
  }) => BackgroundTask(
    id: id,
    kind: kind,
    progress: progress ?? this.progress,
    minutesLeft: minutesLeft ?? this.minutesLeft,
    state: state ?? this.state,
    detached: detached ?? this.detached,
    onOpen: onOpen ?? this.onOpen,
  );
}

/// Keeps the app running in the background while a task runs and says when
/// it ended ([BackgroundWorkBridge]). None in tests.
abstract class BackgroundTaskHost {
  void started(BackgroundTask task);

  /// Called about every tenth of a percent and when the time left changes.
  void progressed(BackgroundTask task);

  /// Done or failed; [BackgroundTask.state] says which.
  void ended(BackgroundTask task);
}

/// Exports and uploads that keep going after their screen closes.
///
/// A screen calls [start] when its work begins and reports [progress]. Back
/// during the work no longer cancels it: the screen calls [detach], and the
/// app-wide ring ([BackgroundTaskRing]) takes over. [finish] / [fail] end it;
/// a detached task stays on the ring until it is opened or dismissed.
/// One task at a time: the native exporter runs one export at once.
class BackgroundTaskService extends ChangeNotifier {
  BackgroundTaskService._();

  static final BackgroundTaskService instance = BackgroundTaskService._();

  BackgroundTask? _task;
  int _nextId = 0;

  /// Called when a detached task ends, so the app can say so (snack bar).
  void Function(BackgroundTask task)? onDetachedEnd;

  BackgroundTaskHost? host;

  BackgroundTask? get task => _task;

  /// A task is running (detached or not).
  bool get isBusy => _task?.state == BackgroundTaskState.running;

  /// What the floating ring shows: a task whose screen has closed.
  BackgroundTask? get ringTask {
    final task = _task;
    return task != null && task.detached ? task : null;
  }

  /// Starts following a task; replaces an ended one. Returns its id.
  int start(BackgroundTaskKind kind) {
    final id = ++_nextId;
    _task = BackgroundTask(
      id: id,
      kind: kind,
      progress: 0,
      state: BackgroundTaskState.running,
      detached: false,
    );
    notifyListeners();
    host?.started(_task!);
    return id;
  }

  void progress(int id, double value, {int? minutesLeft}) {
    final task = _current(id);
    if (task == null || task.state != BackgroundTaskState.running) return;
    final next = value.clamp(0.0, 1.0);
    bool moved(int steps) =>
        (next * steps).floor() != (task.progress * steps).floor();
    final newTime = minutesLeft != null && minutesLeft != task.minutesLeft;
    if (!moved(1000) && !newTime) return;
    _task = task.copyWith(progress: next, minutesLeft: minutesLeft);
    // The ring moves in whole percents; fewer rebuilds.
    if (task.detached && (moved(100) || newTime)) notifyListeners();
    host?.progressed(_task!);
  }

  /// Its screen closed while it runs: the ring shows it from now on.
  void detach(int id) {
    final task = _current(id);
    if (task == null || task.detached) return;
    _task = task.copyWith(detached: true);
    notifyListeners();
  }

  /// Done. Still on screen: forgotten. Detached: the ring shows it done and
  /// [onOpen] shows the result.
  void finish(int id, {VoidCallback? onOpen}) {
    final task = _current(id);
    if (task == null || task.state != BackgroundTaskState.running) return;
    final ended = task.copyWith(
      state: BackgroundTaskState.done,
      progress: 1,
      onOpen: onOpen,
    );
    host?.ended(ended);
    if (!task.detached) {
      _task = null;
      notifyListeners();
      return;
    }
    _task = ended;
    notifyListeners();
    onDetachedEnd?.call(ended);
  }

  /// Failed or cancelled. Still on screen: forgotten (the screen says why).
  void fail(int id) {
    final task = _current(id);
    if (task == null || task.state != BackgroundTaskState.running) return;
    final ended = task.copyWith(state: BackgroundTaskState.failed);
    host?.ended(ended);
    if (!task.detached) {
      _task = null;
      notifyListeners();
      return;
    }
    _task = ended;
    notifyListeners();
    onDetachedEnd?.call(ended);
  }

  /// Takes an ended task off the ring.
  void dismiss(int id) {
    final task = _current(id);
    if (task == null || task.state == BackgroundTaskState.running) return;
    _task = null;
    notifyListeners();
  }

  BackgroundTask? _current(int id) {
    final task = _task;
    return task != null && task.id == id ? task : null;
  }

  @visibleForTesting
  void debugReset() {
    _task = null;
    onDetachedEnd = null;
    host = null;
  }
}

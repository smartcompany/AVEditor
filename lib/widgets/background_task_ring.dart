import 'dart:async';
import 'dart:math' as math;

import 'package:aveditor/l10n/app_localizations.dart';
import 'package:aveditor/services/background_task_service.dart';
import 'package:aveditor/services/background_work_bridge.dart';
import 'package:aveditor/theme/app_theme.dart';
import 'package:aveditor/utils/export_eta.dart';
import 'package:aveditor/utils/logged_snackbar.dart';
import 'package:flutter/material.dart';

/// Floating ring over every screen for an export or upload whose screen
/// closed ([BackgroundTaskService.ringTask]). It fills clockwise while the
/// task runs; done shows a check (tap opens the result), failed an alert.
/// Drag it up or down out of the way. Lives in `MaterialApp.builder`.
class BackgroundTaskRing extends StatefulWidget {
  const BackgroundTaskRing({super.key});

  static const size = 56.0;

  /// Someone still watching a task after this long is told they can leave.
  static const canLeaveAfter = Duration(seconds: 20);

  @override
  State<BackgroundTaskRing> createState() => _BackgroundTaskRingState();
}

class _BackgroundTaskRingState extends State<BackgroundTaskRing> {
  final _tasks = BackgroundTaskService.instance;

  /// Distance of the ring's bottom from the screen bottom (dragged).
  double _bottom = 150;

  Timer? _canLeaveTimer;

  /// Task [_canLeaveTimer] was started for: the hint comes once per task.
  int? _canLeaveTaskId;

  @override
  void initState() {
    super.initState();
    _tasks.addListener(_changed);
    _tasks.onDetachedEnd = _announceEnd;
  }

  @override
  void dispose() {
    _canLeaveTimer?.cancel();
    _tasks.removeListener(_changed);
    if (_tasks.onDetachedEnd == _announceEnd) _tasks.onDetachedEnd = null;
    super.dispose();
  }

  void _changed() {
    _watchForCanLeave();
    if (mounted) setState(() {});
  }

  static bool _isWatched(BackgroundTask? task) =>
      task != null &&
      task.state == BackgroundTaskState.running &&
      !task.detached;

  /// Times the task whose own screen is open; stops when it ends or its
  /// screen closes (closing says by itself that the task goes on).
  void _watchForCanLeave() {
    final task = _tasks.task;
    if (task == null || !_isWatched(task)) {
      _canLeaveTimer?.cancel();
      return;
    }
    if (task.id == _canLeaveTaskId) return;
    _canLeaveTaskId = task.id;
    _canLeaveTimer?.cancel();
    _canLeaveTimer = Timer(
      BackgroundTaskRing.canLeaveAfter,
      () => _sayCanLeave(task.id),
    );
  }

  void _sayCanLeave(int id) {
    final task = _tasks.task;
    if (!mounted || task == null || task.id != id || !_isWatched(task)) return;
    final l10n = AppLocalizations.of(context);
    ScaffoldMessenger.maybeOf(context)
      ?..hideCurrentSnackBar()
      ..showSnackBar(
        buildAppSnackBar(
          task.kind == BackgroundTaskKind.export
              ? l10n.backgroundExportCanLeave
              : l10n.backgroundUploadCanLeave,
          duration: const Duration(seconds: 6),
        ),
      );
  }

  String _endText(AppLocalizations l10n, BackgroundTask task) =>
      BackgroundWorkBridge.endText(l10n, task);

  void _announceEnd(BackgroundTask task) {
    if (!mounted) return;
    final l10n = AppLocalizations.of(context);
    final messenger = ScaffoldMessenger.maybeOf(context);
    if (messenger == null) return;
    final canOpen =
        task.state == BackgroundTaskState.done && task.onOpen != null;
    messenger
      ..hideCurrentSnackBar()
      ..showSnackBar(
        SnackBar(
          content: Text(_endText(l10n, task)),
          action: canOpen
              ? SnackBarAction(
                  label: l10n.backgroundTaskOpen,
                  onPressed: () => _open(task),
                )
              : null,
        ),
      );
  }

  static String _runningText(AppLocalizations l10n, BackgroundTask task) {
    final percent = (task.progress * 100).round();
    if (task.kind != BackgroundTaskKind.export) {
      return l10n.backgroundUploadRunning(percent);
    }
    final text = l10n.backgroundExportRunning(percent);
    final minutes = task.minutesLeft;
    return minutes == null
        ? text
        : '$text · ${exportTimeLeft(l10n, minutes)}';
  }

  void _open(BackgroundTask task) {
    final open = task.onOpen;
    _tasks.dismiss(task.id);
    open?.call();
  }

  void _tap(BackgroundTask task) {
    final l10n = AppLocalizations.of(context);
    switch (task.state) {
      case BackgroundTaskState.running:
        ScaffoldMessenger.maybeOf(context)
          ?..hideCurrentSnackBar()
          ..showSnackBar(
            SnackBar(
              content: Text(
                _runningText(l10n, task),
              ),
            ),
          );
      case BackgroundTaskState.done:
        _open(task);
      case BackgroundTaskState.failed:
        ScaffoldMessenger.maybeOf(context)
          ?..hideCurrentSnackBar()
          ..showSnackBar(SnackBar(content: Text(_endText(l10n, task))));
        _tasks.dismiss(task.id);
    }
  }

  @override
  Widget build(BuildContext context) {
    final task = _tasks.ringTask;
    if (task == null) return const SizedBox.shrink();
    final media = MediaQuery.of(context);
    final maxBottom =
        media.size.height - media.padding.top - BackgroundTaskRing.size - 8;
    final minBottom = media.padding.bottom + 8;
    final bottom = _bottom.clamp(minBottom, math.max(minBottom, maxBottom)).toDouble();
    final l10n = AppLocalizations.of(context);
    final percent = (task.progress * 100).round();
    final label = switch (task.state) {
      BackgroundTaskState.running =>
        _runningText(l10n, task),
      _ => _endText(l10n, task),
    };
    return Positioned(
      right: 12,
      bottom: bottom,
      child: Semantics(
        button: true,
        label: label,
        child: GestureDetector(
          key: const Key('background-task-ring'),
          onTap: () => _tap(task),
          onLongPress: task.state == BackgroundTaskState.running
              ? null
              : () => _tasks.dismiss(task.id),
          onVerticalDragUpdate: (d) =>
              setState(() => _bottom = bottom - d.delta.dy),
          child: _Ring(task: task, percent: percent),
        ),
      ),
    );
  }
}

class _Ring extends StatelessWidget {
  const _Ring({required this.task, required this.percent});

  final BackgroundTask task;
  final int percent;

  @override
  Widget build(BuildContext context) {
    final color = switch (task.state) {
      BackgroundTaskState.running => AppTheme.accent,
      BackgroundTaskState.done => AppTheme.success,
      BackgroundTaskState.failed => AppTheme.danger,
    };
    final Widget center = switch (task.state) {
      BackgroundTaskState.running => Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          Icon(
            task.kind == BackgroundTaskKind.export
                ? Icons.movie_creation_outlined
                : Icons.cloud_upload_outlined,
            size: 15,
            color: AppTheme.ink,
          ),
          Text(
            '$percent%',
            style: const TextStyle(
              color: AppTheme.ink,
              fontSize: 11,
              fontWeight: FontWeight.w700,
              height: 1.1,
            ),
          ),
        ],
      ),
      BackgroundTaskState.done => const Icon(
        Icons.check_rounded,
        color: AppTheme.success,
        size: 26,
      ),
      BackgroundTaskState.failed => const Icon(
        Icons.error_outline_rounded,
        color: AppTheme.danger,
        size: 26,
      ),
    };
    return Material(
      color: AppTheme.surfaceElevated,
      shape: const CircleBorder(),
      elevation: 6,
      child: SizedBox.square(
        dimension: BackgroundTaskRing.size,
        child: CustomPaint(
          painter: RingProgressPainter(
            progress: task.state == BackgroundTaskState.running
                ? task.progress
                : 1,
            color: color,
          ),
          child: Center(child: center),
        ),
      ),
    );
  }
}

/// A track circle with an arc from 12 o'clock, clockwise, for [progress].
class RingProgressPainter extends CustomPainter {
  const RingProgressPainter({required this.progress, required this.color});

  final double progress;
  final Color color;

  static const _stroke = 4.0;

  @override
  void paint(Canvas canvas, Size size) {
    final rect = Offset.zero & size;
    final circle = rect.deflate(_stroke / 2 + 3);
    canvas.drawArc(
      circle,
      0,
      math.pi * 2,
      false,
      Paint()
        ..style = PaintingStyle.stroke
        ..strokeWidth = _stroke
        ..color = AppTheme.ink.withValues(alpha: 0.14),
    );
    final sweep = math.pi * 2 * progress.clamp(0.0, 1.0);
    if (sweep <= 0) return;
    canvas.drawArc(
      circle,
      -math.pi / 2,
      sweep,
      false,
      Paint()
        ..style = PaintingStyle.stroke
        ..strokeWidth = _stroke
        ..strokeCap = StrokeCap.round
        ..color = color,
    );
  }

  @override
  bool shouldRepaint(RingProgressPainter old) =>
      old.progress != progress || old.color != color;
}

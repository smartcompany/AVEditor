import 'dart:typed_data';

import 'package:aveditor/services/video_filmstrip_cache.dart';
import 'package:aveditor/widgets/trim_range_frame.dart';
import 'package:aveditor/widgets/video_thumbnail_scrubber.dart';
import 'package:flutter/gestures.dart';
import 'package:flutter/material.dart';
import 'package:video_player/video_player.dart';

/// Photos-style trim bar: a filmstrip framed by a yellow range with a handle
/// at each end, and a playhead. Dragging a handle reports the new range;
/// tapping or dragging inside the frame seeks [player].
class VideoTrimBar extends StatefulWidget {
  const VideoTrimBar({
    super.key,
    required this.player,
    required this.videoPath,
    required this.start,
    required this.end,
    required this.onChanged,
    this.onHandleDragStart,
    this.onHandleDragEnd,
    this.frameCount = 10,
    this.height = 56,
    this.removes = false,
  });

  final VideoPlayerController player;
  final String videoPath;
  final Duration start;
  final Duration end;

  /// New range while a handle moves (already clamped).
  final void Function(Duration start, Duration end) onChanged;
  final VoidCallback? onHandleDragStart;

  /// [startHandle] tells which end was moved last.
  final void Function({required bool startHandle})? onHandleDragEnd;
  final int frameCount;
  final double height;

  /// The range is cut out instead of kept; the playhead then goes anywhere.
  final bool removes;

  static const handleWidth = TrimRangeFrame.handleWidth;

  /// Shortest range a trim may leave.
  static const minLength = Duration(milliseconds: 500);

  /// [start]..[end] kept inside the clip and at least [minLength] apart
  /// (or the whole clip when it is shorter than that). The end that moved
  /// ([movedStart]) gives way.
  static ({Duration start, Duration end}) clampRange(
    Duration start,
    Duration end,
    Duration duration, {
    required bool movedStart,
  }) {
    if (duration <= Duration.zero) {
      return (start: Duration.zero, end: Duration.zero);
    }
    final gap = duration < minLength ? duration : minLength;
    Duration clamp(Duration v, Duration lo, Duration hi) =>
        v < lo ? lo : (v > hi ? hi : v);
    if (movedStart) {
      final e = clamp(end, gap, duration);
      return (start: clamp(start, Duration.zero, e - gap), end: e);
    }
    final s = clamp(start, Duration.zero, duration - gap);
    return (start: s, end: clamp(end, s + gap, duration));
  }

  @override
  State<VideoTrimBar> createState() => _VideoTrimBarState();
}

enum _Drag { start, end, seek }

class _VideoTrimBarState extends State<VideoTrimBar> {
  late List<Uint8List?> _frames = List.filled(widget.frameCount, null);
  var _loadGen = 0;
  _Drag? _drag;

  /// From the finger to the end it holds, so the end doesn't jump to it.
  var _gripOffset = 0.0;

  Duration get _duration => widget.player.value.duration;

  @override
  void initState() {
    super.initState();
    widget.player.addListener(_onPlayer);
    _loadFrames();
  }

  @override
  void didUpdateWidget(covariant VideoTrimBar oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.player != widget.player) {
      oldWidget.player.removeListener(_onPlayer);
      widget.player.addListener(_onPlayer);
    }
    if (oldWidget.videoPath != widget.videoPath) {
      _frames = List.filled(widget.frameCount, null);
      _loadFrames();
    }
  }

  @override
  void dispose() {
    widget.player.removeListener(_onPlayer);
    super.dispose();
  }

  void _onPlayer() {
    if (!mounted) return;
    setState(() {});
    if (_duration > Duration.zero && !_frames.any((f) => f != null)) {
      _loadFrames();
    }
  }

  Future<void> _loadFrames() async {
    final path = widget.videoPath;
    final times = VideoThumbnailScrubber.frameTimesMs(
      _duration,
      widget.frameCount,
    );
    if (times.isEmpty) return;
    final gen = ++_loadGen;
    await VideoFilmstripCache.instance.loadTimes(
      video: path,
      timesMs: times,
      maxHeight: VideoFilmstripCache.stripMaxHeight,
      quality: VideoFilmstripCache.stripQuality,
      concurrency: 4,
      onFrame: (index, bytes) {
        if (!mounted || gen != _loadGen || path != widget.videoPath) return;
        setState(() => _frames[index] = bytes);
      },
    );
  }

  double _xOf(Duration t, double stripWidth) {
    final total = _duration.inMicroseconds;
    if (total <= 0) return 0;
    return stripWidth * (t.inMicroseconds / total).clamp(0.0, 1.0);
  }

  Duration _timeAt(double dx, double stripWidth) =>
      VideoThumbnailScrubber.positionAt(dx, stripWidth, _duration);

  void _onDragStart(double dx, double stripWidth) {
    final x = dx - VideoTrimBar.handleWidth;
    final startX = _xOf(widget.start, stripWidth);
    final endX = _xOf(widget.end, stripWidth);
    var grip = TrimRangeFrame.gripAt(x, startX: startX, endX: endX);
    // Nothing to see outside a kept range: a drag there brings its end.
    if (!widget.removes && x < startX) grip = true;
    if (!widget.removes && x > endX) grip = false;
    if (grip == null) {
      _drag = _Drag.seek;
      return;
    }
    _drag = grip ? _Drag.start : _Drag.end;
    _gripOffset = (grip ? startX : endX) - x;
    widget.onHandleDragStart?.call();
  }

  void _onDragUpdate(double dx, double stripWidth) {
    final x = dx - VideoTrimBar.handleWidth;
    switch (_drag) {
      case _Drag.start:
        final r = VideoTrimBar.clampRange(
          _timeAt(x + _gripOffset, stripWidth),
          widget.end,
          _duration,
          movedStart: true,
        );
        widget.onChanged(r.start, r.end);
        widget.player.seekTo(r.start);
      case _Drag.end:
        final r = VideoTrimBar.clampRange(
          widget.start,
          _timeAt(x + _gripOffset, stripWidth),
          _duration,
          movedStart: false,
        );
        widget.onChanged(r.start, r.end);
        widget.player.seekTo(r.end);
      case _Drag.seek:
        _seek(dx, stripWidth);
      case null:
        break;
    }
  }

  void _seek(double dx, double stripWidth) {
    final t = _timeAt(dx - VideoTrimBar.handleWidth, stripWidth);
    final inside = t < widget.start
        ? widget.start
        : (t > widget.end ? widget.end : t);
    widget.player.seekTo(widget.removes ? t : inside);
  }

  void _onDragEnd() {
    final drag = _drag;
    _drag = null;
    if (drag == _Drag.start || drag == _Drag.end) {
      widget.onHandleDragEnd?.call(startHandle: drag == _Drag.start);
    }
  }

  double _part(Duration t) => _xOf(t, 1);

  @override
  Widget build(BuildContext context) {
    return SizedBox(
      height: widget.height,
      child: LayoutBuilder(
        builder: (context, constraints) {
          final stripWidth = TrimRangeFrame.stripWidth(constraints.maxWidth);
          return GestureDetector(
            behavior: HitTestBehavior.opaque,
            // Where the finger went down tells what it holds, not where it was
            // once the drag was recognised: that is often past the grip.
            dragStartBehavior: DragStartBehavior.down,
            onHorizontalDragStart: (d) =>
                _onDragStart(d.localPosition.dx, stripWidth),
            onHorizontalDragUpdate: (d) =>
                _onDragUpdate(d.localPosition.dx, stripWidth),
            onHorizontalDragEnd: (_) => _onDragEnd(),
            onHorizontalDragCancel: _onDragEnd,
            // On release: a finger on its way to drag an end must not seek.
            onTapUp: (d) => _seek(d.localPosition.dx, stripWidth),
            child: TrimRangeFrame(
              start: _part(widget.start),
              end: _part(widget.end),
              removes: widget.removes,
              playhead: _part(widget.player.value.position),
              strip: Row(
                children: [
                  for (final frame in _frames)
                    Expanded(
                      child: frame == null
                          ? const ColoredBox(color: Colors.white10)
                          : Image.memory(
                              frame,
                              fit: BoxFit.cover,
                              gaplessPlayback: true,
                              height: double.infinity,
                            ),
                    ),
                ],
              ),
            ),
          );
        },
      ),
    );
  }
}

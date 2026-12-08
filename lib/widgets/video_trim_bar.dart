import 'dart:typed_data';

import 'package:aveditor/services/video_filmstrip_cache.dart';
import 'package:aveditor/widgets/video_thumbnail_scrubber.dart';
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

  static const handleWidth = 18.0;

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
  static const _frameColor = Color(0xFFFFC400);

  late List<Uint8List?> _frames = List.filled(widget.frameCount, null);
  var _loadGen = 0;
  _Drag? _drag;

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

  void _onDragStart(Offset local, double stripWidth) {
    final dx = local.dx - VideoTrimBar.handleWidth;
    final startX = _xOf(widget.start, stripWidth);
    final endX = _xOf(widget.end, stripWidth);
    const grab = VideoTrimBar.handleWidth * 1.5;
    if ((dx - startX).abs() <= grab && dx <= (startX + endX) / 2) {
      _drag = _Drag.start;
    } else if ((dx - endX).abs() <= grab) {
      _drag = _Drag.end;
    } else {
      _drag = _Drag.seek;
    }
    if (_drag != _Drag.seek) widget.onHandleDragStart?.call();
    _onDragUpdate(local, stripWidth);
  }

  void _onDragUpdate(Offset local, double stripWidth) {
    final t = _timeAt(local.dx - VideoTrimBar.handleWidth, stripWidth);
    switch (_drag) {
      case _Drag.start:
        final r = VideoTrimBar.clampRange(
          t,
          widget.end,
          _duration,
          movedStart: true,
        );
        widget.onChanged(r.start, r.end);
        widget.player.seekTo(r.start);
      case _Drag.end:
        final r = VideoTrimBar.clampRange(
          widget.start,
          t,
          _duration,
          movedStart: false,
        );
        widget.onChanged(r.start, r.end);
        widget.player.seekTo(r.end);
      case _Drag.seek:
        final inside = t < widget.start
            ? widget.start
            : (t > widget.end ? widget.end : t);
        widget.player.seekTo(inside);
      case null:
        break;
    }
  }

  void _onDragEnd() {
    final drag = _drag;
    _drag = null;
    if (drag == _Drag.start || drag == _Drag.end) {
      widget.onHandleDragEnd?.call(startHandle: drag == _Drag.start);
    }
  }

  @override
  Widget build(BuildContext context) {
    const hw = VideoTrimBar.handleWidth;
    return SizedBox(
      height: widget.height,
      child: LayoutBuilder(
        builder: (context, constraints) {
          final stripWidth = (constraints.maxWidth - hw * 2).clamp(
            1.0,
            double.infinity,
          );
          final startX = _xOf(widget.start, stripWidth);
          final endX = _xOf(widget.end, stripWidth);
          final playX = _xOf(widget.player.value.position, stripWidth);
          return GestureDetector(
            behavior: HitTestBehavior.opaque,
            onHorizontalDragStart: (d) =>
                _onDragStart(d.localPosition, stripWidth),
            onHorizontalDragUpdate: (d) =>
                _onDragUpdate(d.localPosition, stripWidth),
            onHorizontalDragEnd: (_) => _onDragEnd(),
            onTapDown: (d) {
              _drag = _Drag.seek;
              _onDragUpdate(d.localPosition, stripWidth);
              _drag = null;
            },
            child: Stack(
              clipBehavior: Clip.none,
              children: [
                // Filmstrip.
                Positioned(
                  left: hw,
                  width: stripWidth,
                  top: 4,
                  bottom: 4,
                  child: ClipRRect(
                    borderRadius: BorderRadius.circular(4),
                    child: Row(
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
                ),
                // Dim what is trimmed away.
                Positioned(
                  left: hw,
                  width: startX,
                  top: 4,
                  bottom: 4,
                  child: const ColoredBox(color: Colors.black54),
                ),
                Positioned(
                  left: hw + endX,
                  width: stripWidth - endX,
                  top: 4,
                  bottom: 4,
                  child: const ColoredBox(color: Colors.black54),
                ),
                // Yellow frame with a grip at each end.
                Positioned(
                  left: startX,
                  width: endX - startX + hw * 2,
                  top: 0,
                  bottom: 0,
                  child: IgnorePointer(
                    child: Container(
                      decoration: BoxDecoration(
                        border: Border.symmetric(
                          horizontal: const BorderSide(
                            color: _frameColor,
                            width: 4,
                          ),
                          vertical: BorderSide.none,
                        ),
                        borderRadius: BorderRadius.circular(6),
                      ),
                      child: Row(
                        children: [
                          _grip(left: true),
                          const Spacer(),
                          _grip(left: false),
                        ],
                      ),
                    ),
                  ),
                ),
                // Playhead.
                Positioned(
                  left: hw + playX - 1.5,
                  top: 0,
                  bottom: 0,
                  width: 3,
                  child: IgnorePointer(
                    child: DecoratedBox(
                      decoration: BoxDecoration(
                        color: Colors.white,
                        borderRadius: BorderRadius.circular(2),
                        boxShadow: const [
                          BoxShadow(color: Colors.black45, blurRadius: 2),
                        ],
                      ),
                    ),
                  ),
                ),
              ],
            ),
          );
        },
      ),
    );
  }

  Widget _grip({required bool left}) {
    return Container(
      width: VideoTrimBar.handleWidth,
      decoration: BoxDecoration(
        color: _frameColor,
        borderRadius: BorderRadius.horizontal(
          left: left ? const Radius.circular(6) : Radius.zero,
          right: left ? Radius.zero : const Radius.circular(6),
        ),
      ),
      child: Icon(
        left ? Icons.chevron_left_rounded : Icons.chevron_right_rounded,
        color: Colors.black87,
        size: 18,
      ),
    );
  }
}

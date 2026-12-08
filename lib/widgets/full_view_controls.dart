import 'dart:io';
import 'dart:typed_data';

import 'package:aveditor/services/video_filmstrip_cache.dart';
import 'package:aveditor/theme/app_theme.dart';
import 'package:aveditor/utils/duration_format.dart';
import 'package:flutter/material.dart';

/// One filmstrip frame: a video at [timeMs], or a still image.
@immutable
class FullViewFrame {
  const FullViewFrame({
    required this.path,
    required this.timeMs,
    this.isImage = false,
  });

  final String path;
  final int timeMs;
  final bool isImage;

  @override
  bool operator ==(Object other) =>
      other is FullViewFrame &&
      other.path == path &&
      other.timeMs == timeMs &&
      other.isImage == isImage;

  @override
  int get hashCode => Object.hash(path, timeMs, isImage);
}

/// Player chrome over the full-view preview: a play / pause button in the
/// middle and a filmstrip seek line at the bottom. The editor shows it on a
/// tap and fades it out after a quiet spell, like a regular video player.
class FullViewControls extends StatefulWidget {
  const FullViewControls({
    super.key,
    required this.visible,
    required this.playing,
    required this.position,
    required this.duration,
    required this.frames,
    required this.onTogglePlay,
    required this.onSeek,
    required this.onSeekEnd,
    required this.onInteraction,
    required this.onDismiss,
  });

  final bool visible;
  final bool playing;
  final Duration position;
  final Duration duration;

  /// Equal slices of the sequence, left to right.
  final List<FullViewFrame> frames;
  final VoidCallback onTogglePlay;
  final ValueChanged<Duration> onSeek;
  final VoidCallback onSeekEnd;

  /// Any touch on the chrome; keeps it up a little longer.
  final VoidCallback onInteraction;

  /// Tap outside the buttons hides the chrome.
  final VoidCallback onDismiss;

  @override
  State<FullViewControls> createState() => _FullViewControlsState();
}

class _FullViewControlsState extends State<FullViewControls> {
  final Map<FullViewFrame, Uint8List?> _thumbs = {};
  Duration? _dragPosition;

  @override
  void initState() {
    super.initState();
    _loadThumbs();
  }

  @override
  void didUpdateWidget(covariant FullViewControls oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (!_sameFrames(oldWidget.frames, widget.frames)) _loadThumbs();
  }

  static bool _sameFrames(List<FullViewFrame> a, List<FullViewFrame> b) {
    if (a.length != b.length) return false;
    for (var i = 0; i < a.length; i++) {
      if (a[i] != b[i]) return false;
    }
    return true;
  }

  /// One native decoder session per source file (keyframe tiles).
  Future<void> _loadThumbs() async {
    final byPath = <String, List<FullViewFrame>>{};
    for (final frame in widget.frames) {
      if (frame.isImage || _thumbs.containsKey(frame)) continue;
      _thumbs[frame] = null;
      (byPath[frame.path] ??= []).add(frame);
    }
    for (final entry in byPath.entries) {
      final frames = entry.value;
      await VideoFilmstripCache.instance.loadTimes(
        video: entry.key,
        timesMs: [for (final f in frames) f.timeMs],
        maxHeight: VideoFilmstripCache.stripMaxHeight,
        quality: VideoFilmstripCache.stripQuality,
        concurrency: 2,
        onFrame: (index, bytes) {
          if (!mounted) return;
          setState(() => _thumbs[frames[index]] = bytes);
        },
      );
      if (!mounted) return;
    }
  }

  Duration _timeAt(double dx, double width) {
    final total = widget.duration.inMicroseconds;
    if (width <= 0 || total <= 0) return Duration.zero;
    final f = (dx / width).clamp(0.0, 1.0);
    return Duration(microseconds: (total * f).round());
  }

  void _seekAt(double dx, double width) {
    final t = _timeAt(dx, width);
    setState(() => _dragPosition = t);
    widget.onInteraction();
    widget.onSeek(t);
  }

  void _endSeek() {
    setState(() => _dragPosition = null);
    widget.onSeekEnd();
  }

  @override
  Widget build(BuildContext context) {
    final position = _dragPosition ?? widget.position;
    return IgnorePointer(
      ignoring: !widget.visible,
      child: AnimatedOpacity(
        opacity: widget.visible ? 1 : 0,
        duration: const Duration(milliseconds: 220),
        child: GestureDetector(
          behavior: HitTestBehavior.opaque,
          onTap: widget.onDismiss,
          child: DecoratedBox(
            decoration: const BoxDecoration(
              gradient: LinearGradient(
                begin: Alignment.topCenter,
                end: Alignment.bottomCenter,
                colors: [Colors.transparent, Colors.black54],
                stops: [0.55, 1],
              ),
            ),
            child: Stack(
              children: [
                Center(
                  child: Material(
                    color: Colors.black.withValues(alpha: 0.45),
                    shape: const CircleBorder(),
                    child: InkWell(
                      customBorder: const CircleBorder(),
                      onTap: () {
                        widget.onInteraction();
                        widget.onTogglePlay();
                      },
                      child: Padding(
                        padding: const EdgeInsets.all(14),
                        child: Icon(
                          widget.playing
                              ? Icons.pause_rounded
                              : Icons.play_arrow_rounded,
                          color: Colors.white,
                          size: 44,
                        ),
                      ),
                    ),
                  ),
                ),
                Positioned(
                  left: 16,
                  right: 16,
                  bottom: 16,
                  child: Column(
                    mainAxisSize: MainAxisSize.min,
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      Text(
                        '${formatDuration(position)} / '
                        '${formatDuration(widget.duration)}',
                        style: const TextStyle(
                          color: Colors.white,
                          fontSize: 13,
                          fontWeight: FontWeight.w600,
                          fontFeatures: [FontFeature.tabularFigures()],
                          shadows: [Shadow(blurRadius: 3)],
                        ),
                      ),
                      const SizedBox(height: 6),
                      LayoutBuilder(
                        builder: (context, constraints) {
                          final width = constraints.maxWidth;
                          final total = widget.duration.inMicroseconds;
                          final playX = total <= 0
                              ? 0.0
                              : width *
                                    (position.inMicroseconds / total).clamp(
                                      0.0,
                                      1.0,
                                    );
                          return GestureDetector(
                            behavior: HitTestBehavior.opaque,
                            onTapDown: (d) =>
                                _seekAt(d.localPosition.dx, width),
                            onTapUp: (_) => _endSeek(),
                            onHorizontalDragStart: (d) =>
                                _seekAt(d.localPosition.dx, width),
                            onHorizontalDragUpdate: (d) =>
                                _seekAt(d.localPosition.dx, width),
                            onHorizontalDragEnd: (_) => _endSeek(),
                            child: SizedBox(
                              height: 44,
                              child: Stack(
                                clipBehavior: Clip.none,
                                children: [
                                  Positioned.fill(
                                    child: ClipRRect(
                                      borderRadius: BorderRadius.circular(6),
                                      child: Row(
                                        children: [
                                          for (final frame in widget.frames)
                                            Expanded(child: _thumb(frame)),
                                        ],
                                      ),
                                    ),
                                  ),
                                  // Played part tinted.
                                  Positioned(
                                    left: 0,
                                    top: 0,
                                    bottom: 0,
                                    width: playX,
                                    child: DecoratedBox(
                                      decoration: BoxDecoration(
                                        color: AppTheme.accent.withValues(
                                          alpha: 0.25,
                                        ),
                                        borderRadius:
                                            const BorderRadius.horizontal(
                                              left: Radius.circular(6),
                                            ),
                                      ),
                                    ),
                                  ),
                                  Positioned(
                                    left: playX - 2,
                                    top: -4,
                                    bottom: -4,
                                    width: 4,
                                    child: DecoratedBox(
                                      decoration: BoxDecoration(
                                        color: Colors.white,
                                        borderRadius: BorderRadius.circular(2),
                                        boxShadow: const [
                                          BoxShadow(
                                            color: Colors.black54,
                                            blurRadius: 3,
                                          ),
                                        ],
                                      ),
                                    ),
                                  ),
                                ],
                              ),
                            ),
                          );
                        },
                      ),
                    ],
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }

  Widget _thumb(FullViewFrame frame) {
    if (frame.isImage) {
      return Image.file(
        File(frame.path),
        fit: BoxFit.cover,
        height: double.infinity,
        cacheHeight: VideoFilmstripCache.stripMaxHeight,
        errorBuilder: (_, _, _) => const ColoredBox(color: Colors.white10),
      );
    }
    final bytes = _thumbs[frame];
    if (bytes == null) return const ColoredBox(color: Colors.white10);
    return Image.memory(
      bytes,
      fit: BoxFit.cover,
      height: double.infinity,
      gaplessPlayback: true,
    );
  }
}

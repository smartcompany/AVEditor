import 'dart:io';
import 'dart:typed_data';

import 'package:aveditor/services/video_filmstrip_cache.dart';
import 'package:aveditor/theme/app_theme.dart';
import 'package:flutter/material.dart';
import 'package:video_player/video_player.dart';

/// Filmstrip of frames from [videoPath] with a playhead. Tap or drag to seek
/// [player]; playback pauses on touch and stays paused after release.
///
/// Frames come from [VideoFilmstripCache] so the YouTube thumbnail strip can
/// reuse tiles already decoded on this scrubber.
class VideoThumbnailScrubber extends StatefulWidget {
  const VideoThumbnailScrubber({
    super.key,
    required this.player,
    required this.videoPath,
    this.frameCount = 10,
    this.height = 52,
  });

  final VideoPlayerController player;
  final String videoPath;
  final int frameCount;
  final double height;

  /// Position for a touch at [dx] on a strip [width] wide.
  static Duration positionAt(double dx, double width, Duration duration) {
    if (width <= 0 || duration <= Duration.zero) return Duration.zero;
    final fraction = (dx / width).clamp(0.0, 1.0);
    return Duration(microseconds: (duration.inMicroseconds * fraction).round());
  }

  /// Times to grab, one at the middle of each equal slice.
  static List<int> frameTimesMs(Duration duration, int count) {
    if (count <= 0 || duration <= Duration.zero) return const [];
    final ms = duration.inMilliseconds;
    return [for (var i = 0; i < count; i++) ((i + 0.5) * ms / count).round()];
  }

  @override
  State<VideoThumbnailScrubber> createState() => _VideoThumbnailScrubberState();
}

class _VideoThumbnailScrubberState extends State<VideoThumbnailScrubber> {
  late List<Uint8List?> _frames = List.filled(widget.frameCount, null);
  bool _dragging = false;
  var _loadGen = 0;

  /// Shown while dragging so the handle follows the finger even before the
  /// player reports the new position.
  Duration? _dragPosition;

  @override
  void initState() {
    super.initState();
    widget.player.addListener(_onPlayer);
    _loadFrames();
  }

  @override
  void didUpdateWidget(covariant VideoThumbnailScrubber oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.player != widget.player) {
      oldWidget.player.removeListener(_onPlayer);
      widget.player.addListener(_onPlayer);
    }
    if (oldWidget.videoPath != widget.videoPath ||
        oldWidget.frameCount != widget.frameCount) {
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
    if (widget.player.value.duration <= Duration.zero) return;
    // Only kicks off the first load once the duration is known. The player
    // ticks many times a second while playing: restarting a full decode on
    // every tick spawned dozens of MediaMetadataRetrievers on Android, which
    // starved the hardware decoder (black tiles + frozen playback).
    if (_loadStartedFor == _loadKey) return;
    _loadFrames();
  }

  String get _loadKey => '${widget.videoPath}|${widget.frameCount}';

  /// Key of the load already started (or finished) for this video.
  String? _loadStartedFor;

  Future<void> _loadFrames() async {
    final path = widget.videoPath;
    final duration = widget.player.value.duration;
    final times = VideoThumbnailScrubber.frameTimesMs(
      duration,
      widget.frameCount,
    );
    if (times.isEmpty) return;
    if (_loadStartedFor == _loadKey) return;
    _loadStartedFor = _loadKey;

    final gen = ++_loadGen;
    const maxHeight = VideoFilmstripCache.stripMaxHeight;
    const quality = VideoFilmstripCache.stripQuality;

    // Paint cache hits immediately, then fill the rest in parallel.
    for (var i = 0; i < times.length; i++) {
      final hit = VideoFilmstripCache.instance.peek(
        video: path,
        timeMs: times[i],
        maxHeight: maxHeight,
        quality: quality,
      );
      if (hit != null) _frames[i] = hit;
    }
    if (mounted && _frames.any((f) => f != null)) {
      setState(() {});
    }

    await VideoFilmstripCache.instance.loadTimes(
      video: path,
      timesMs: times,
      maxHeight: maxHeight,
      quality: quality,
      // Leave hardware decoder headroom for the playing preview on Android.
      concurrency: Platform.isAndroid ? 2 : 4,
      onFrame: (index, bytes) {
        if (!mounted || gen != _loadGen || path != widget.videoPath) return;
        setState(() => _frames[index] = bytes);
      },
    );
  }

  Future<void> _seekTo(double dx, double width) async {
    final target = VideoThumbnailScrubber.positionAt(
      dx,
      width,
      widget.player.value.duration,
    );
    setState(() => _dragPosition = target);
    await widget.player.seekTo(target);
  }

  Future<void> _startDrag() async {
    _dragging = true;
    if (widget.player.value.isPlaying) await widget.player.pause();
  }

  /// Release stays paused on the chosen frame (play button shows).
  Future<void> _endDrag() async {
    _dragging = false;
    if (mounted) setState(() => _dragPosition = null);
  }

  String _format(Duration value) {
    final minutes = value.inMinutes;
    final seconds = value.inSeconds.remainder(60).toString().padLeft(2, '0');
    return '$minutes:$seconds';
  }

  @override
  Widget build(BuildContext context) {
    return ValueListenableBuilder<VideoPlayerValue>(
      valueListenable: widget.player,
      builder: (context, value, _) {
        final duration = value.duration;
        final position = _dragPosition ?? value.position;
        final fraction = duration.inMicroseconds <= 0
            ? 0.0
            : (position.inMicroseconds / duration.inMicroseconds).clamp(
                0.0,
                1.0,
              );
        return Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            LayoutBuilder(
              builder: (context, constraints) {
                final width = constraints.maxWidth;
                return GestureDetector(
                  key: const Key('video-thumbnail-scrubber'),
                  behavior: HitTestBehavior.opaque,
                  onTapDown: (details) async {
                    // A tap is a one-point scrub: land paused, like a drag.
                    if (widget.player.value.isPlaying) {
                      await widget.player.pause();
                    }
                    await _seekTo(details.localPosition.dx, width);
                  },
                  onHorizontalDragStart: (details) async {
                    await _startDrag();
                    await _seekTo(details.localPosition.dx, width);
                  },
                  onHorizontalDragUpdate: (details) =>
                      _seekTo(details.localPosition.dx, width),
                  onHorizontalDragEnd: (_) => _endDrag(),
                  onHorizontalDragCancel: _endDrag,
                  child: SizedBox(
                    height: widget.height + 8,
                    child: Stack(
                      clipBehavior: Clip.none,
                      children: [
                        Positioned(
                          left: 0,
                          right: 0,
                          top: 4,
                          height: widget.height,
                          child: ClipRRect(
                            borderRadius: BorderRadius.circular(8),
                            child: Row(
                              children: [
                                for (final frame in _frames)
                                  Expanded(
                                    child: frame == null
                                        ? const ColoredBox(
                                            color: AppTheme.surfaceElevated,
                                          )
                                        : Image.memory(
                                            frame,
                                            fit: BoxFit.cover,
                                            height: widget.height,
                                            gaplessPlayback: true,
                                          ),
                                  ),
                              ],
                            ),
                          ),
                        ),
                        // Played part stays bright; the rest is dimmed.
                        Positioned(
                          left: width * fraction,
                          right: 0,
                          top: 4,
                          height: widget.height,
                          child: IgnorePointer(
                            child: DecoratedBox(
                              decoration: BoxDecoration(
                                color: Colors.black.withValues(alpha: 0.45),
                                borderRadius: BorderRadius.horizontal(
                                  left: fraction <= 0
                                      ? const Radius.circular(8)
                                      : Radius.zero,
                                  right: const Radius.circular(8),
                                ),
                              ),
                            ),
                          ),
                        ),
                        Positioned(
                          left: (width * fraction - 2).clamp(0.0, width - 4),
                          top: 0,
                          bottom: 0,
                          width: 4,
                          child: IgnorePointer(
                            child: DecoratedBox(
                              decoration: BoxDecoration(
                                color: Colors.white,
                                borderRadius: BorderRadius.circular(2),
                                boxShadow: const [
                                  BoxShadow(
                                    color: Colors.black54,
                                    blurRadius: 4,
                                  ),
                                ],
                              ),
                            ),
                          ),
                        ),
                      ],
                    ),
                  ),
                );
              },
            ),
            const SizedBox(height: 6),
            Row(
              children: [
                Text(
                  _format(position),
                  style: TextStyle(
                    fontSize: 12,
                    color: _dragging ? AppTheme.ink : AppTheme.muted,
                    fontFeatures: const [FontFeature.tabularFigures()],
                  ),
                ),
                const Spacer(),
                Text(
                  _format(duration),
                  style: const TextStyle(
                    fontSize: 12,
                    color: AppTheme.muted,
                    fontFeatures: [FontFeature.tabularFigures()],
                  ),
                ),
              ],
            ),
          ],
        );
      },
    );
  }
}

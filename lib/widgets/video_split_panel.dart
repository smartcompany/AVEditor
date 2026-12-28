import 'dart:async';

import 'package:aveditor/l10n/l10n_extensions.dart';
import 'package:aveditor/theme/app_theme.dart';
import 'package:aveditor/utils/duration_format.dart';
import 'package:aveditor/utils/logged_snackbar.dart';
import 'package:aveditor/utils/video_cut_plan.dart';
import 'package:aveditor/widgets/app_ui.dart';
import 'package:aveditor/widgets/repeat_icon_button.dart';
import 'package:aveditor/widgets/video_thumbnail_scrubber.dart';
import 'package:flutter/material.dart';
import 'package:video_player/video_player.dart';

/// Where to split a video: at the playhead, or every so many seconds. Each
/// point is a line on the strip and a chip that finds or removes it.
class VideoSplitPanel extends StatefulWidget {
  const VideoSplitPanel({
    super.key,
    required this.player,
    required this.videoPath,
    required this.points,
    required this.onChanged,
  });

  final VideoPlayerController player;
  final String videoPath;
  final List<Duration> points;
  final ValueChanged<List<Duration>> onChanged;

  @override
  State<VideoSplitPanel> createState() => _VideoSplitPanelState();
}

class _VideoSplitPanelState extends State<VideoSplitPanel> {
  static const _step = Duration(milliseconds: 100);
  static const _stripHeight = 52.0;

  Duration get _duration => widget.player.value.duration;

  int get _least => minSplitSeconds(_duration);

  /// Longest interval that still makes two pieces.
  int get _most => ((_duration - minCutPiece).inSeconds).clamp(_least, 1 << 31);

  /// Starts at two halves; the steps go from there.
  late int _seconds = (_duration.inMilliseconds / 2000).round().clamp(
    _least,
    _most,
  );

  void _splitHere() {
    final points = withPoint(
      widget.points,
      widget.player.value.position,
      _duration,
    );
    if (points == null) {
      return showLoggedSnackBar(context, context.l10n.splitTooShort);
    }
    widget.onChanged(points);
  }

  void _seek(Duration at) {
    unawaited(widget.player.pause());
    unawaited(widget.player.seekTo(at));
  }

  void _nudge(Duration by) {
    final at = widget.player.value.position + by;
    _seek(
      at < Duration.zero ? Duration.zero : (at > _duration ? _duration : at),
    );
  }

  void _changeInterval(int by) =>
      setState(() => _seconds = (_seconds + by).clamp(_least, _most));

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Stack(
          children: [
            VideoThumbnailScrubber(
              player: widget.player,
              videoPath: widget.videoPath,
              height: _stripHeight,
            ),
            Positioned(
              left: 0,
              right: 0,
              top: 0,
              height: _stripHeight + 8,
              child: IgnorePointer(
                child: CustomPaint(
                  painter: _PointsPainter([
                    for (final at in widget.points)
                      at.inMicroseconds / _duration.inMicroseconds,
                  ]),
                ),
              ),
            ),
          ],
        ),
        SizedBox(
          height: 44,
          child: widget.points.isEmpty
              ? null
              : Row(
                  children: [
                    Expanded(
                      child: ListView(
                        scrollDirection: Axis.horizontal,
                        children: [
                          for (final at in widget.points)
                            Padding(
                              padding: const EdgeInsets.only(right: AppSpace.s),
                              child: InputChip(
                                label: Text(formatDurationTenths(at)),
                                onPressed: () => _seek(at),
                                onDeleted: () => widget.onChanged([
                                  for (final other in widget.points)
                                    if (other != at) other,
                                ]),
                              ),
                            ),
                        ],
                      ),
                    ),
                    TextButton(
                      key: const Key('video-split-clear'),
                      onPressed: () => widget.onChanged(const []),
                      child: Text(l10n.videoCutSplitClear),
                    ),
                  ],
                ),
        ),
        const SizedBox(height: AppSpace.s),
        Row(
          children: [
            RepeatIconButton(
              icon: Icons.remove_rounded,
              tooltip: l10n.videoCutEarlier,
              onPressed: () => _nudge(-_step),
            ),
            ValueListenableBuilder(
              valueListenable: widget.player,
              builder: (_, value, _) => SizedBox(
                width: 64,
                child: OneLineText(
                  formatDurationTenths(value.position),
                  style: AppType.body,
                ),
              ),
            ),
            RepeatIconButton(
              icon: Icons.add_rounded,
              tooltip: l10n.videoCutLater,
              onPressed: () => _nudge(_step),
            ),
            const SizedBox(width: AppSpace.s),
            Expanded(
              child: OutlinedButton(
                key: const Key('video-split-here'),
                onPressed: _splitHere,
                child: OneLineText(l10n.videoCutSplitHere),
              ),
            ),
          ],
        ),
        const SizedBox(height: AppSpace.s),
        Row(
          children: [
            RepeatIconButton(
              icon: Icons.remove_rounded,
              tooltip: l10n.videoCutSplitShorter,
              onPressed: () => _changeInterval(-1),
            ),
            SizedBox(
              width: 64,
              child: OneLineText(
                formatDuration(Duration(seconds: _seconds)),
                style: AppType.body,
              ),
            ),
            RepeatIconButton(
              icon: Icons.add_rounded,
              tooltip: l10n.videoCutSplitLonger,
              onPressed: () => _changeInterval(1),
            ),
            const SizedBox(width: AppSpace.s),
            Expanded(
              child: OutlinedButton(
                key: const Key('video-split-every'),
                onPressed: () => widget.onChanged(
                  pointsEvery(Duration(seconds: _seconds), _duration),
                ),
                child: OneLineText(l10n.videoCutSplitEvery(_seconds)),
              ),
            ),
          ],
        ),
      ],
    );
  }
}

class _PointsPainter extends CustomPainter {
  const _PointsPainter(this.points);

  /// Parts of the width, 0–1.
  final List<double> points;

  @override
  void paint(Canvas canvas, Size size) {
    final line = Paint()
      ..color = AppTheme.accent
      ..strokeWidth = 3
      ..strokeCap = StrokeCap.round;
    for (final at in points) {
      final x = size.width * at;
      canvas.drawLine(Offset(x, 2), Offset(x, size.height - 2), line);
    }
  }

  @override
  bool shouldRepaint(_PointsPainter old) => old.points != points;
}

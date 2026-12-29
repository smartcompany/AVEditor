import 'package:aveditor/l10n/l10n_extensions.dart';
import 'package:aveditor/theme/app_theme.dart';
import 'package:aveditor/utils/video_cut_plan.dart';
import 'package:aveditor/widgets/app_ui.dart';
import 'package:aveditor/widgets/split_points_painter.dart';
import 'package:aveditor/widgets/trim_range_frame.dart';
import 'package:flutter/material.dart';

/// What each way to cut does, shown on a made-up video of six numbered
/// scenes: the bar is cut as the user would do it, then what gets saved
/// comes out below. Plays over and over.
class VideoCutDemo extends StatefulWidget {
  const VideoCutDemo({super.key, required this.mode});

  final VideoCutMode mode;

  @override
  State<VideoCutDemo> createState() => _VideoCutDemoState();
}

class _VideoCutDemoState extends State<VideoCutDemo>
    with SingleTickerProviderStateMixin {
  static const _scenes = 6;

  /// Scenes the cuts are made at.
  static const _keepFrom = 1;
  static const _keepTo = 4;
  static const _cuts = [2, 4];

  static const _barHeight = 56.0;
  static const _resultHeight = 40.0;
  static const _gap = 8.0;

  late final _time = AnimationController(
    vsync: this,
    duration: const Duration(milliseconds: 4500),
  );
  late final _cutting = CurvedAnimation(
    parent: _time,
    curve: const Interval(0.12, 0.42, curve: Curves.easeInOut),
  );
  late final _saving = CurvedAnimation(
    parent: _time,
    curve: const Interval(0.46, 0.64, curve: Curves.easeOutCubic),
  );

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    _play();
  }

  @override
  void didUpdateWidget(covariant VideoCutDemo oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.mode != widget.mode) _play();
  }

  /// From the start; only the finished cut for people who turned motion off.
  void _play() {
    if (MediaQuery.disableAnimationsOf(context)) {
      _time.value = 1;
      return;
    }
    _time.value = 0;
    _time.repeat();
  }

  @override
  void dispose() {
    _cutting.dispose();
    _saving.dispose();
    _time.dispose();
    super.dispose();
  }

  /// What is saved: runs of scenes, first to last (not included).
  List<(int, int)> get _pieces => switch (widget.mode) {
    VideoCutMode.keep => const [(_keepFrom, _keepTo)],
    VideoCutMode.remove => [(0, _cuts.first), (_cuts.last, _scenes)],
    VideoCutMode.split => [
      (0, _cuts.first),
      (_cuts.first, _cuts.last),
      (_cuts.last, _scenes),
    ],
  };

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    // The line above says the same in words.
    return ExcludeSemantics(
      child: AnimatedBuilder(
        animation: _time,
        builder: (context, _) => Column(
          children: [
            OneLineText(l10n.videoCutExample, style: AppType.caption),
            const SizedBox(height: AppSpace.xs),
            SizedBox(height: _barHeight, child: _buildBar()),
            const SizedBox(height: AppSpace.s),
            Opacity(
              opacity: _saving.value,
              child: Column(
                children: [
                  OneLineText(
                    l10n.videoCutExampleResult,
                    style: AppType.caption,
                  ),
                  const SizedBox(height: AppSpace.xs),
                  SizedBox(height: _resultHeight, child: _buildResult()),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildBar() {
    final done = _cutting.value;
    double along(double from, int to) => from + (to / _scenes - from) * done;
    final strip = _strip(0, _scenes);
    return switch (widget.mode) {
      VideoCutMode.keep => TrimRangeFrame(
        start: along(0, _keepFrom),
        end: along(1, _keepTo),
        playhead: along(0, _keepFrom),
        strip: strip,
      ),
      VideoCutMode.remove => TrimRangeFrame(
        start: _cuts.first / _scenes,
        end: along((_cuts.first + 0.5) / _scenes, _cuts.last),
        playhead: _cuts.first / _scenes,
        removes: true,
        strip: strip,
      ),
      VideoCutMode.split => Padding(
        padding: const EdgeInsets.symmetric(
          horizontal: TrimRangeFrame.handleWidth,
        ),
        child: CustomPaint(
          foregroundPainter: SplitPointsPainter([
            // One after the other.
            for (final (i, cut) in _cuts.indexed)
              if (done > i / _cuts.length) cut / _scenes,
          ]),
          child: Padding(
            padding: const EdgeInsets.symmetric(vertical: 4),
            child: ClipRRect(
              borderRadius: BorderRadius.circular(4),
              child: strip,
            ),
          ),
        ),
      ),
    };
  }

  /// The pieces start where they were in the bar and go to their place in
  /// the saved video, or apart when each is a video of its own.
  Widget _buildResult() {
    return LayoutBuilder(
      builder: (context, constraints) {
        final scene = TrimRangeFrame.stripWidth(constraints.maxWidth) / _scenes;
        final pieces = _pieces;
        final gap = widget.mode == VideoCutMode.split ? _gap : 0.0;
        final total =
            pieces.fold(0.0, (sum, p) => sum + (p.$2 - p.$1) * scene) +
            gap * (pieces.length - 1);
        var to = (constraints.maxWidth - total) / 2;
        final placed = <Widget>[];
        for (final (first, last) in pieces) {
          final width = (last - first) * scene;
          final from = TrimRangeFrame.handleWidth + first * scene;
          placed.add(
            Positioned(
              left: from + (to - from) * _saving.value,
              width: width,
              top: 0,
              bottom: 0,
              child: ClipRRect(
                borderRadius: BorderRadius.circular(gap > 0 ? 4 : 0),
                child: _strip(first, last),
              ),
            ),
          );
          to += width + gap;
        }
        return Stack(children: placed);
      },
    );
  }

  Widget _strip(int first, int last) => Row(
    crossAxisAlignment: CrossAxisAlignment.stretch,
    children: [
      for (var i = first; i < last; i++)
        Expanded(
          child: ColoredBox(
            color: HSLColor.fromAHSL(
              1,
              i * 360 / _scenes,
              0.45,
              0.42,
            ).toColor(),
            child: Center(
              child: Text(
                '${i + 1}',
                style: AppType.headline.copyWith(color: Colors.white),
              ),
            ),
          ),
        ),
    ],
  );
}

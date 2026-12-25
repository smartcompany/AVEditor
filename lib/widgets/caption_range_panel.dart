import 'dart:ui' as ui;

import 'package:aveditor/l10n/l10n_extensions.dart';
import 'package:aveditor/theme/app_theme.dart';
import 'package:aveditor/utils/caption_range.dart';
import 'package:aveditor/utils/duration_format.dart';
import 'package:aveditor/widgets/trim_range_frame.dart';
import 'package:aveditor/widgets/video_trim_bar.dart';
import 'package:flutter/gestures.dart';
import 'package:flutter/material.dart';

enum _Drag { start, end, move, seek }

/// Picks the part of the timeline to caption. [onSeek] shows the moment being
/// picked on the video.
///
/// [here] is where the editor stood; "from the current position" starts
/// there, and a tap on the strip moves it ([onHereChanged]). A range one run
/// can't cover (see [fits]) is shortened at the other end.
class CaptionRangePanel extends StatefulWidget {
  const CaptionRangePanel({
    super.key,
    required this.initial,
    required this.total,
    required this.here,
    required this.maxMinutes,
    required this.fits,
    required this.onSeek,
    required this.onHereChanged,
    required this.frameAt,
    required this.styleName,
    required this.onStyle,
    required this.onDone,
  });

  final CaptionRange initial;
  final Duration total;
  final Duration here;
  final int maxMinutes;
  final CaptionRangeFits fits;
  final ValueChanged<Duration> onSeek;
  final ValueChanged<Duration> onHereChanged;
  final ui.Image? Function(Duration at) frameAt;

  /// The captions' current look; [onStyle] changes it.
  final String styleName;
  final VoidCallback onStyle;
  final ValueChanged<CaptionRange> onDone;

  @override
  State<CaptionRangePanel> createState() => _CaptionRangePanelState();
}

class _CaptionRangePanelState extends State<CaptionRangePanel> {
  static const _tiles = 10;
  static const _step = Duration(seconds: 1);

  late var _range = widget.initial;
  late var _here = widget.here;

  _Drag? _drag;
  late CaptionRange _dragFrom;
  var _dragX = 0.0;

  Duration get _total => widget.total;
  CaptionRange get _whole => CaptionRange(Duration.zero, _total);

  double _part(Duration t) =>
      (t.inMicroseconds / _total.inMicroseconds).clamp(0.0, 1.0);

  Duration _timeAt(double x, double width) =>
      _total * (x / width).clamp(0.0, 1.0);

  /// Moves one end to [t]; the other gives way when the range gets too long.
  void _setEnd(Duration t, {required bool start}) {
    final r = VideoTrimBar.clampRange(
      start ? t : _range.start,
      start ? _range.end : t,
      _total,
      movedStart: start,
    );
    setState(
      () => _range = fitCaptionRange(
        CaptionRange(r.start, r.end),
        widget.fits,
        keepEnd: !start,
      ),
    );
    widget.onSeek(start ? _range.start : _range.end);
  }

  void _seek(Duration t) {
    setState(() => _here = t);
    widget.onHereChanged(t);
    widget.onSeek(t);
  }

  void _fromHere() {
    final end = _range.end - _here >= VideoTrimBar.minLength
        ? _range.end
        : _total;
    setState(
      () => _range = fitCaptionRange(CaptionRange(_here, end), widget.fits),
    );
    widget.onSeek(_range.start);
  }

  void _onDragStart(double dx, double width) {
    final x = dx - TrimRangeFrame.handleWidth;
    final startX = width * _part(_range.start);
    final endX = width * _part(_range.end);
    const grab = TrimRangeFrame.handleWidth * 1.5;
    _dragFrom = _range;
    _dragX = x;
    if ((x - startX).abs() <= grab && x <= (startX + endX) / 2) {
      _drag = _Drag.start;
    } else if ((x - endX).abs() <= grab) {
      _drag = _Drag.end;
    } else if (x > startX && x < endX && _range != _whole) {
      _drag = _Drag.move;
    } else {
      _drag = _Drag.seek;
    }
  }

  void _onDragUpdate(double dx, double width) {
    final x = dx - TrimRangeFrame.handleWidth;
    // Measured from where the finger went down, so an end doesn't jump to it.
    final delta = _total * ((x - _dragX) / width);
    switch (_drag) {
      case _Drag.start:
        _setEnd(_dragFrom.start + delta, start: true);
      case _Drag.end:
        _setEnd(_dragFrom.end + delta, start: false);
      case _Drag.move:
        setState(
          () => _range = fitCaptionRange(
            shiftCaptionRange(_dragFrom, delta, _total),
            widget.fits,
          ),
        );
        widget.onSeek(_range.start);
      case _Drag.seek:
        _seek(_timeAt(x, width));
      case null:
        break;
    }
  }

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    final muted = Theme.of(
      context,
    ).textTheme.bodySmall?.copyWith(color: AppTheme.muted);
    final wholeFits = widget.fits(_whole);
    return SafeArea(
      top: false,
      child: SingleChildScrollView(
        key: const Key('caption-range-panel'),
        padding: const EdgeInsets.fromLTRB(16, 4, 16, 8),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Row(
              children: [
                Text(
                  // Between the times as shown, so they add up.
                  formatDuration(
                    Duration(
                      seconds: _range.end.inSeconds - _range.start.inSeconds,
                    ),
                  ),
                  key: const Key('caption-range-length'),
                  style: AppType.headline,
                ),
                const SizedBox(width: 8),
                Expanded(
                  child: Align(
                    alignment: Alignment.centerRight,
                    child: FittedBox(
                      fit: BoxFit.scaleDown,
                      child: Row(
                        children: [
                          TextButton(
                            key: const Key('caption-range-from-here'),
                            onPressed: _total - _here < VideoTrimBar.minLength
                                ? null
                                : _fromHere,
                            child: Text(l10n.captionRangeFromHere),
                          ),
                          if (wholeFits)
                            TextButton(
                              key: const Key('caption-range-all'),
                              onPressed: _range == _whole
                                  ? null
                                  : () => setState(() => _range = _whole),
                              child: Text(l10n.captionRangeAll),
                            ),
                        ],
                      ),
                    ),
                  ),
                ),
              ],
            ),
            if (!wholeFits) ...[
              Text(l10n.captionRangeMaxNote(widget.maxMinutes), style: muted),
              const SizedBox(height: 6),
            ],
            SizedBox(
              height: 56,
              child: LayoutBuilder(
                builder: (context, constraints) {
                  final width = TrimRangeFrame.stripWidth(constraints.maxWidth);
                  return GestureDetector(
                    key: const Key('caption-range-bar'),
                    behavior: HitTestBehavior.opaque,
                    // Where the finger went down tells which end it holds,
                    // not where it was once the drag was recognised.
                    dragStartBehavior: DragStartBehavior.down,
                    onHorizontalDragStart: (d) =>
                        _onDragStart(d.localPosition.dx, width),
                    onHorizontalDragUpdate: (d) =>
                        _onDragUpdate(d.localPosition.dx, width),
                    onHorizontalDragEnd: (_) => _drag = null,
                    onHorizontalDragCancel: () => _drag = null,
                    onTapUp: (d) => _seek(
                      _timeAt(
                        d.localPosition.dx - TrimRangeFrame.handleWidth,
                        width,
                      ),
                    ),
                    child: TrimRangeFrame(
                      start: _part(_range.start),
                      end: _part(_range.end),
                      playhead: _part(_here),
                      strip: Row(
                        crossAxisAlignment: CrossAxisAlignment.stretch,
                        children: [
                          for (var i = 0; i < _tiles; i++)
                            Expanded(
                              child: ColoredBox(
                                color: Colors.white10,
                                child: RawImage(
                                  image: widget.frameAt(
                                    _total * ((i + 0.5) / _tiles),
                                  ),
                                  fit: BoxFit.cover,
                                ),
                              ),
                            ),
                        ],
                      ),
                    ),
                  );
                },
              ),
            ),
            const SizedBox(height: 8),
            Row(
              mainAxisAlignment: MainAxisAlignment.spaceBetween,
              children: [
                Flexible(
                  child: FittedBox(
                    fit: BoxFit.scaleDown,
                    child: _TimeStepper(
                      id: 'start',
                      time: _range.start,
                      onStep: (sign) =>
                          _setEnd(_range.start + _step * sign, start: true),
                    ),
                  ),
                ),
                Flexible(
                  child: FittedBox(
                    fit: BoxFit.scaleDown,
                    child: _TimeStepper(
                      id: 'end',
                      time: _range.end,
                      onStep: (sign) =>
                          _setEnd(_range.end + _step * sign, start: false),
                    ),
                  ),
                ),
              ],
            ),
            const SizedBox(height: 4),
            Row(
              children: [
                Expanded(
                  child: OutlinedButton.icon(
                    key: const Key('caption-setup-style'),
                    style: OutlinedButton.styleFrom(
                      alignment: Alignment.centerLeft,
                    ),
                    icon: const Icon(Icons.text_fields, size: 18),
                    label: Text(
                      l10n.captionSetupStyle(widget.styleName),
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                    ),
                    onPressed: widget.onStyle,
                  ),
                ),
                const SizedBox(width: 8),
                FilledButton(
                  key: const Key('caption-range-done'),
                  onPressed: () => widget.onDone(_range),
                  child: Text(l10n.exportDone),
                ),
              ],
            ),
          ],
        ),
      ),
    );
  }
}

/// A time with − / + of one second, for what a finger can't hit on the strip.
class _TimeStepper extends StatelessWidget {
  const _TimeStepper({
    required this.id,
    required this.time,
    required this.onStep,
  });

  final String id;
  final Duration time;
  final ValueChanged<int> onStep;

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    return Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        IconButton(
          key: Key('caption-range-$id-earlier'),
          tooltip: l10n.captionRangeEarlier,
          icon: const Icon(Icons.remove_rounded),
          onPressed: () => onStep(-1),
        ),
        Text(
          formatDuration(time),
          key: Key('caption-range-$id'),
          style: const TextStyle(
            fontWeight: FontWeight.w600,
            fontFeatures: [ui.FontFeature.tabularFigures()],
          ),
        ),
        IconButton(
          key: Key('caption-range-$id-later'),
          tooltip: l10n.captionRangeLater,
          icon: const Icon(Icons.add_rounded),
          onPressed: () => onStep(1),
        ),
      ],
    );
  }
}

import 'dart:async';
import 'dart:math' as math;

import 'package:aveditor/l10n/app_localizations.dart';
import 'package:aveditor/models/clip_segment.dart';
import 'package:aveditor/models/media_asset.dart';
import 'package:aveditor/models/project_music.dart';
import 'package:aveditor/models/text_overlay.dart';
import 'package:aveditor/models/timeline_filmstrip.dart';
import 'package:aveditor/models/timeline_filmstrip_frame.dart';
import 'package:aveditor/theme/app_theme.dart';
import 'package:aveditor/utils/clip_segment_ops.dart';
import 'package:aveditor/utils/duration_format.dart';
import 'package:aveditor/utils/music_timeline_ops.dart';
import 'package:aveditor/utils/timeline_math.dart';
import 'package:aveditor/widgets/timeline_ruler_painter.dart';
import 'package:aveditor/widgets/transition_cut_icon.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/gestures.dart';
import 'package:aveditor/widgets/clip_speed_bar.dart';
import 'package:flutter/material.dart';
import 'package:flutter/physics.dart';
import 'package:flutter/services.dart';

/// Music / source-audio waveform colors.
const _capCutAudioBg = AppTheme.laneAudio;
const _capCutAudioBar = AppTheme.laneAudioWave;
const _capCutAudioPeakTip = AppTheme.laneAudioPeak;
const _capCutAudioBaseline = AppTheme.hairline;
const _capCutAudioTitleBg = Color(0x99000000);

/// Text-lane clip fill — distinct from music; white label sits on top.
const _textClipFill = AppTheme.laneText;

/// Sticker clip fill on the shared overlay track — ochre vs text plum.
const _stickerClipFill = AppTheme.laneSticker;
const _effectClipFill = AppTheme.laneEffect;

/// Corner of an unselected bar; a selected one is square under its caps.
const _clipRadius = Radius.circular(5);

/// The fixed + button and its distance from the right edge.
const _addButtonSize = 36.0;
const _addButtonInset = 10.0;

/// Height of the fixed clip track at the top; it never scrolls away.
/// Filmstrip on top, source-audio waveform + envelope along the bottom.
const _videoFilmstripHeight = 35.0;
const _videoAudioHeight = 20.0;
const _videoTrackHeight = _videoFilmstripHeight + _videoAudioHeight;

/// Background-music lane under the filmstrip (waveform + volume envelope).
/// 80% of the main video+source-audio track height (text/sticker lanes match).
const _musicTrackHeight = _videoTrackHeight * 0.8;
const _musicTrackGap = 4.0;
const _musicLaneStride = _musicTrackHeight + _musicTrackGap;

/// Keep fade handles clear of the white trim bars (music / wide clips).
const _musicFadeHandleInset = 18.0;

/// CapCut-style end caps: wide, full-lane height, outside the clip time span.
const _overlayHandleWidth = 22.0;

/// Handles match the clip height (no vertical pad around selected bars).
const _overlayHandleOutsetY = 0.0;

/// Selected transition focus bars (left/right) when duration is editable.
const _transitionFocusBorderWidth = 5.0;
const _transitionMinPixelWidth = 16.0;

/// Compact cut / transition chip spanning the video+audio seam (VDIT-style).
const _cutMarkerWidth = 20.0;
const _cutMarkerHeight = 30.0;
const _cutMarkerRadius = 6.0;
const _cutMarkerHitSlop = 8.0;

/// Soft-snap text/sticker/music edges to picture EOF (attraction, not a wall).
const _pictureEndSnapPx = 12.0;

/// Show the picture-EOF guide line while a dragged edge is this close.
const _pictureEndGuidePx = 48.0;

/// Fade knobs — painted size; hit radius matches the painted knob.
/// Slightly larger than trim-handle width so the circle is easier to grab.
const _audioFadeKnobDiameter = 16.0;
const _audioFadeKnobRadius = _audioFadeKnobDiameter / 2;

/// Hit-test radius for fade knobs — match the painted knob exactly.
const _musicFadeHitSlop = 12.0;

/// Half-height of the volume *line* hit strip (not the whole audio band).
const _musicVolumeHitSlop = 5.0;

/// Lens above the finger while the volume line or a fade knob is held: they
/// are only a few pixels tall, right under the fingertip.
const _loupeSize = Size(132, 92);
const _loupeScale = 2.5;
const _loupeLabelHeight = 26.0;
const _loupeFingerGap = 36.0;
const _loupeScreenMargin = 8.0;

/// Visible gap between split clip blocks on the timeline.
const _segmentGap = 2.0;

/// Drawn / tappable bounds for a start or end cap.
///
/// Caps sit **outside** the clip time span (CapCut-style):
/// [atStart] → immediately left of the start edge;
/// otherwise → immediately right of the end edge.
/// Vertically the rect matches the lane (no outset pad).
Rect overlayEdgeHandleRect(
  double edgeX, {
  required double top,
  required double bottom,
  required bool atStart,
}) {
  final height = bottom - top;
  final topY = top;
  final left = atStart ? edgeX - _overlayHandleWidth : edgeX;
  return Rect.fromLTWH(left, topY, _overlayHandleWidth, height);
}

/// Minimum gap kept between fade-in and fade-out knobs on a clip.
const _minFadeHandleGap = 10.0;

/// Narrowest audio bar that still gets interactive fade knobs.
const _minAudioFadeBarWidth = 14.0;

/// Clips and cut chips further than this outside the viewport are not painted.
/// Wider than anything drawn past a clip's own edges (handles, chips).
const _offscreenMargin = 48.0;

/// Fixed filmstrip tile width — only as many tiles as fit are drawn per segment.
const _filmstripTileWidth = 48.0;

/// Paint/hit-test bounds for one segment block on the packed timeline.
({double left, double right}) segmentBlockBounds({
  required double rawLeft,
  required double rawRight,
  required bool gapBefore,
  required bool gapAfter,
}) {
  var left = rawLeft;
  var right = rawRight;

  if (gapAfter) right -= _segmentGap / 2;
  if (gapBefore) left += _segmentGap / 2;

  // Narrow blocks (common right after a split at default zoom) must still
  // paint filmstrip — gap insets are dropped instead of skipping the segment.
  if (right <= left) {
    left = rawLeft;
    right = rawRight;
  }
  if (right <= left) {
    right = left + 1;
  }

  return (left: left, right: right);
}

/// Shrinks edge inset on short split clips so both fade knobs stay on the bar.
double audioFadeHandleInset(double width) {
  if (width <= _minAudioFadeBarWidth) return width * 0.2;
  final room = (width - _minFadeHandleGap) / 2;
  if (room <= 0) return 0;
  return math.min(_musicFadeHandleInset, room);
}

/// Fade-in / fade-out knob X positions that stay inside [left, right] even on
/// short middle cuts after a multi-way split.
({double inX, double outX}) audioFadeHandleXs({
  required double left,
  required double right,
  required Duration fadeIn,
  required Duration fadeOut,
  required Duration duration,
}) {
  final width = right - left;
  // NaN / infinite edges (e.g. a zero-length clip at an odd zoom) would make
  // every bound below NaN, and double.clamp throws on a NaN bound.
  if (!width.isFinite || width <= 0) return (inX: left, outX: right);

  final spanMs = duration.inMilliseconds.clamp(1, 1 << 31);
  final inset = audioFadeHandleInset(width);
  final inRaw = left + width * (fadeIn.inMilliseconds / spanMs);
  final outRaw = right - width * (fadeOut.inMilliseconds / spanMs);

  final minIn = left + inset;
  final maxOut = right - inset;
  if (maxOut - minIn < _minFadeHandleGap) {
    return (inX: left + width * 0.28, outX: left + width * 0.72);
  }

  // min/max instead of clamp: rounding can leave inX + gap a hair past
  // maxOut, and clamp throws when its lower bound passes the upper one.
  final inX = _within(inRaw, minIn, maxOut - _minFadeHandleGap);
  final outX = _within(outRaw, inX + _minFadeHandleGap, maxOut);
  return (inX: math.min(inX, outX - _minFadeHandleGap), outX: outX);
}

/// Like clamp, but never throws: NaN [value] gives [low], and an upper bound
/// below [low] gives [low].
double _within(double value, double low, double high) {
  if (value.isNaN) return low;
  return math.max(low, math.min(value, high));
}

/// Text overlays share lanes when they do not overlap in time; overlapping
/// clips are pushed to a new lane below (CapCut-style).
/// Match music / main-track height so all clip rows feel the same size.
const _laneHeight = _musicTrackHeight;
const _laneGap = 4.0;
const _laneStride = _laneHeight + _laneGap;

/// Dead zone under the last text lane so horizontal pan has a clear grab strip.
const _lanesScrollBottomPad = _laneStride;

/// Past this the lane area scrolls instead of growing.
const _maxVisibleLanes = 3;

/// Fixed timeline strip height at editor load / entry (not dock-expanded).
const kTimelineBodyHeight = _videoTrackHeight + _maxVisibleLanes * _laneStride;

/// Travel before a drag commits to scrolling lanes or panning time.
const _axisSlop = 3.0;

/// Hold still this long on a clip to enter equal-width reorder mode.
const _segmentReorderLongPress = Duration(milliseconds: 420);

/// Cancel pending long-press reorder if the finger moves farther than this.
const _segmentReorderLongPressSlop = 12.0;

/// Gap between equal-width reorder cells (0 = flush neighbors).
const _segmentReorderCellGap = 0.0;

/// Equal-width slot left edge in a fixed strip (`stripLeft + index * stride`).
/// The strip origin stays put while the hole moves with the dragged index.
double reorderStripSlotLeft({
  required int index,
  required double stripLeft,
  required double stride,
}) {
  return stripLeft + index * stride;
}

/// Finger travel still treated as a tap for item selection (pointer-up only).
const _segmentTapSlop = 12.0;

/// Horizontal pan fling — only intentional flicks coast; careful scrubs stop.
/// Release slower than this (px/s) snaps with no inertia.
const _panFlingMinVelocityPxPerSec = 480.0;

/// Multiplier on release velocity — higher = stronger / farther coast.
const _panFlingVelocityScale = 0.5;

/// [FrictionSimulation] drag — higher = stops sooner, lower = slides longer.
const _panFlingFriction = 0.12;

/// Once the content end is under the playhead, require this much finger travel
/// (px) back before unpinning — stops end-line chatter at the stop.
const _panEndUnpinSlopPx = 14.0;

enum TimelineDragTarget {
  panTimeline,
  scrollLanes,

  /// Press is on a selected clip's body — absorb the gesture (no timeline pan).
  selectedItemBody,
  trimStart,
  trimEnd,
  segmentStart,
  segmentEnd,
  overlayStart,
  overlayEnd,
  overlayMove,
  musicMove,
  musicStart,
  musicEnd,
  musicVolume,
  musicFadeIn,
  musicFadeOut,
  videoAudioVolume,
  videoAudioFadeIn,
  videoAudioFadeOut,
  transitionBody,
  transitionStart,
  transitionEnd,
}

/// Interactive timeline with pinch-zoom and a fixed centre playhead: the strip
/// scrolls under the indicator instead of the indicator moving along the strip.
///
/// The video track stays pinned. Below it, music lanes then text lanes share one
/// vertical scroll stack (music A/B…, then text). Overlapping clips drop to a
/// new lane of their kind; the stack scrolls once more rows than fit.
class TimelineWidget extends StatefulWidget {
  const TimelineWidget({
    super.key,
    required this.duration,
    required this.trimStart,
    required this.trimEnd,
    required this.segments,
    this.mediaAssets = const [],
    required this.overlays,
    required this.playhead,
    required this.onPlayheadChanged,
    required this.onTrimStartChanged,
    required this.onTrimEndChanged,
    required this.onOverlayChanged,
    this.musicTracks = const [],
    this.musicWaveforms = const {},
    this.onMusicChanged,
    this.onMusicSelected,
    this.selectedMusicId,
    this.onOverlaySelected,
    this.onSegmentSelected,
    this.onSegmentChanged,
    this.onSegmentsReordered,
    this.onTransitionSelected,
    this.onSelectionCleared,
    this.onEdgeFramePreview,
    this.onPlayheadTimelineOnly,
    this.selectedOverlayId,
    this.selectedSegmentId,
    this.selectedTransitionAfterIndex,
    this.isPlaying = false,
    this.onTogglePlay,
    this.onHandleDragUpdate,
    this.onHandleDragEnd,
    required this.filmstrip,
    this.sourceAudioWaveforms = const {},
    this.sourceAudioDurations = const {},
    this.hasSourceAudio = false,
    this.expandToFill = false,
    this.onAddMedia,
    this.addMediaTooltip,
    this.onAddEnding,
    this.addEndingLabel,
    this.onAutoCaptions,
    this.autoCaptionsLabel,
    this.onEditLaneTexts,
    this.editLaneTextsLabel,
    this.onLaneVoice,
    this.laneVoiceLabel,
    this.onAutoCaptionsRecording,
  });

  final Duration duration;
  final Duration trimStart;
  final Duration trimEnd;
  final List<ClipSegment> segments;
  final List<MediaAsset> mediaAssets;
  final List<TextOverlay> overlays;
  final List<ProjectMusic> musicTracks;

  /// Peak bars keyed by [ProjectMusic.fileName].
  final Map<String, List<double>> musicWaveforms;
  final ValueChanged<ProjectMusic>? onMusicChanged;
  final ValueChanged<ProjectMusic>? onMusicSelected;
  final String? selectedMusicId;
  final Duration playhead;
  final ValueChanged<Duration> onPlayheadChanged;

  /// Move the centre playhead without seeking the video decoder.
  /// Used while settling onto a trim edge after [onEdgeFramePreview] already
  /// showed that frame (avoids flashing back to the old centre).
  final ValueChanged<Duration>? onPlayheadTimelineOnly;

  /// Live preview frame while dragging a trim/resize edge. Null when the
  /// gesture ends. Does not move the centre playhead.
  final ValueChanged<Duration?>? onEdgeFramePreview;

  final ValueChanged<Duration> onTrimStartChanged;
  final ValueChanged<Duration> onTrimEndChanged;
  final ValueChanged<TextOverlay> onOverlayChanged;
  final ValueChanged<TextOverlay>? onOverlaySelected;
  final ValueChanged<ClipSegment>? onSegmentSelected;
  final ValueChanged<ClipSegment>? onSegmentChanged;

  /// Full segment list after a drag-reorder (list order = playback order).
  final ValueChanged<List<ClipSegment>>? onSegmentsReordered;

  /// Cut index (0..n-2) of the selected video transition, or null.
  final ValueChanged<int?>? onTransitionSelected;

  /// Empty-area tap (not drag) clears the focused timeline item.
  final VoidCallback? onSelectionCleared;
  final String? selectedOverlayId;
  final String? selectedSegmentId;
  final int? selectedTransitionAfterIndex;
  final bool isPlaying;
  final VoidCallback? onTogglePlay;

  /// Vertical drags on the transport row, so it doubles as a grab handle for
  /// collapsing the editor chrome.
  final GestureDragUpdateCallback? onHandleDragUpdate;
  final GestureDragEndCallback? onHandleDragEnd;
  final TimelineFilmstrip filmstrip;

  /// Peak bars for each clip's embedded audio, keyed by [MediaAsset.id].
  final Map<String, List<double>> sourceAudioWaveforms;

  /// Decoded file lengths for [sourceAudioWaveforms] (same keys).
  final Map<String, Duration> sourceAudioDurations;
  final bool hasSourceAudio;

  /// Grow the lanes viewport to fill leftover parent height (dock expanded).
  final bool expandToFill;

  /// Floating + after the last video/photo clip — append more media.
  final VoidCallback? onAddMedia;
  final String? addMediaTooltip;

  /// "+ 엔딩" chip just after the last clip; null hides it (e.g. the
  /// timeline already ends with the EasyCut ending).
  final VoidCallback? onAddEnding;
  final String? addEndingLabel;

  /// "자동 자막" chip in the empty space before the first clip; null hides
  /// it (no clip with sound).
  final VoidCallback? onAutoCaptions;

  /// Same chip on the first music lane holding a voice recording; captions
  /// that recording instead of the video's sound. Uses [autoCaptionsLabel].
  final VoidCallback? onAutoCaptionsRecording;
  final String? autoCaptionsLabel;

  /// "텍스트 편집" button left of each text lane (see [_buildLeadingTile]);
  /// opens that lane's clips only. Gets the lane index.
  final ValueChanged<int>? onEditLaneTexts;
  final String? editLaneTextsLabel;

  /// "음성" button next to it: reads that lane's texts aloud.
  final ValueChanged<int>? onLaneVoice;
  final String? laneVoiceLabel;

  @override
  TimelineWidgetState createState() => TimelineWidgetState();
}

class TimelineWidgetState extends State<TimelineWidget>
    with TickerProviderStateMixin {
  double _zoom = 1.0;
  double _viewportWidth = 1;
  double _lanesScrollY = 0;

  /// When [TimelineWidget.expandToFill] is on, lanes viewport from LayoutBuilder.
  double? _filledLanesViewportHeight;

  /// Snapshot from the last frame — [oldWidget.overlays] is unsafe because the
  /// project mutates the same [List] in place before [didUpdateWidget] runs.
  int _knownOverlayCount = 0;
  String? _knownSelectedOverlayId;

  TimelineDragTarget _dragTarget = TimelineDragTarget.panTimeline;
  TextOverlay? _dragOverlay;
  ClipSegment? _tapSegment;
  Duration? _overlayAnchorStart;
  Duration? _overlayAnchorEnd;
  Duration? _overlayAnchorExportStart;
  Duration? _overlayAnchorExportEnd;
  bool _overlayDragOnBar = false;
  Duration? _musicAnchorStart;
  Duration? _musicAnchorSpan;
  double? _musicAnchorVolume;
  Duration? _musicAnchorFadeIn;
  Duration? _musicAnchorFadeOut;
  ProjectMusic? _dragMusic;
  ClipSegment? _dragSegment;

  /// Volume-line drag: left half → fade-in, right half → fade-out (null = N/A).
  bool? _volumeDragFadeIn;

  /// Long-press reorder: equal-width cells; neighbors shift when crossed.
  bool _segmentReorderActive = false;
  String? _segmentReorderDraggingId;
  List<ClipSegment>? _segmentReorderPreview;
  double? _segmentReorderFingerX;

  /// Left edge of slot 0 in the equal-width reorder strip (viewport X).
  double? _segmentReorderStripLeft;

  Timer? _segmentLongPressTimer;
  ClipSegment? _longPressCandidate;

  /// Filmstrip + audio paint surface (cut-marker coords are local to this).
  final _trackSurfaceKey = GlobalKey();

  double? _videoAudioAnchorVolume;
  Duration? _videoAudioAnchorFadeIn;
  Duration? _videoAudioAnchorFadeOut;
  Duration? _segmentAnchorStart;
  Duration? _segmentAnchorEnd;
  int? _tapTransitionAfterIndex;
  int? _dragTransitionAfterIndex;
  Duration? _transitionAnchorDuration;

  /// While resizing an item edge, clock shows this sequence time (not playhead).
  Duration? _edgeDragSequenceTime;

  /// Source time to seek the centre playhead to when the edge drag ends.
  Duration? _edgeDragSourceTime;

  /// Resolved on first travel: every drag is either a vertical lane scroll or
  /// the horizontal action the hit test picked.
  Axis? _dragAxis;

  /// Selection is announced once on pointer-up when the gesture stayed a tap.
  bool _selectionAnnounced = false;

  bool _didMove = false;

  /// Set while a finger holds the volume line or a fade knob.
  _LoupePlace? _loupe;
  final _loupePortal = OverlayPortalController()..show();

  /// Farthest distance from the down point during this gesture (not up−down).
  double _maxTravelFromDown = 0;

  Offset? _pointerDownLocal;
  Offset? _lastSingleLocal;
  Duration? _panAnchorSequenceTime;
  VelocityTracker? _velocityTracker;
  late final AnimationController _panFling;
  double _panFlingStartMs = 0;
  double _panFlingMsPerPx = 1;
  double _panFlingMaxMs = 0;
  bool _panFlingActive = false;

  /// Soft settle of the centre playhead onto an edge after a trim drag.
  late final AnimationController _edgeSettle;
  Duration _edgeSettleFrom = Duration.zero;
  Duration _edgeSettleTo = Duration.zero;

  /// After panning to the content end, stay pinned until the finger moves back.
  bool _panPinnedToEnd = false;

  /// Edge glow while a trim handle is pushed past its limit (0 = off, 1 = max).
  double _trimLimitGlow = 0;
  bool _trimLimitGlowAtStart = true;

  /// Vertical guide at picture EOF while dragging text / sticker / music near it.
  bool _pictureEndGuideVisible = false;

  /// Active pointer positions in local coords (Listener-based multi-touch).
  final Map<int, Offset> _pointers = {};
  double? _pinchStartDistance;
  double _pinchStartZoom = 1.0;

  /// While moving/trimming text or music, the video-track duration envelope and
  /// zoom scale stay at their pre-gesture values. They refresh on pointer-up
  /// when the new length/position is committed.
  Duration? _frozenEnvelopeDuration;
  Duration? _frozenScaleReference;
  Duration? _frozenEditableDuration;

  /// Duration drawn on the video track (and shown in the transport). Frozen
  /// during a length/position drag so the strip does not reflow under the finger.
  Duration get _envelopeDuration =>
      _frozenEnvelopeDuration ?? _sequenceDuration;

  /// Time base for zoom: source video, or the longer packed sequence when
  /// music/text extend past EOF. Keeps trimmed video from widening neighbors,
  /// but min-zoom still fits an audio/text-extended timeline.
  Duration get _scaleReference {
    if (_frozenScaleReference != null) return _frozenScaleReference!;
    final seq = _sequenceDuration;
    final source = widget.duration;
    return seq > source ? seq : source;
  }

  /// Content + trailing empty runway — not a hard project duration limit.
  /// May grow during an extend drag so the bar can lengthen past the envelope;
  /// never shrinks mid-gesture (avoids timeline jump while shortening).
  Duration get _editableTimelineDuration {
    final live = _sequenceDuration + timelineTrailingEditPad(_sequenceDuration);
    final frozen = _frozenEditableDuration;
    if (frozen != null && frozen > live) return frozen;
    return live;
  }

  /// Farthest the centre playhead may scrub while panning — the last content
  /// end sits under the indicator. Edit-pad past that is trim-only, not scroll.
  Duration get _maxPanSequenceTime => _envelopeDuration;

  double get _contentWidth => timelineContentWidth(
    sequenceDuration: _editableTimelineDuration,
    scaleReference: _scaleReference,
    viewportWidth: _viewportWidth,
    zoom: _zoom,
  );

  /// Pixels per timeline millisecond, for integration tests that aim
  /// gestures at clip edges and cuts.
  @visibleForTesting
  double get debugPxPerMs => 1 / _msPerPx;

  /// Stable ms/px from the zoom scale (ignores trailing pad length).
  double get _msPerPx {
    final pxPerMs = timelinePxPerMs(
      scaleReference: _scaleReference,
      viewportWidth: _viewportWidth,
      zoom: _zoom,
    );
    if (pxPerMs <= 0) return 1;
    return 1.0 / pxPerMs;
  }

  double get _contentInsetX => timelineContentInsetX(_viewportWidth);
  bool get _isPinching => _pointers.length >= 2;

  /// CapCut-like max zoom: 1s clip body ≈ [maxZoomOneSecondLogicalWidth] px.
  double get _maxZoom =>
      maxTimelineZoomFor(_scaleReference, viewportWidth: _viewportWidth);

  @override
  void initState() {
    super.initState();
    _panFling = AnimationController.unbounded(vsync: this)
      ..addListener(_onPanFlingTick)
      ..addStatusListener(_onPanFlingStatus);
    _edgeSettle = AnimationController(vsync: this)
      ..addListener(_onEdgeSettleTick)
      ..addStatusListener(_onEdgeSettleStatus);
    _knownOverlayCount = widget.overlays.length;
    _knownSelectedOverlayId = widget.selectedOverlayId;
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted) return;
      revealSelectedOverlay();
    });
  }

  /// Scrolls the music+overlay stack so [selectedOverlayId] is on-screen.
  void revealSelectedOverlay() {
    if (!mounted) return;
    final overlay = _overlayById(widget.selectedOverlayId);
    if (overlay == null) return;
    final before = _lanesScrollY;
    _applyRevealContentRange(
      top: _textLaneContentTop(overlay.lane),
      height: _laneHeight,
    );
    if (_lanesScrollY != before) {
      setState(() {});
    }
  }

  /// Scrolls so the selected music clip's lane is visible.
  void revealSelectedMusic() {
    if (!mounted) return;
    final music = _musicById(widget.selectedMusicId);
    if (music == null) return;
    final before = _lanesScrollY;
    _applyRevealContentRange(
      top: _musicLaneContentTop(music.lane),
      height: _musicTrackHeight,
    );
    if (_lanesScrollY != before) {
      setState(() {});
    }
  }

  /// Music lanes occupy the top of the scrollable stack (may be 0).
  double get _musicContentHeight {
    if (widget.musicTracks.isEmpty) return 0.0;
    return musicLaneCount(widget.musicTracks) * _musicLaneStride;
  }

  /// Top of the scrollable music+overlay region (video stays above).
  double get _scrollRegionTop => _videoTrackHeight;

  /// Text + sticker share one overlay band (always ≥1 empty trough).
  double get _textContentHeight =>
      (widget.overlays.isEmpty ? 1 : overlayLaneCount(widget.overlays)) *
      _laneStride;

  /// Full scrollable content: music lanes, then overlay lanes, then pan pad.
  double get _lanesContentHeight =>
      _musicContentHeight + _textContentHeight + _lanesScrollBottomPad;

  /// Viewport budget ≈ one music lane (when present) + up to 3 text lanes.
  double get _maxScrollViewportHeight {
    final musicReserve = widget.musicTracks.isEmpty ? 0.0 : _musicLaneStride;
    return musicReserve + _maxVisibleLanes * _laneStride;
  }

  double get _lanesViewportHeight {
    final filled = _filledLanesViewportHeight;
    // Dock-constrained height: use the real viewport so overflow can scroll.
    // (Do not inflate to content height — that clips lanes with maxScroll == 0.)
    if (widget.expandToFill && filled != null) {
      return filled;
    }
    return _lanesContentHeight.clamp(0.0, _maxScrollViewportHeight);
  }

  double get _maxLanesScroll =>
      (_lanesContentHeight - _lanesViewportHeight).clamp(0.0, double.infinity);

  bool get _lanesScrollable => _maxLanesScroll > 0;

  double get _bodyHeight => _videoTrackHeight + _lanesViewportHeight;

  Duration get _sequenceDuration => projectSequenceDuration(
    segments: widget.segments,
    sourceDuration: widget.duration,
    musicTracks: widget.musicTracks,
    overlays: widget.overlays,
  );

  /// Multi-source projects keep the UI playhead on the packed sequence clock.
  /// So do projects without a clip: there is no source clock to follow.
  bool get _usesPackedPlayhead =>
      widget.mediaAssets.isNotEmpty || widget.segments.isEmpty;

  Duration get _sequencePlayhead => _usesPackedPlayhead
      ? widget.playhead
      : timelinePlayheadFromSource(widget.segments, widget.playhead);

  /// Derived, never stored: the playhead defines where the strip sits.
  double get _scrollPx => scrollPxForPlayhead(
    playhead: _sequencePlayhead,
    total: _editableTimelineDuration,
    contentWidth: _contentWidth,
  );

  Duration _sequenceTimeAtViewportX(double x, {bool snap = true}) {
    final time = viewportXToDuration(
      x: x,
      scrollPx: _scrollPx,
      total: _editableTimelineDuration,
      contentWidth: _contentWidth,
      contentInsetX: _contentInsetX,
    );
    return snap ? snapDuration(time) : time;
  }

  Duration _timeAtViewportX(double x, {bool snap = true}) {
    final sequenceTime = _sequenceTimeAtViewportX(x, snap: snap);
    return _uiTimeFromSequence(sequenceTime);
  }

  /// Sequence (packed) time → UI playhead / seek time.
  ///
  /// Multi-source clips share overlapping local clocks, so converting through
  /// [exportTimeToSourceTime] would jump the centre playhead back to the first
  /// clip whenever the scrub crosses a segment boundary.
  Duration _uiTimeFromSequence(Duration sequenceTime) {
    if (_usesPackedPlayhead) return sequenceTime;
    return exportTimeToSourceTime(widget.segments, sequenceTime);
  }

  double _viewportXForSequence(Duration sequenceTime) {
    return durationToViewportX(
      time: sequenceTime,
      scrollPx: _scrollPx,
      total: _editableTimelineDuration,
      contentWidth: _contentWidth,
      contentInsetX: _contentInsetX,
    );
  }

  /// Matches [_TimelinePainter._paintClipTrack] geometry for reliable taps.
  ClipSegment? _segmentAtViewportX(double x) {
    if (widget.segments.isEmpty) return null;

    var sequenceOffset = Duration.zero;
    for (var i = 0; i < widget.segments.length; i++) {
      final segment = widget.segments[i];
      if (segment.duration <= Duration.zero) {
        sequenceOffset += segment.duration;
        continue;
      }

      final rawLeft = _viewportXForSequence(sequenceOffset);
      final rawRight = _viewportXForSequence(sequenceOffset + segment.duration);
      final bounds = segmentBlockBounds(
        rawLeft: rawLeft,
        rawRight: rawRight,
        gapBefore: i > 0,
        gapAfter: i < widget.segments.length - 1,
      );
      if (x >= bounds.left && x <= bounds.right) return segment;
      sequenceOffset += segment.duration;
    }
    return null;
  }

  bool get _hasPictureBlackPad => hasPictureBlackPad(
    segments: widget.segments,
    sequenceDuration: _envelopeDuration,
  );

  /// Mid cuts + optional picture→black end cut.
  int get _cutMarkerExclusiveEnd {
    if (widget.segments.isEmpty) return 0;
    return _hasPictureBlackPad
        ? widget.segments.length
        : widget.segments.length - 1;
  }

  Rect? _transitionViewportRect(int afterIndex) {
    final span = transitionSequenceSpan(
      widget.segments,
      afterIndex,
      sequenceDuration: _envelopeDuration,
    );
    if (span == null) return null;
    var left = _viewportXForSequence(span.start);
    var right = _viewportXForSequence(span.end);
    if (right - left < _transitionMinPixelWidth) {
      final mid = (left + right) / 2;
      left = mid - _transitionMinPixelWidth / 2;
      right = mid + _transitionMinPixelWidth / 2;
    }
    return Rect.fromLTRB(left, 0, right, _videoTrackHeight);
  }

  /// Tappable chip centered on the cut between [afterIndex] and the next clip.
  Rect _cutMarkerViewportRect(int afterIndex) {
    final cut = cutExportTimeAfter(widget.segments, afterIndex);
    final x = _viewportXForSequence(cut);
    // Vertical center of the whole clip track (filmstrip + source audio).
    return Rect.fromCenter(
      center: Offset(x, _videoTrackHeight / 2),
      width: _cutMarkerWidth + _cutMarkerHitSlop * 2,
      height: _cutMarkerHeight + _cutMarkerHitSlop * 2,
    );
  }

  /// First visible cut chip in [ancestor]'s coordinates (for coach marks).
  Rect? firstCutMarkerRectIn(RenderBox ancestor) {
    final end = _cutMarkerExclusiveEnd;
    if (end <= 0) return null;
    for (var i = 0; i < end; i++) {
      if (_cutMarkerHiddenBySegmentFocus(i)) continue;
      final local = _cutMarkerViewportRect(i).inflate(8);
      final box =
          _trackSurfaceKey.currentContext?.findRenderObject() as RenderBox?;
      if (box == null || !box.hasSize) return null;
      final topLeft = box.localToGlobal(local.topLeft, ancestor: ancestor);
      final bottomRight = box.localToGlobal(
        local.bottomRight,
        ancestor: ancestor,
      );
      return Rect.fromPoints(topLeft, bottomRight);
    }
    return null;
  }

  bool _cutMarkerHiddenBySegmentFocus(int afterIndex) {
    final selectedId = widget.selectedSegmentId;
    if (selectedId == null ||
        afterIndex < 0 ||
        afterIndex >= widget.segments.length) {
      return false;
    }
    if (isEndCutIndex(widget.segments, afterIndex)) {
      return widget.segments[afterIndex].id == selectedId;
    }
    if (afterIndex >= widget.segments.length - 1) return false;
    return widget.segments[afterIndex].id == selectedId ||
        widget.segments[afterIndex + 1].id == selectedId;
  }

  int? _transitionAtViewportX(double x, double y) {
    if (y < 0 || y >= _videoTrackHeight) return null;
    final end = _cutMarkerExclusiveEnd;
    if (end <= 0) return null;
    final point = Offset(x, y);

    // Prefer the compact cut chip on every seam (hard cut + transition + EOF).
    for (var i = 0; i < end; i++) {
      if (_cutMarkerHiddenBySegmentFocus(i)) continue;
      if (_cutMarkerViewportRect(i).contains(point)) return i;
    }

    // Wider duration band for applied transitions (edge-drag resize).
    for (var i = 0; i < end; i++) {
      if (_cutMarkerHiddenBySegmentFocus(i)) continue;
      if (!widget.segments[i].hasTransition) continue;
      final rect = _transitionViewportRect(i);
      if (rect != null && rect.contains(point)) return i;
    }
    return null;
  }

  /// Zoom always pivots on the playhead — it is the one point that cannot move.
  void _setZoom(double nextZoom) {
    final zoom = nextZoom.clamp(minTimelineZoom, _maxZoom);
    if (zoom == _zoom) return;
    setState(() => _zoom = zoom);
  }

  void _zoomByFactor(double factor) => _setZoom(_zoom * factor);

  void _scrollLanesBy(double delta) {
    final next = (_lanesScrollY + delta).clamp(0.0, _maxLanesScroll);
    if (next == _lanesScrollY) return;
    setState(() => _lanesScrollY = next);
  }

  void _stopPanFling() {
    _panFlingActive = false;
    if (_panFling.isAnimating) {
      _panFling.stop();
    }
  }

  void _stopEdgeSettle() {
    if (_edgeSettle.isAnimating) {
      _edgeSettle.stop();
    }
  }

  void _emitPlayhead(Duration source, {required bool seekVideo}) {
    if (!seekVideo) {
      final timelineOnly = widget.onPlayheadTimelineOnly;
      if (timelineOnly != null) {
        timelineOnly(source);
        return;
      }
    }
    widget.onPlayheadChanged(source);
  }

  void _onEdgeSettleTick() {
    if (!mounted) return;
    final t = Curves.easeOutCubic.transform(_edgeSettle.value);
    final fromMs = _edgeSettleFrom.inMilliseconds;
    final toMs = _edgeSettleTo.inMilliseconds;
    final seqMs = (fromMs + (toMs - fromMs) * t).round();
    // Animate in sequence space so the strip slides at a steady visual speed.
    // Video already shows the edge frame from [onEdgeFramePreview].
    _emitPlayhead(
      _uiTimeFromSequence(Duration(milliseconds: seqMs)),
      seekVideo: false,
    );
  }

  void _onEdgeSettleStatus(AnimationStatus status) {
    if (status == AnimationStatus.completed) {
      if (!mounted) return;
      _emitPlayhead(
        snapDuration(_uiTimeFromSequence(_edgeSettleTo)),
        seekVideo: true,
      );
    }
  }

  /// Ease the centre playhead onto a sequence-time [target] after an edge trim.
  void _animatePlayheadTo(Duration targetSequence) {
    _stopPanFling();
    _stopEdgeSettle();
    final from = _sequencePlayhead;
    final to = targetSequence;
    final deltaMs = (from - to).inMilliseconds.abs();
    if (deltaMs < 12) {
      _emitPlayhead(snapDuration(_uiTimeFromSequence(to)), seekVideo: true);
      return;
    }
    _edgeSettleFrom = from;
    _edgeSettleTo = to;
    // Longer travel → slightly longer settle, still snappy.
    final ms = (160 + deltaMs * 0.35).clamp(180, 480).round();
    _edgeSettle.duration = Duration(milliseconds: ms);
    _edgeSettle.forward(from: 0);
  }

  void _onPanFlingTick() {
    if (!_panFlingActive || !mounted) return;
    final dx = _panFling.value;
    final nextMs = (_panFlingStartMs - dx * _panFlingMsPerPx).clamp(
      0.0,
      _panFlingMaxMs,
    );
    widget.onPlayheadChanged(
      _uiTimeFromSequence(Duration(milliseconds: nextMs.round())),
    );
    if (nextMs <= 0.0 || nextMs >= _panFlingMaxMs) {
      _finishPanFling();
    }
  }

  void _onPanFlingStatus(AnimationStatus status) {
    if (!_panFlingActive) return;
    if (status == AnimationStatus.completed ||
        status == AnimationStatus.dismissed) {
      _finishPanFling();
    }
  }

  void _finishPanFling() {
    if (!_panFlingActive) return;
    _stopPanFling();
    if (mounted) {
      widget.onPlayheadChanged(snapDuration(widget.playhead));
    }
  }

  /// Coast after a deliberate flick. Slow / precise releases stay put.
  void _startPanFling(double velocityPxPerSec) {
    _stopPanFling();
    if (velocityPxPerSec.abs() < _panFlingMinVelocityPxPerSec) {
      widget.onPlayheadChanged(snapDuration(widget.playhead));
      return;
    }

    _panFlingMsPerPx = _msPerPx;
    _panFlingStartMs = _sequencePlayhead.inMilliseconds.toDouble();
    _panFlingMaxMs = _maxPanSequenceTime.inMilliseconds.toDouble();
    _panFlingActive = true;
    // Finger right (+) rewinds time — same sign as the live pan math.
    _panFling.animateWith(
      FrictionSimulation(
        _panFlingFriction,
        0,
        velocityPxPerSec * _panFlingVelocityScale,
      ),
    );
  }

  /// Scrolls so [top, top+height] in scroll-content space is fully visible.
  void _applyRevealContentRange({required double top, required double height}) {
    if (top < 0 || height <= 0) return;
    final bottom = top + height;
    final viewport = _lanesViewportHeight;
    if (viewport <= 0) return;

    var next = _lanesScrollY;
    if (top < next) {
      next = top;
    } else if (bottom > next + viewport) {
      next = bottom - viewport;
    }
    _lanesScrollY = next.clamp(0.0, _maxLanesScroll);
  }

  double _musicLaneContentTop(int lane) => lane * _musicLaneStride;

  double _textLaneContentTop(int lane) {
    if (lane < 0) return -1;
    return _musicContentHeight + lane * _laneStride;
  }

  /// Viewport Y of a music lane (accounts for vertical scroll).
  double _musicLaneTop(int lane) =>
      _scrollRegionTop + _musicLaneContentTop(lane) - _lanesScrollY;

  double _musicLaneBottom(int lane) => _musicLaneTop(lane) + _musicTrackHeight;

  /// Y in the music+overlay scroll content for a viewport point.
  double _scrollContentY(Offset local) =>
      local.dy - _scrollRegionTop + _lanesScrollY;

  /// Overlay lane under the finger; allows one empty lane past the current max.
  int _textLaneAtLocal(Offset local, {int? currentLane}) {
    final textY = _scrollContentY(local) - _musicContentHeight;
    final raw = (textY / _laneStride).floor();
    final occupied = overlayLaneCount(widget.overlays);
    final limit = math.max(occupied, (currentLane ?? 0) + 1);
    if (raw < 0) return 0;
    if (raw > limit) return limit;
    return raw;
  }

  /// Music lane under the finger; allows one empty lane past the current max.
  int _musicLaneAtLocal(Offset local, {int? currentLane}) {
    final contentY = _scrollContentY(local);
    final raw = (contentY / _musicLaneStride).floor();
    final occupied = musicLaneCount(widget.musicTracks);
    final limit = math.max(occupied, (currentLane ?? 0) + 1);
    if (raw < 0) return 0;
    if (raw > limit) return limit;
    return raw;
  }

  String _formatZoomLabel(double zoom) {
    if (zoom >= 10) return '${zoom.round()}x';
    if (zoom < 1) return '${zoom.toStringAsFixed(2)}x';
    return '${zoom.toStringAsFixed(1)}x';
  }

  double _distanceBetweenPointers() {
    final points = _pointers.values.toList(growable: false);
    if (points.length < 2) return 0;
    return (points[0] - points[1]).distance;
  }

  void _beginPinch() {
    _stopPanFling();
    final distance = _distanceBetweenPointers();
    if (distance < 1) return;
    _pinchStartDistance = distance;
    _pinchStartZoom = _zoom;
  }

  void _updatePinch() {
    final startDistance = _pinchStartDistance;
    if (startDistance == null || startDistance < 1) {
      _beginPinch();
      return;
    }
    final distance = _distanceBetweenPointers();
    if (distance < 1) return;
    _setZoom(_pinchStartZoom * distance / startDistance);
  }

  /// Hit-tests an overlay bar under [local]. Empty lane space does not count —
  /// that gesture is for panning / scrolling the timeline.
  ///
  /// Unselected clips only hit on the bar body (not outward caps), so a
  /// neighbor's outside handle cannot steal focus from the selected clip.
  TextOverlay? _overlayInLaneAt(Offset local) {
    if (local.dy < _scrollRegionTop) return null;
    final textY = _scrollContentY(local) - _musicContentHeight;
    if (textY < -_overlayHandleOutsetY) return null;
    final x = local.dx.clamp(0.0, _viewportWidth);
    final point = Offset(x, textY);

    // Selected caps first (they extend outside the time span in X only).
    final focused = _overlayById(widget.selectedOverlayId);
    if (focused != null) {
      final span = overlayTimelineSpan(focused, widget.segments);
      if (span != null) {
        final startX = _viewportXForSequence(span.start);
        final endX = _viewportXForSequence(span.end);
        final laneTop = focused.lane * _laneStride.toDouble();
        final laneBottom = laneTop + _laneHeight;
        final startHandle = overlayEdgeHandleRect(
          startX,
          top: laneTop,
          bottom: laneBottom,
          atStart: true,
        );
        final endHandle = overlayEdgeHandleRect(
          endX,
          top: laneTop,
          bottom: laneBottom,
          atStart: false,
        );
        final onBody =
            textY >= laneTop && textY < laneBottom && x >= startX && x <= endX;
        // Caps may be taller than the bar, but must not steal the next lane.
        final onHandle =
            (startHandle.contains(point) || endHandle.contains(point)) &&
            textY < laneTop + _laneStride;
        if (onBody || onHandle) return focused;
      }
    }

    final lane = textY ~/ _laneStride;
    final laneCount = overlayLaneCount(widget.overlays);
    if (lane < 0 || lane >= laneCount) return null;

    for (final overlay in widget.overlays) {
      if (overlay.lane != lane) continue;
      if (overlay.id == widget.selectedOverlayId) continue;
      final span = overlayTimelineSpan(overlay, widget.segments);
      if (span == null) continue;
      final startX = _viewportXForSequence(span.start);
      final endX = _viewportXForSequence(span.end);
      // Body only — outward caps of unfocused clips are ignored.
      if (x >= startX && x <= endX) return overlay;
    }
    return null;
  }

  TextOverlay? _overlayById(String? id) {
    if (id == null) return null;
    for (final overlay in widget.overlays) {
      if (overlay.id == id) return overlay;
    }
    return null;
  }

  ProjectMusic? _musicById(String? id) {
    if (id == null) return null;
    for (final music in widget.musicTracks) {
      if (music.id == id) return music;
    }
    return null;
  }

  /// Returns a drag target when [local] is on [overlay]; otherwise null.
  TimelineDragTarget? _overlayDragTargetFor(
    TextOverlay overlay,
    Offset local,
    double x,
  ) {
    final textY = _scrollContentY(local) - _musicContentHeight;
    if (textY < -_overlayHandleOutsetY) return null;

    final span = overlayTimelineSpan(overlay, widget.segments);
    if (span == null) return null;

    final startX = _viewportXForSequence(span.start);
    final endX = _viewportXForSequence(span.end);
    final laneTop = overlay.lane * _laneStride.toDouble();
    final laneBottom = laneTop + _laneHeight;
    final point = Offset(x, textY);
    final selected = overlay.id == widget.selectedOverlayId;
    final onLane = textY >= laneTop && textY < laneBottom;

    final startHandle = overlayEdgeHandleRect(
      startX,
      top: laneTop,
      bottom: laneBottom,
      atStart: true,
    );
    final endHandle = overlayEdgeHandleRect(
      endX,
      top: laneTop,
      bottom: laneBottom,
      atStart: false,
    );

    if (selected) {
      final onStart =
          startHandle.contains(point) && textY < laneTop + _laneStride;
      final onEnd = endHandle.contains(point) && textY < laneTop + _laneStride;
      if (!onStart && !onEnd && (!onLane || x < startX || x > endX)) {
        return null;
      }

      _dragOverlay = overlay;
      _overlayAnchorStart = overlay.start;
      _overlayAnchorEnd = overlay.end;
      _overlayAnchorExportStart = span.start;
      _overlayAnchorExportEnd = span.end;
      _overlayDragOnBar = true;

      if (onStart && (!onEnd || (x - startX).abs() <= (x - endX).abs())) {
        return TimelineDragTarget.overlayStart;
      }
      if (onEnd) return TimelineDragTarget.overlayEnd;

      // Prefer trim when the press is near a bar edge — otherwise a shorten
      // gesture on the last clip often becomes overlayMove / pan.
      const edgeSlop = 14.0;
      if (onLane && x >= startX && x <= startX + edgeSlop) {
        return TimelineDragTarget.overlayStart;
      }
      if (onLane && x <= endX && x >= endX - edgeSlop) {
        return TimelineDragTarget.overlayEnd;
      }

      if (onLane && x >= startX && x <= endX) {
        return TimelineDragTarget.overlayMove;
      }
      return null;
    }

    // Unfocused: body only on this lane (no outward-cap steal).
    if (!onLane || x < startX || x > endX) return null;
    _dragOverlay = overlay;
    _overlayAnchorStart = overlay.start;
    _overlayAnchorEnd = overlay.end;
    _overlayAnchorExportStart = span.start;
    _overlayAnchorExportEnd = span.end;
    _overlayDragOnBar = true;
    return TimelineDragTarget.panTimeline;
  }

  bool _musicHandleContains(
    ProjectMusic music,
    double x,
    double y, {
    required bool atStart,
  }) {
    final seq = musicSequenceSpan(music, widget.segments);
    if (seq == null) return false;
    final edgeX = _viewportXForSequence(atStart ? seq.start : seq.end);
    final top = _musicLaneTop(music.lane);
    final bottom = _musicLaneBottom(music.lane);
    return overlayEdgeHandleRect(
      edgeX,
      top: top,
      bottom: bottom,
      atStart: atStart,
    ).contains(Offset(x, y));
  }

  /// Focused music grab — null when the point is not on this clip/chrome.
  TimelineDragTarget? _focusedMusicDragTarget(
    ProjectMusic music, {
    required double x,
    required double y,
  }) {
    final seq = musicSequenceSpan(music, widget.segments);
    if (seq == null) return null;
    final startX = _viewportXForSequence(seq.start);
    final endX = _viewportXForSequence(seq.end);
    final width = endX - startX;
    final point = Offset(x, y);

    // Fade knobs can protrude slightly past the lane (volume at 0/1). Still
    // claim them before lane-bounds rejection so they never become musicMove.
    if (music.id == widget.selectedMusicId && width >= _minAudioFadeBarWidth) {
      final fade = _musicFadeDragTargetAt(
        music,
        point: point,
        startX: startX,
        endX: endX,
      );
      if (fade != null) return fade;
    }

    // Outside end-caps may sit over a neighbor in X — still only this lane in Y.
    final onHandle =
        _musicHandleContains(music, x, y, atStart: true) ||
        _musicHandleContains(music, x, y, atStart: false);
    if (onHandle) {
      return _musicDragTargetFor(music, x: x, y: y, startX: startX, endX: endX);
    }

    final top = _musicLaneTop(music.lane);
    final bottom = _musicLaneBottom(music.lane);
    if (y < top || y > bottom) return null;
    if (x < startX || x > endX) return null;

    return _musicDragTargetFor(music, x: x, y: y, startX: startX, endX: endX);
  }

  /// Exact painted-knob hit for music fade. Null when the point misses both.
  TimelineDragTarget? _musicFadeDragTargetAt(
    ProjectMusic music, {
    required Offset point,
    required double startX,
    required double endX,
  }) {
    final fadeInPt = _fadeInHandle(music, startX, endX);
    final fadeOutPt = _fadeOutHandle(music, startX, endX);
    final dIn = (point - fadeInPt).distance;
    final dOut = (point - fadeOutPt).distance;
    if (dIn <= _musicFadeHitSlop && dIn <= dOut) {
      return TimelineDragTarget.musicFadeIn;
    }
    if (dOut <= _musicFadeHitSlop) {
      return TimelineDragTarget.musicFadeOut;
    }
    return null;
  }

  bool _isMusicBand(Offset local) {
    if (widget.musicTracks.isEmpty) return false;
    if (local.dy < _scrollRegionTop || local.dy >= _bodyHeight) return false;
    final contentY = _scrollContentY(local);
    return contentY >= 0 && contentY < _musicContentHeight;
  }

  ProjectMusic? _musicAtLocal(Offset local) {
    if (!_isMusicBand(local)) return null;
    final x = local.dx.clamp(0.0, _viewportWidth);
    final contentY = _scrollContentY(local);
    final lane = (contentY / _musicLaneStride).floor();

    // Only the clip body (where audio exists) — empty lane space does not
    // steal focus / selection.
    ProjectMusic? hit;
    for (final music in widget.musicTracks) {
      if (music.lane != lane) continue;
      final seq = musicSequenceSpan(music, widget.segments);
      if (seq == null) continue;
      final startX = _viewportXForSequence(seq.start);
      final endX = _viewportXForSequence(seq.end);
      if (x >= startX && x <= endX) hit = music;
    }
    return hit;
  }

  bool _isVideoAudioDragTarget(TimelineDragTarget target) {
    return target == TimelineDragTarget.videoAudioVolume ||
        target == TimelineDragTarget.videoAudioFadeIn ||
        target == TimelineDragTarget.videoAudioFadeOut;
  }

  bool _isSegmentTrimDragTarget(TimelineDragTarget target) {
    return target == TimelineDragTarget.segmentStart ||
        target == TimelineDragTarget.segmentEnd;
  }

  /// Packed-sequence left/right of [segment], matching paint geometry.
  ({double left, double right, double top, double bottom})?
  _selectedSegmentEdgeGeometry(ClipSegment segment) {
    var sequenceOffset = Duration.zero;
    for (var i = 0; i < widget.segments.length; i++) {
      final candidate = widget.segments[i];
      if (candidate.id == segment.id) {
        if (candidate.duration <= Duration.zero) return null;
        final rawLeft = _viewportXForSequence(sequenceOffset);
        final rawRight = _viewportXForSequence(
          sequenceOffset + candidate.duration,
        );
        final bounds = segmentBlockBounds(
          rawLeft: rawLeft,
          rawRight: rawRight,
          gapBefore: i > 0,
          gapAfter: i < widget.segments.length - 1,
        );
        return (
          left: bounds.left,
          right: bounds.right,
          top: 0,
          bottom: _videoTrackHeight,
        );
      }
      sequenceOffset += candidate.duration;
    }
    return null;
  }

  TimelineDragTarget? _selectedSegmentTrimTarget(double x, double y) {
    final id = widget.selectedSegmentId;
    if (id == null || y < 0 || y >= _videoTrackHeight) return null;
    final segment = _liveSegment(_segmentById(id));
    if (segment == null) return null;
    final geo = _selectedSegmentEdgeGeometry(segment);
    if (geo == null) return null;

    final point = Offset(x, y);
    final startHandle = overlayEdgeHandleRect(
      geo.left,
      top: geo.top,
      bottom: geo.bottom,
      atStart: true,
    );
    final endHandle = overlayEdgeHandleRect(
      geo.right,
      top: geo.top,
      bottom: geo.bottom,
      atStart: false,
    );
    // Prefer trim near the painted edge inside the block too.
    const edgeSlop = 14.0;
    final onStart =
        startHandle.contains(point) ||
        (x >= geo.left &&
            x <= geo.left + edgeSlop &&
            y >= geo.top &&
            y <= geo.bottom);
    final onEnd =
        endHandle.contains(point) ||
        (x <= geo.right &&
            x >= geo.right - edgeSlop &&
            y >= geo.top &&
            y <= geo.bottom);
    if (onStart && (!onEnd || (x - geo.left).abs() <= (x - geo.right).abs())) {
      _dragSegment = segment;
      _segmentAnchorStart = segment.start;
      _segmentAnchorEnd = segment.end;
      _tapSegment = segment;
      return TimelineDragTarget.segmentStart;
    }
    if (onEnd) {
      _dragSegment = segment;
      _segmentAnchorStart = segment.start;
      _segmentAnchorEnd = segment.end;
      _tapSegment = segment;
      return TimelineDragTarget.segmentEnd;
    }
    return null;
  }

  ClipSegment? _segmentById(String? id) {
    if (id == null) return null;
    for (final segment in widget.segments) {
      if (segment.id == id) return segment;
    }
    return null;
  }

  MediaAsset? _assetForSegment(ClipSegment segment) {
    final id = segment.mediaId;
    if (id == null) return null;
    for (final asset in widget.mediaAssets) {
      if (asset.id == id) return asset;
    }
    return null;
  }

  bool _isVideoAudioBand(Offset local) {
    if (!widget.hasSourceAudio) return false;
    if (local.dy < _videoFilmstripHeight || local.dy >= _videoTrackHeight) {
      return false;
    }
    final segment = _segmentAtViewportX(local.dx);
    if (segment != null && _assetForSegment(segment)?.isImage == true) {
      return false;
    }
    return true;
  }

  double _videoAudioBandTop() => _videoFilmstripHeight;
  double _videoAudioBandBottom() => _videoTrackHeight;

  double _videoVolumeLineY(ClipSegment segment) {
    final top = _videoAudioBandTop();
    final bottom = _videoAudioBandBottom();
    // Keep in sync with [_TimelinePainter._segmentEnvelopePath] / fade handles.
    const pad = 3.0;
    final usable = (bottom - top - pad * 2).clamp(1.0, double.infinity);
    return bottom - pad - segment.volume.clamp(0.0, 1.0) * usable;
  }

  Offset _videoFadeInHandle(ClipSegment segment, double left, double right) {
    final xs = audioFadeHandleXs(
      left: left,
      right: right,
      fadeIn: segment.effectiveFadeIn,
      fadeOut: segment.effectiveFadeOut,
      duration: segment.duration,
    );
    return Offset(xs.inX, _videoVolumeLineY(segment));
  }

  Offset _videoFadeOutHandle(ClipSegment segment, double left, double right) {
    final xs = audioFadeHandleXs(
      left: left,
      right: right,
      fadeIn: segment.effectiveFadeIn,
      fadeOut: segment.effectiveFadeOut,
      duration: segment.duration,
    );
    return Offset(xs.outX, _videoVolumeLineY(segment));
  }

  TimelineDragTarget? _videoAudioDragTargetFor(
    ClipSegment segment, {
    required double x,
    required double y,
    required double startX,
    required double endX,
  }) {
    if (segment.id != widget.selectedSegmentId) return null;
    final width = endX - startX;
    if (width < _minAudioFadeBarWidth) return null;

    final fadeInPt = _videoFadeInHandle(segment, startX, endX);
    final fadeOutPt = _videoFadeOutHandle(segment, startX, endX);
    final point = Offset(x, y);
    final dIn = (point - fadeInPt).distance;
    final dOut = (point - fadeOutPt).distance;
    // Strict circle hit — only the painted knob, no expanded slop.
    if (dIn <= _musicFadeHitSlop && dIn <= dOut) {
      return TimelineDragTarget.videoAudioFadeIn;
    }
    if (dOut <= _musicFadeHitSlop) {
      return TimelineDragTarget.videoAudioFadeOut;
    }

    final volumeY = _videoVolumeLineY(segment);
    final volLeft = fadeInPt.dx + _audioFadeKnobRadius;
    final volRight = fadeOutPt.dx - _audioFadeKnobRadius;
    final inFlat = volRight > volLeft && x >= volLeft && x <= volRight;
    if (inFlat && (y - volumeY).abs() <= _musicVolumeHitSlop) {
      return TimelineDragTarget.videoAudioVolume;
    }
    // Rest of the selected audio band: keep focus, do not steal volume/fade.
    final top = _videoAudioBandTop();
    final bottom = _videoAudioBandBottom();
    if (y >= top && y <= bottom && x >= startX && x <= endX) {
      return TimelineDragTarget.selectedItemBody;
    }
    return null;
  }

  /// Same left/right as the painted audio bar (includes split gaps).
  ({double left, double right})? _segmentAudioBounds(ClipSegment target) {
    var sequenceOffset = Duration.zero;
    for (var i = 0; i < widget.segments.length; i++) {
      final segment = widget.segments[i];
      if (segment.id == target.id) {
        final rawLeft = _viewportXForSequence(sequenceOffset);
        final rawRight = _viewportXForSequence(
          sequenceOffset + segment.duration,
        );
        return segmentBlockBounds(
          rawLeft: rawLeft,
          rawRight: rawRight,
          gapBefore: i > 0,
          gapAfter: i < widget.segments.length - 1,
        );
      }
      sequenceOffset += segment.duration;
    }
    return null;
  }

  double _volumeLineY(ProjectMusic music) {
    final top = _musicLaneTop(music.lane);
    final bottom = _musicLaneBottom(music.lane);
    const pad = 4.0;
    final usable = (bottom - top - pad * 2).clamp(1.0, double.infinity);
    return bottom - pad - music.volume.clamp(0.0, 1.0) * usable;
  }

  Offset _fadeInHandle(ProjectMusic music, double left, double right) {
    final xs = audioFadeHandleXs(
      left: left,
      right: right,
      fadeIn: music.effectiveFadeIn,
      fadeOut: music.effectiveFadeOut,
      duration: music.clipDuration,
    );
    return Offset(xs.inX, _volumeLineY(music));
  }

  Offset _fadeOutHandle(ProjectMusic music, double left, double right) {
    final xs = audioFadeHandleXs(
      left: left,
      right: right,
      fadeIn: music.effectiveFadeIn,
      fadeOut: music.effectiveFadeOut,
      duration: music.clipDuration,
    );
    return Offset(xs.outX, _volumeLineY(music));
  }

  TimelineDragTarget _musicDragTargetFor(
    ProjectMusic music, {
    required double x,
    required double y,
    required double startX,
    required double endX,
  }) {
    final selected = music.id == widget.selectedMusicId;
    final width = endX - startX;
    final laneTop = _musicLaneTop(music.lane);
    final laneBottom = _musicLaneBottom(music.lane);
    final point = Offset(x, y);

    // Priority: fade circle > volume line > trim > clip move.
    if (selected && width >= _minAudioFadeBarWidth) {
      final fade = _musicFadeDragTargetAt(
        music,
        point: point,
        startX: startX,
        endX: endX,
      );
      if (fade != null) return fade;

      final fadeInPt = _fadeInHandle(music, startX, endX);
      final fadeOutPt = _fadeOutHandle(music, startX, endX);
      final volumeY = _volumeLineY(music);
      final volLeft = fadeInPt.dx + _audioFadeKnobRadius;
      final volRight = fadeOutPt.dx - _audioFadeKnobRadius;
      final inFlatZone = volRight > volLeft && x >= volLeft && x <= volRight;
      if (inFlatZone && (y - volumeY).abs() <= _musicVolumeHitSlop) {
        return TimelineDragTarget.musicVolume;
      }
    }

    final startHandle = overlayEdgeHandleRect(
      startX,
      top: laneTop,
      bottom: laneBottom,
      atStart: true,
    );
    final endHandle = overlayEdgeHandleRect(
      endX,
      top: laneTop,
      bottom: laneBottom,
      atStart: false,
    );
    final onStart = startHandle.contains(point);
    final onEnd = endHandle.contains(point);

    if (onStart && (!onEnd || (x - startX).abs() <= (x - endX).abs())) {
      return TimelineDragTarget.musicStart;
    }
    if (onEnd) {
      return TimelineDragTarget.musicEnd;
    }

    // Near the painted edge inside the body, prefer trim (finger often lands
    // just inside the clip rather than on the outside cap).
    const edgeSlop = 14.0;
    if (x >= startX &&
        x <= startX + edgeSlop &&
        y >= laneTop &&
        y <= laneBottom) {
      return TimelineDragTarget.musicStart;
    }
    if (x <= endX && x >= endX - edgeSlop && y >= laneTop && y <= laneBottom) {
      return TimelineDragTarget.musicEnd;
    }

    return TimelineDragTarget.musicMove;
  }

  TimelineDragTarget _hitTest(Offset local) {
    final x = local.dx.clamp(0.0, _viewportWidth);

    // No playhead target: it is fixed at the centre, so grabbing it would be
    // indistinguishable from panning the strip underneath it.

    _dragOverlay = null;
    _dragMusic = null;
    _tapSegment = null;
    _overlayAnchorExportStart = null;
    _overlayAnchorExportEnd = null;
    _overlayDragOnBar = false;
    _musicAnchorStart = null;
    _musicAnchorSpan = null;
    _musicAnchorVolume = null;
    _musicAnchorFadeIn = null;
    _musicAnchorFadeOut = null;
    _volumeDragFadeIn = null;
    _videoAudioAnchorFadeIn = null;
    _videoAudioAnchorFadeOut = null;

    // Focused clip wins first: its outside end-caps sit over the next clip's
    // body, so a generic lane pick would steal the grab and change selection.
    final focusedOverlay = _overlayById(widget.selectedOverlayId);
    if (focusedOverlay != null) {
      final target = _overlayDragTargetFor(focusedOverlay, local, x);
      if (target != null) return target;
    }

    final overlay = _overlayInLaneAt(local);
    if (overlay != null && overlay.id != widget.selectedOverlayId) {
      final target = _overlayDragTargetFor(overlay, local, x);
      if (target != null) return target;
    }

    // Fade knobs can sit a few px outside the music band (volume 0/1). Claim
    // them before band / video hits so they never fall through to musicMove.
    final focusedMusicEarly = _musicById(widget.selectedMusicId);
    if (focusedMusicEarly != null) {
      final seq = musicSequenceSpan(focusedMusicEarly, widget.segments);
      if (seq != null) {
        final startX = _viewportXForSequence(seq.start);
        final endX = _viewportXForSequence(seq.end);
        final width = endX - startX;
        if (width >= _minAudioFadeBarWidth) {
          final fade = _musicFadeDragTargetAt(
            focusedMusicEarly,
            point: Offset(x, local.dy),
            startX: startX,
            endX: endX,
          );
          if (fade != null) {
            _dragMusic = focusedMusicEarly;
            _musicAnchorStart = focusedMusicEarly.timelineStart;
            _musicAnchorSpan = focusedMusicEarly.clipDuration;
            _musicAnchorVolume = focusedMusicEarly.volume;
            _musicAnchorFadeIn = focusedMusicEarly.fadeIn;
            _musicAnchorFadeOut = focusedMusicEarly.fadeOut;
            if (!_selectionAnnounced) {
              _selectionAnnounced = true;
              widget.onMusicSelected?.call(focusedMusicEarly);
            }
            return fade;
          }
        }
      }
    }

    if (_isMusicBand(local)) {
      final focusedMusic = _musicById(widget.selectedMusicId);
      if (focusedMusic != null) {
        final target = _focusedMusicDragTarget(focusedMusic, x: x, y: local.dy);
        if (target != null) {
          _dragMusic = focusedMusic;
          _musicAnchorStart = focusedMusic.timelineStart;
          _musicAnchorSpan = focusedMusic.clipDuration;
          _musicAnchorVolume = focusedMusic.volume;
          _musicAnchorFadeIn = focusedMusic.fadeIn;
          _musicAnchorFadeOut = focusedMusic.fadeOut;
          if (!_selectionAnnounced) {
            _selectionAnnounced = true;
            widget.onMusicSelected?.call(focusedMusic);
          }
          return target;
        }
      }

      final music = _musicAtLocal(local);
      if (music != null && music.id != widget.selectedMusicId) {
        _dragMusic = music;
        _musicAnchorStart = music.timelineStart;
        _musicAnchorSpan = music.clipDuration;
        _musicAnchorVolume = music.volume;
        // Unfocused music: tap to select only; drag pans the timeline.
        return TimelineDragTarget.panTimeline;
      }
    }

    // Clip track: transitions, source-audio envelope, trim handles, segments.
    if (local.dy < _videoTrackHeight) {
      _dragSegment = null;
      _videoAudioAnchorVolume = null;
      _videoAudioAnchorFadeIn = null;
      _videoAudioAnchorFadeOut = null;
      _tapTransitionAfterIndex = null;
      _dragTransitionAfterIndex = null;
      _transitionAnchorDuration = null;

      final transitionIndex = _transitionAtViewportX(x, local.dy);
      if (transitionIndex != null) {
        final rect = _transitionViewportRect(transitionIndex);
        final selected = widget.selectedTransitionAfterIndex == transitionIndex;
        _tapTransitionAfterIndex = transitionIndex;
        _dragTransitionAfterIndex = transitionIndex;
        _transitionAnchorDuration =
            widget.segments[transitionIndex].transitionDuration;

        // Duration edge grips only when a real transition band exists.
        if (selected && rect != null) {
          final startHandle = Rect.fromLTWH(
            rect.left,
            rect.top,
            _transitionFocusBorderWidth + 8,
            rect.height,
          );
          final endHandle = Rect.fromLTWH(
            rect.right - _transitionFocusBorderWidth - 8,
            rect.top,
            _transitionFocusBorderWidth + 8,
            rect.height,
          );
          final point = Offset(x, local.dy);
          if (startHandle.contains(point)) {
            return TimelineDragTarget.transitionStart;
          }
          if (endHandle.contains(point)) {
            return TimelineDragTarget.transitionEnd;
          }
        }
        return TimelineDragTarget.transitionBody;
      }

      // Selected cut block: CapCut-style L/R trim before audio / global trim.
      final segmentTrim = _selectedSegmentTrimTarget(x, local.dy);
      if (segmentTrim != null) return segmentTrim;

      if (_isVideoAudioBand(local)) {
        final segment = _segmentAtViewportX(x);
        if (segment != null) {
          _dragSegment = segment;
          _videoAudioAnchorVolume = segment.volume;
          _videoAudioAnchorFadeIn = segment.fadeIn;
          _videoAudioAnchorFadeOut = segment.fadeOut;
          _tapSegment = segment;
          final bounds = _segmentAudioBounds(segment);
          if (bounds != null) {
            final audioTarget = _videoAudioDragTargetFor(
              segment,
              x: x,
              y: local.dy,
              startX: bounds.left,
              endX: bounds.right,
            );
            if (audioTarget != null) {
              // Select immediately so the envelope lights up while dragging.
              if (!_selectionAnnounced) {
                _selectionAnnounced = true;
                widget.onSegmentSelected?.call(segment);
              }
              return audioTarget;
            }
          }
          // Selected audio strip without a knob: pan until long-press reorder.
          _tapSegment = segment;
          _dragSegment = segment;
        }
      }

      _tapSegment = _segmentAtViewportX(x) ?? _tapSegment;
      if (_tapSegment != null) {
        _dragSegment = _tapSegment;
      }
    }

    return TimelineDragTarget.panTimeline;
  }

  bool _freezesCommittedDuration(TimelineDragTarget target) {
    return target == TimelineDragTarget.overlayMove ||
        target == TimelineDragTarget.overlayStart ||
        target == TimelineDragTarget.overlayEnd ||
        target == TimelineDragTarget.musicMove ||
        target == TimelineDragTarget.musicStart ||
        target == TimelineDragTarget.musicEnd;
  }

  Duration get _pictureEnd => exportTimelineDuration(widget.segments);

  void _setPictureEndGuideVisible(bool visible) {
    if (_pictureEndGuideVisible == visible) return;
    setState(() => _pictureEndGuideVisible = visible);
  }

  /// Soft-snap [edge] onto picture EOF when within [_pictureEndSnapPx].
  Duration _snapEdgeToPictureEnd(Duration edge, {required double msPerPx}) {
    final pictureEnd = _pictureEnd;
    if (pictureEnd <= Duration.zero || msPerPx <= 0) return edge;
    final threshMs = (_pictureEndSnapPx * msPerPx).round().clamp(1, 1 << 30);
    if ((edge.inMilliseconds - pictureEnd.inMilliseconds).abs() <= threshMs) {
      return pictureEnd;
    }
    return edge;
  }

  void _updatePictureEndGuideForEdges(
    Iterable<Duration> edges, {
    required double msPerPx,
  }) {
    final pictureEnd = _pictureEnd;
    if (pictureEnd <= Duration.zero || msPerPx <= 0) {
      _setPictureEndGuideVisible(false);
      return;
    }
    final guideMs = (_pictureEndGuidePx * msPerPx).round().clamp(1, 1 << 30);
    final near = edges.any(
      (e) => (e.inMilliseconds - pictureEnd.inMilliseconds).abs() <= guideMs,
    );
    _setPictureEndGuideVisible(near);
  }

  /// Keep span length; snap the closer edge onto picture EOF when in range.
  ({Duration start, Duration end}) _snapSpanToPictureEnd({
    required Duration start,
    required int spanMs,
    required double msPerPx,
  }) {
    final safeSpan = math.max(1, spanMs);
    var nextStart = start < Duration.zero ? Duration.zero : start;
    var nextEnd = nextStart + Duration(milliseconds: safeSpan);
    final pictureEnd = _pictureEnd;
    if (pictureEnd <= Duration.zero || msPerPx <= 0) {
      return (start: nextStart, end: nextEnd);
    }
    final threshMs = (_pictureEndSnapPx * msPerPx).round().clamp(1, 1 << 30);
    final startDist = (nextStart.inMilliseconds - pictureEnd.inMilliseconds)
        .abs();
    final endDist = (nextEnd.inMilliseconds - pictureEnd.inMilliseconds).abs();
    if (endDist <= threshMs && endDist <= startDist) {
      nextEnd = pictureEnd;
      nextStart = nextEnd - Duration(milliseconds: safeSpan);
      if (nextStart < Duration.zero) {
        nextStart = Duration.zero;
        nextEnd = nextStart + Duration(milliseconds: safeSpan);
      }
    } else if (startDist <= threshMs) {
      nextStart = pictureEnd;
      nextEnd = nextStart + Duration(milliseconds: safeSpan);
    }
    return (start: nextStart, end: nextEnd);
  }

  void _freezeCommittedDurationIfNeeded() {
    if (!_freezesCommittedDuration(_dragTarget)) return;
    if (_frozenEnvelopeDuration != null) return;
    _frozenEnvelopeDuration = _sequenceDuration;
    _frozenScaleReference = _scaleReference;
    _frozenEditableDuration =
        _sequenceDuration + timelineTrailingEditPad(_sequenceDuration);
  }

  void _beginSingle(Offset local) {
    _didMove = false;
    _maxTravelFromDown = 0;
    _dragAxis = null;
    _selectionAnnounced = false;
    _volumeDragFadeIn = null;
    _pointerDownLocal = local;
    _lastSingleLocal = local;
    _panAnchorSequenceTime = null;
    _cancelSegmentLongPress();
    _dragTarget = _hitTest(local);
    _volumeDragFadeIn = _fadeSideForVolumeDrag(local);
    // Handles + text/music moves lock against lane-scroll steal. Empty-area
    // pans leave axis open so a dominant vertical drag can scroll lanes.
    if (_locksHorizontalAxis(_dragTarget)) {
      _dragAxis = Axis.horizontal;
    } else if (_dragTarget == TimelineDragTarget.panTimeline) {
      _panAnchorSequenceTime = _sequenceTimeAtViewportX(_viewportWidth / 2);
    }
    _freezeCommittedDurationIfNeeded();
    _scheduleSegmentLongPressIfNeeded(local);
    // Repaint so press highlights show immediately.
    if (_hasPressHighlight) setState(() {});
  }

  /// Left half of the clip → fade-in; right half → fade-out.
  bool? _fadeSideForVolumeDrag(Offset local) {
    if (_dragTarget == TimelineDragTarget.musicVolume) {
      final music = _dragMusic;
      if (music == null) return null;
      final seq = musicSequenceSpan(music, widget.segments);
      if (seq == null) return null;
      final startX = _viewportXForSequence(seq.start);
      final endX = _viewportXForSequence(seq.end);
      return local.dx < (startX + endX) / 2;
    }
    if (_dragTarget == TimelineDragTarget.videoAudioVolume) {
      final segment = _dragSegment ?? _tapSegment;
      if (segment == null) return null;
      final bounds = _segmentAudioBounds(segment);
      if (bounds == null) return null;
      return local.dx < (bounds.left + bounds.right) / 2;
    }
    return null;
  }

  void _cancelSegmentLongPress() {
    _segmentLongPressTimer?.cancel();
    _segmentLongPressTimer = null;
    _longPressCandidate = null;
  }

  void _scheduleSegmentLongPressIfNeeded(Offset local) {
    if (widget.onSegmentsReordered == null) return;
    if (widget.segments.length < 2) return;
    if (local.dy < 0 || local.dy >= _videoTrackHeight) return;
    if (_isSegmentTrimDragTarget(_dragTarget) ||
        _isVideoAudioDragTarget(_dragTarget) ||
        _dragTarget == TimelineDragTarget.transitionBody ||
        _dragTarget == TimelineDragTarget.transitionStart ||
        _dragTarget == TimelineDragTarget.transitionEnd) {
      return;
    }
    final segment = _tapSegment ?? _segmentAtViewportX(local.dx);
    if (segment == null) return;
    _longPressCandidate = segment;
    _segmentLongPressTimer = Timer(_segmentReorderLongPress, () {
      if (!mounted) return;
      final candidate = _longPressCandidate;
      if (candidate == null || candidate.id != segment.id) return;
      if (_maxTravelFromDown >= _segmentReorderLongPressSlop) return;
      _enterSegmentReorder(candidate);
    });
  }

  void _enterSegmentReorder(ClipSegment segment) {
    _cancelSegmentLongPress();
    HapticFeedback.mediumImpact();
    // Fixed equal-width strip: slot 0..n stay put; the hole moves with the
    // dragged index so neighbors slide into place (A,C,B — not C … A,B).
    final homeLeft = _reorderHomeLeftForSegment(segment);
    final from = widget.segments.indexWhere((s) => s.id == segment.id);
    final stride = _videoTrackHeight + _segmentReorderCellGap;
    final stripLeft = from >= 0 ? homeLeft - from * stride : homeLeft;
    final fingerX = _pointerDownLocal?.dx ?? (homeLeft + _videoTrackHeight / 2);
    setState(() {
      _segmentReorderActive = true;
      _segmentReorderDraggingId = segment.id;
      _segmentReorderPreview = List<ClipSegment>.of(widget.segments);
      _segmentReorderFingerX = fingerX;
      _segmentReorderStripLeft = stripLeft;
      _dragTarget = TimelineDragTarget.selectedItemBody;
      _dragSegment = segment;
      _tapSegment = segment;
      _dragAxis = Axis.horizontal;
      _panAnchorSequenceTime = null;
    });
    if (!_selectionAnnounced) {
      _selectionAnnounced = true;
      widget.onSegmentSelected?.call(segment);
    }
  }

  /// Equal-width cell left for [target], centered on its packed clip.
  double _reorderHomeLeftForSegment(ClipSegment target) {
    final cell = _videoTrackHeight;
    var sequenceOffset = Duration.zero;
    for (var i = 0; i < widget.segments.length; i++) {
      final segment = widget.segments[i];
      if (segment.id == target.id) {
        final rawLeft = _viewportXForSequence(sequenceOffset);
        final rawRight = _viewportXForSequence(
          sequenceOffset + segment.duration,
        );
        final bounds = segmentBlockBounds(
          rawLeft: rawLeft,
          rawRight: rawRight,
          gapBefore: i > 0,
          gapAfter: i < widget.segments.length - 1,
        );
        final center = (bounds.left + bounds.right) / 2;
        return center - cell / 2;
      }
      sequenceOffset += segment.duration;
    }
    final finger = _pointerDownLocal?.dx ?? 0;
    return finger - cell / 2;
  }

  bool get _hasPressHighlight =>
      _pressedVolumeSegmentId != null ||
      _pressedVolumeMusicId != null ||
      _pressedSegmentHandleAtStart != null ||
      _pressedMusicHandleAtStart != null ||
      _pressedOverlayHandleAtStart != null ||
      _pressedMusicFadeAtIn != null ||
      _pressedSegmentFadeAtIn != null ||
      _pressedMusicMove ||
      _pressedOverlayMove ||
      _pressedSegmentMove;

  String? get _pressedVolumeSegmentId {
    if (_dragTarget == TimelineDragTarget.videoAudioVolume ||
        _dragTarget == TimelineDragTarget.videoAudioFadeIn ||
        _dragTarget == TimelineDragTarget.videoAudioFadeOut) {
      return _dragSegment?.id ?? _tapSegment?.id;
    }
    return null;
  }

  String? get _pressedVolumeMusicId {
    if (_dragTarget == TimelineDragTarget.musicVolume ||
        _dragTarget == TimelineDragTarget.musicFadeIn ||
        _dragTarget == TimelineDragTarget.musicFadeOut) {
      return _dragMusic?.id;
    }
    return null;
  }

  /// null = idle; true = start cap; false = end cap.
  bool? get _pressedSegmentHandleAtStart {
    if (_dragTarget == TimelineDragTarget.segmentStart) return true;
    if (_dragTarget == TimelineDragTarget.segmentEnd) return false;
    return null;
  }

  bool? get _pressedMusicHandleAtStart {
    if (_dragTarget == TimelineDragTarget.musicStart) return true;
    if (_dragTarget == TimelineDragTarget.musicEnd) return false;
    return null;
  }

  bool? get _pressedOverlayHandleAtStart {
    if (_dragTarget == TimelineDragTarget.overlayStart) return true;
    if (_dragTarget == TimelineDragTarget.overlayEnd) return false;
    return null;
  }

  /// null = idle; true = fade-in knob; false = fade-out knob.
  bool? get _pressedMusicFadeAtIn {
    if (_dragTarget == TimelineDragTarget.musicFadeIn) return true;
    if (_dragTarget == TimelineDragTarget.musicFadeOut) return false;
    if (_dragTarget == TimelineDragTarget.musicVolume) return _volumeDragFadeIn;
    return null;
  }

  bool? get _pressedSegmentFadeAtIn {
    if (_dragTarget == TimelineDragTarget.videoAudioFadeIn) return true;
    if (_dragTarget == TimelineDragTarget.videoAudioFadeOut) return false;
    if (_dragTarget == TimelineDragTarget.videoAudioVolume) {
      return _volumeDragFadeIn;
    }
    return null;
  }

  bool get _pressedMusicMove => _dragTarget == TimelineDragTarget.musicMove;

  bool get _pressedOverlayMove => _dragTarget == TimelineDragTarget.overlayMove;

  /// Video clip body press chrome — hidden during long-press reorder.
  bool get _pressedSegmentMove =>
      !_segmentReorderActive &&
      _dragTarget == TimelineDragTarget.selectedItemBody &&
      (_dragSegment != null || _tapSegment != null);

  /// True for gestures that must not be stolen by vertical lane scroll.
  ///
  /// Text/music *moves* are 2D (time + lane): vertical dy changes the lane,
  /// it must never flip the target to [scrollLanes] mid-drag.
  bool _locksHorizontalAxis(TimelineDragTarget target) {
    if (_isSegmentTrimDragTarget(target) ||
        _isVideoAudioDragTarget(target) ||
        target == TimelineDragTarget.trimStart ||
        target == TimelineDragTarget.trimEnd ||
        target == TimelineDragTarget.overlayStart ||
        target == TimelineDragTarget.overlayEnd ||
        target == TimelineDragTarget.musicStart ||
        target == TimelineDragTarget.musicEnd ||
        target == TimelineDragTarget.musicVolume ||
        target == TimelineDragTarget.musicFadeIn ||
        target == TimelineDragTarget.musicFadeOut ||
        target == TimelineDragTarget.transitionStart ||
        target == TimelineDragTarget.transitionEnd) {
      return true;
    }
    // Keep clip moves on the item — empty-area pans still scroll lanes.
    if (target == TimelineDragTarget.overlayMove ||
        target == TimelineDragTarget.musicMove) {
      return true;
    }
    // Selected video body / transition: lock only when nothing to scroll.
    if (!_lanesScrollable) {
      return target == TimelineDragTarget.selectedItemBody ||
          target == TimelineDragTarget.transitionBody;
    }
    return false;
  }

  /// Vertical wins only when there is something to scroll, so the gesture is
  /// never swallowed by a lane area that cannot move.
  ///
  /// Text/music moves stay horizontal-axis (lane still follows finger Y).
  Axis? _resolveDragAxis(Offset local) {
    final down = _pointerDownLocal;
    if (down == null) return Axis.horizontal;
    final travel = local - down;
    if (travel.distance < _axisSlop) return null;
    if (_dragTarget == TimelineDragTarget.overlayMove ||
        _dragTarget == TimelineDragTarget.musicMove) {
      return Axis.horizontal;
    }
    if (travel.dy.abs() > travel.dx.abs() && _lanesScrollable) {
      return Axis.vertical;
    }
    return Axis.horizontal;
  }

  void _updateSingle(Offset local) {
    final previous = _lastSingleLocal ?? local;
    final delta = local - previous;
    if (delta.dx.abs() > 0.5 || delta.dy.abs() > 0.5) {
      _didMove = true;
    }
    final down = _pointerDownLocal;
    if (down != null) {
      final fromDown = (local - down).distance;
      if (fromDown > _maxTravelFromDown) _maxTravelFromDown = fromDown;
      if (_segmentLongPressTimer != null &&
          fromDown >= _segmentReorderLongPressSlop) {
        _cancelSegmentLongPress();
      }
    }

    if (_dragAxis == null) {
      final axis = _resolveDragAxis(local);
      if (axis == null) return; // still inside the slop
      _dragAxis = axis;
      // Never demote a text/music move into lane scroll — vertical dy is lane.
      if (axis == Axis.vertical &&
          _dragTarget != TimelineDragTarget.overlayMove &&
          _dragTarget != TimelineDragTarget.musicMove) {
        _dragTarget = TimelineDragTarget.scrollLanes;
      }
      // Selection is pointer-up only — never announce here or drag pans
      // would steal focus from neighboring clips.
    }

    _lastSingleLocal = local;
    final x = local.dx.clamp(0.0, _viewportWidth);

    switch (_dragTarget) {
      case TimelineDragTarget.scrollLanes:
        _scrollLanesBy(-delta.dy);
      case TimelineDragTarget.selectedItemBody:
        _updateSegmentReorder(x);
      case TimelineDragTarget.panTimeline:
        final down = _pointerDownLocal;
        final anchor = _panAnchorSequenceTime;
        if (down == null || anchor == null) return;
        final msPerPx = _msPerPx;
        final totalDeltaMs = ((local.dx - down.dx) * msPerPx).round();
        final maxMs = _maxPanSequenceTime.inMilliseconds;
        var nextMs = anchor.inMilliseconds - totalDeltaMs;
        if (nextMs >= maxMs) {
          nextMs = maxMs;
          _panPinnedToEnd = true;
        } else if (_panPinnedToEnd) {
          final unpinMs = (_panEndUnpinSlopPx * msPerPx).round();
          if (nextMs > maxMs - unpinMs) {
            nextMs = maxMs;
          } else {
            _panPinnedToEnd = false;
          }
        }
        if (nextMs < 0) nextMs = 0;
        if (nextMs > maxMs) nextMs = maxMs;
        widget.onPlayheadChanged(
          _uiTimeFromSequence(Duration(milliseconds: nextMs)),
        );
      case TimelineDragTarget.trimStart:
        if (widget.segments.isEmpty) return;
        final t = _timeAtViewportX(x);
        final maxStart = widget.segments.first.end - minTrimDuration;
        final next = clampDuration(t, Duration.zero, maxStart);
        _previewEdgeDragTime(next);
        widget.onTrimStartChanged(next);
      case TimelineDragTarget.trimEnd:
        if (widget.segments.isEmpty) return;
        final t = _timeAtViewportX(x);
        final minEnd = widget.segments.last.start + minTrimDuration;
        final next = clampDuration(t, minEnd, widget.duration);
        _previewEdgeDragTime(next);
        widget.onTrimEndChanged(next);
      case TimelineDragTarget.segmentStart:
        final segment = _liveSegment(_dragSegment) ?? _dragSegment;
        final anchorStart = _segmentAnchorStart;
        final downLocal = _pointerDownLocal;
        if (segment == null || anchorStart == null || downLocal == null) {
          return;
        }
        final asset = _assetForSegment(segment);
        if (asset != null && asset.isImage) return;
        // Drag right → later source start (trim head); followers ripple via pack.
        final sourceMsPerPx = _msPerPx * segment.speed;
        final deltaMs = ((x - downLocal.dx) * sourceMsPerPx).round();
        final desired = Duration(
          milliseconds: anchorStart.inMilliseconds + deltaMs,
        );
        final minStart = segmentTrimMinStart(widget.segments, segment);
        final maxStart = segment.end - sourceSpan(segment, minTrimDuration);
        final clamped = maxStart < minStart
            ? segment.start
            : clampDuration(desired, minStart, maxStart);
        _updateTrimLimitGlow(
          atStart: true,
          desiredMs: desired.inMilliseconds,
          clampedMs: clamped.inMilliseconds,
          msPerPx: sourceMsPerPx,
        );
        final next = trimSegmentStart(
          widget.segments,
          segment,
          nextStart: desired,
          asset: asset,
          sourceDuration: widget.duration,
        );
        if (next != null) {
          // Mutate pack first so edge preview/rebuild uses the dragged lengths
          // (not the pre-drag duration clamp / stale compositor).
          widget.onSegmentChanged?.call(next);
          _previewEdgeDragTime(next.start, forSegment: next);
        }
      case TimelineDragTarget.segmentEnd:
        final segment = _liveSegment(_dragSegment) ?? _dragSegment;
        final anchorEnd = _segmentAnchorEnd;
        final downLocal = _pointerDownLocal;
        if (segment == null || anchorEnd == null || downLocal == null) {
          return;
        }
        final asset = _assetForSegment(segment);
        final sourceMsPerPx = _msPerPx * segment.speed;
        final deltaMs = ((x - downLocal.dx) * sourceMsPerPx).round();
        final desired = Duration(
          milliseconds: anchorEnd.inMilliseconds + deltaMs,
        );
        final minEnd = segment.start + sourceSpan(segment, minTrimDuration);
        final maxEnd = segmentTrimMaxEnd(
          widget.segments,
          segment,
          asset: asset,
          sourceDuration: widget.duration,
        );
        final clamped = maxEnd < minEnd
            ? segment.end
            : clampDuration(desired, minEnd, maxEnd);
        _updateTrimLimitGlow(
          atStart: false,
          desiredMs: desired.inMilliseconds,
          clampedMs: clamped.inMilliseconds,
          msPerPx: sourceMsPerPx,
        );
        final next = trimSegmentEnd(
          widget.segments,
          segment,
          nextEnd: desired,
          asset: asset,
          sourceDuration: widget.duration,
        );
        if (next != null) {
          widget.onSegmentChanged?.call(next);
          _previewEdgeDragTime(
            next.end > next.start
                ? next.end - const Duration(milliseconds: 1)
                : next.end,
            forSegment: next,
          );
        }
      case TimelineDragTarget.overlayStart:
        final overlay = _dragOverlay;
        final anchorStart = _overlayAnchorStart;
        final downLocal = _pointerDownLocal;
        if (overlay == null || anchorStart == null || downLocal == null) {
          return;
        }
        final msPerPx = _msPerPx;
        final totalDeltaMs = ((x - downLocal.dx) * msPerPx).round();
        final minStart = _overlayTrimMinStart(overlay);
        final maxStart = overlay.end - minOverlayDuration;
        var desired = Duration(
          milliseconds: anchorStart.inMilliseconds + totalDeltaMs,
        );
        desired = _snapEdgeToPictureEnd(desired, msPerPx: msPerPx);
        _updatePictureEndGuideForEdges([desired], msPerPx: msPerPx);
        final nextStart = clampDuration(desired, minStart, maxStart);
        _updateTrimLimitGlow(
          atStart: true,
          desiredMs: desired.inMilliseconds,
          clampedMs: nextStart.inMilliseconds,
          msPerPx: msPerPx,
        );
        _previewEdgeDragTime(nextStart);
        widget.onOverlayChanged(overlay.copyWith(start: nextStart));
      case TimelineDragTarget.overlayEnd:
        final overlay = _dragOverlay;
        final anchorStart = _overlayAnchorStart;
        final anchorEnd = _overlayAnchorEnd;
        final downLocal = _pointerDownLocal;
        if (overlay == null ||
            anchorStart == null ||
            anchorEnd == null ||
            downLocal == null) {
          return;
        }
        final msPerPx = _msPerPx;
        final totalDeltaMs = ((x - downLocal.dx) * msPerPx).round();
        final minEnd = overlay.start + minOverlayDuration;
        final maxEnd = _overlayTrimMaxEnd(overlay);
        var desired = Duration(
          milliseconds: anchorEnd.inMilliseconds + totalDeltaMs,
        );
        desired = _snapEdgeToPictureEnd(desired, msPerPx: msPerPx);
        _updatePictureEndGuideForEdges([desired], msPerPx: msPerPx);
        final nextEnd = clampDuration(desired, minEnd, maxEnd);
        _updateTrimLimitGlow(
          atStart: false,
          desiredMs: desired.inMilliseconds,
          clampedMs: nextEnd.inMilliseconds,
          msPerPx: msPerPx,
        );
        _previewEdgeDragTime(nextEnd);
        widget.onOverlayChanged(overlay.copyWith(end: nextEnd));
      case TimelineDragTarget.overlayMove:
        final overlay = _dragOverlay;
        final anchorStart = _overlayAnchorStart;
        final anchorEnd = _overlayAnchorEnd;
        final exportStart = _overlayAnchorExportStart;
        final exportEnd = _overlayAnchorExportEnd;
        final downLocal = _pointerDownLocal;
        if (overlay == null ||
            anchorStart == null ||
            anchorEnd == null ||
            exportStart == null ||
            exportEnd == null ||
            downLocal == null) {
          return;
        }

        final msPerPx = _msPerPx;
        final totalDeltaMs = ((x - downLocal.dx) * msPerPx).round();
        final targetLane = _textLaneAtLocal(local, currentLane: overlay.lane);

        // Multi-source / packed clock: overlay.start/end are already sequence
        // times (see overlayTimelineSpan). Mapping through
        // exportTimeToSourceTime jumps to each clip's local in-point when the
        // drag crosses a cut under the centre playhead — the text snaps back.
        if (_usesPackedPlayhead ||
            segmentsUseLocalMediaClocks(widget.segments)) {
          final spanMs = math.max(
            minOverlayDuration.inMilliseconds,
            exportEnd.inMilliseconds - exportStart.inMilliseconds,
          );
          var nextStart = Duration(
            milliseconds: exportStart.inMilliseconds + totalDeltaMs,
          );
          if (nextStart < Duration.zero) nextStart = Duration.zero;
          final snapped = _snapSpanToPictureEnd(
            start: nextStart,
            spanMs: spanMs,
            msPerPx: msPerPx,
          );
          nextStart = snapped.start;
          final nextEnd = snapped.end;
          _updatePictureEndGuideForEdges([
            nextStart,
            nextEnd,
          ], msPerPx: msPerPx);
          widget.onOverlayChanged(
            overlay.copyWith(start: nextStart, end: nextEnd, lane: targetLane),
          );
          break;
        }

        final sourceSpanMs =
            anchorEnd.inMilliseconds - anchorStart.inMilliseconds;
        var nextExportStart = Duration(
          milliseconds: exportStart.inMilliseconds + totalDeltaMs,
        );
        if (nextExportStart < Duration.zero) {
          nextExportStart = Duration.zero;
        }
        final snappedExport = _snapSpanToPictureEnd(
          start: nextExportStart,
          spanMs: sourceSpanMs,
          msPerPx: msPerPx,
        );
        nextExportStart = snappedExport.start;
        _updatePictureEndGuideForEdges([
          snappedExport.start,
          snappedExport.end,
        ], msPerPx: msPerPx);

        final nextStart = exportTimeToSourceTime(
          widget.segments,
          nextExportStart,
        );
        final nextEnd = Duration(
          milliseconds: nextStart.inMilliseconds + sourceSpanMs,
        );
        widget.onOverlayChanged(
          overlay.copyWith(start: nextStart, end: nextEnd, lane: targetLane),
        );
      case TimelineDragTarget.musicMove:
        final music = _dragMusic;
        final anchorStart = _musicAnchorStart;
        final anchorSpan = _musicAnchorSpan;
        final downLocal = _pointerDownLocal;
        if (music == null ||
            anchorStart == null ||
            anchorSpan == null ||
            downLocal == null) {
          return;
        }
        final msPerPx = _msPerPx;
        final totalDeltaMs = ((x - downLocal.dx) * msPerPx).round();
        var nextStart = Duration(
          milliseconds: anchorStart.inMilliseconds + totalDeltaMs,
        );
        if (nextStart < Duration.zero) nextStart = Duration.zero;
        final snapped = _snapSpanToPictureEnd(
          start: nextStart,
          spanMs: anchorSpan.inMilliseconds,
          msPerPx: msPerPx,
        );
        nextStart = snapped.start;
        _updatePictureEndGuideForEdges([
          snapped.start,
          snapped.end,
        ], msPerPx: msPerPx);
        final targetLane = _musicLaneAtLocal(local, currentLane: music.lane);
        widget.onMusicChanged?.call(
          music.copyWith(timelineStart: nextStart, lane: targetLane),
        );
      case TimelineDragTarget.musicEnd:
        final music = _liveMusic(_dragMusic) ?? _dragMusic;
        final anchorStart = _musicAnchorStart;
        final anchorSpan = _musicAnchorSpan;
        final downLocal = _pointerDownLocal;
        if (music == null ||
            anchorStart == null ||
            anchorSpan == null ||
            downLocal == null) {
          return;
        }
        final msPerPx = _msPerPx;
        final totalDeltaMs = ((x - downLocal.dx) * msPerPx).round();
        final minEnd = music.timelineStart + minMusicClipDuration;
        // iMovie-style: extend reveals more of the file at 1x. Never past EOF.
        // Until fileDuration is known, only allow shortening (not extending).
        final maxFromFile = music.fileDuration == null
            ? music.timelineEnd
            : music.timelineStart + (music.fileDuration! - music.sourceOffset);
        final neighborWall = _musicTrimMaxEnd(music);
        var desired = Duration(
          milliseconds:
              (anchorStart + anchorSpan).inMilliseconds + totalDeltaMs,
        );
        desired = _snapEdgeToPictureEnd(desired, msPerPx: msPerPx);
        _updatePictureEndGuideForEdges([desired], msPerPx: msPerPx);
        var nextEnd = clampDuration(desired, minEnd, neighborWall);
        if (nextEnd > maxFromFile) nextEnd = maxFromFile;
        _updateTrimLimitGlow(
          atStart: false,
          desiredMs: desired.inMilliseconds,
          clampedMs: nextEnd.inMilliseconds,
          msPerPx: msPerPx,
        );
        final nextClip = nextEnd - music.timelineStart;
        if (nextClip < minMusicClipDuration) return;
        if (music.fileDuration != null) {
          final maxClip = music.fileDuration! - music.sourceOffset;
          if (nextClip > maxClip) return;
        }
        _previewEdgeDragTime(music.timelineStart + nextClip);
        widget.onMusicChanged?.call(music.copyWith(clipDuration: nextClip));
      case TimelineDragTarget.musicStart:
        final music = _liveMusic(_dragMusic) ?? _dragMusic;
        if (music == null) return;
        final msPerPx = _msPerPx;
        var t = _timeAtViewportX(x);
        t = _snapEdgeToPictureEnd(t, msPerPx: msPerPx);
        _updatePictureEndGuideForEdges([t], msPerPx: msPerPx);
        final neighborWall = _musicTrimMinStart(music);
        final maxStart = music.timelineEnd - minMusicClipDuration;
        // Earliest start that keeps sourceOffset >= 0 (file head).
        // Do NOT early-return on overshoot — that freezes the trim mid-drag.
        final fileHeadStart = music.timelineStart - music.sourceOffset;
        var minStart = neighborWall;
        if (fileHeadStart > minStart) minStart = fileHeadStart;
        if (minStart > maxStart) return;

        final nextStart = clampDuration(t, minStart, maxStart);
        _updateTrimLimitGlow(
          atStart: true,
          desiredMs: t.inMilliseconds,
          clampedMs: nextStart.inMilliseconds,
          msPerPx: msPerPx,
        );
        final delta = nextStart - music.timelineStart;
        if (delta == Duration.zero) {
          _previewEdgeDragTime(nextStart);
          return;
        }

        final nextOffset = music.sourceOffset + delta;
        final nextClip = music.clipDuration - delta;
        if (nextOffset.isNegative || nextClip < minMusicClipDuration) return;
        if (music.fileDuration != null &&
            nextOffset + nextClip > music.fileDuration!) {
          return;
        }
        _previewEdgeDragTime(nextStart);
        widget.onMusicChanged?.call(
          music.copyWith(
            timelineStart: nextStart,
            sourceOffset: nextOffset,
            clipDuration: nextClip,
          ),
        );
      case TimelineDragTarget.musicVolume:
        final music = _liveMusic(_dragMusic);
        final downLocal = _pointerDownLocal;
        final anchorVolume = _musicAnchorVolume;
        if (music == null || downLocal == null || anchorVolume == null) return;
        // Y → volume; X → fade-in (left half) or fade-out (right half).
        final volume = _musicVolumeFromDrag(downLocal, local);
        final fadeInSide = _volumeDragFadeIn;
        if (fadeInSide == true) {
          final anchor = _musicAnchorFadeIn;
          if (anchor == null) return;
          final deltaMs = ((x - downLocal.dx) * _msPerPx).round();
          final fade = clampDuration(
            Duration(milliseconds: anchor.inMilliseconds + deltaMs),
            Duration.zero,
            music.maxFadeIn,
          );
          widget.onMusicChanged?.call(
            music.copyWith(volume: volume, fadeIn: fade),
          );
        } else if (fadeInSide == false) {
          final anchor = _musicAnchorFadeOut;
          if (anchor == null) return;
          final deltaMs = ((downLocal.dx - x) * _msPerPx).round();
          final fade = clampDuration(
            Duration(milliseconds: anchor.inMilliseconds + deltaMs),
            Duration.zero,
            music.maxFadeOut,
          );
          widget.onMusicChanged?.call(
            music.copyWith(volume: volume, fadeOut: fade),
          );
        } else {
          widget.onMusicChanged?.call(music.copyWith(volume: volume));
        }
      case TimelineDragTarget.musicFadeIn:
        final music = _liveMusic(_dragMusic);
        final downLocal = _pointerDownLocal;
        final anchor = _musicAnchorFadeIn;
        if (music == null || downLocal == null || anchor == null) return;
        // X → fade-in; Y → volume (same as the volume line).
        final deltaMs = ((x - downLocal.dx) * _msPerPx).round();
        final fade = clampDuration(
          Duration(milliseconds: anchor.inMilliseconds + deltaMs),
          Duration.zero,
          music.maxFadeIn,
        );
        widget.onMusicChanged?.call(
          music.copyWith(
            fadeIn: fade,
            volume: _musicVolumeFromDrag(downLocal, local),
          ),
        );
      case TimelineDragTarget.musicFadeOut:
        final music = _liveMusic(_dragMusic);
        final downLocal = _pointerDownLocal;
        final anchor = _musicAnchorFadeOut;
        if (music == null || downLocal == null || anchor == null) return;
        // Drag left (toward clip end) → longer fade-out; Y → volume.
        final deltaMs = ((downLocal.dx - x) * _msPerPx).round();
        final fade = clampDuration(
          Duration(milliseconds: anchor.inMilliseconds + deltaMs),
          Duration.zero,
          music.maxFadeOut,
        );
        widget.onMusicChanged?.call(
          music.copyWith(
            fadeOut: fade,
            volume: _musicVolumeFromDrag(downLocal, local),
          ),
        );
      case TimelineDragTarget.videoAudioVolume:
        final segment = _liveSegment(_dragSegment);
        final downLocal = _pointerDownLocal;
        final anchorVolume = _videoAudioAnchorVolume;
        if (segment == null || downLocal == null || anchorVolume == null) {
          return;
        }
        // Y → volume; X → fade-in (left half) or fade-out (right half).
        final volume = _videoAudioVolumeFromDrag(downLocal, local);
        final fadeInSide = _volumeDragFadeIn;
        if (fadeInSide == true) {
          final anchor = _videoAudioAnchorFadeIn;
          if (anchor == null) return;
          final deltaMs = ((x - downLocal.dx) * _msPerPx).round();
          final fade = clampDuration(
            Duration(milliseconds: anchor.inMilliseconds + deltaMs),
            Duration.zero,
            segment.maxFadeIn,
          );
          widget.onSegmentChanged?.call(
            segment.copyWith(volume: volume, fadeIn: fade),
          );
        } else if (fadeInSide == false) {
          final anchor = _videoAudioAnchorFadeOut;
          if (anchor == null) return;
          final deltaMs = ((downLocal.dx - x) * _msPerPx).round();
          final fade = clampDuration(
            Duration(milliseconds: anchor.inMilliseconds + deltaMs),
            Duration.zero,
            segment.maxFadeOut,
          );
          widget.onSegmentChanged?.call(
            segment.copyWith(volume: volume, fadeOut: fade),
          );
        } else {
          widget.onSegmentChanged?.call(segment.copyWith(volume: volume));
        }
      case TimelineDragTarget.videoAudioFadeIn:
        final segment = _liveSegment(_dragSegment);
        final downLocal = _pointerDownLocal;
        final anchor = _videoAudioAnchorFadeIn;
        if (segment == null || downLocal == null || anchor == null) return;
        final deltaMs = ((x - downLocal.dx) * _msPerPx).round();
        final fade = clampDuration(
          Duration(milliseconds: anchor.inMilliseconds + deltaMs),
          Duration.zero,
          segment.maxFadeIn,
        );
        widget.onSegmentChanged?.call(
          segment.copyWith(
            fadeIn: fade,
            volume: _videoAudioVolumeFromDrag(downLocal, local),
          ),
        );
      case TimelineDragTarget.videoAudioFadeOut:
        final segment = _liveSegment(_dragSegment);
        final downLocal = _pointerDownLocal;
        final anchor = _videoAudioAnchorFadeOut;
        if (segment == null || downLocal == null || anchor == null) return;
        final deltaMs = ((downLocal.dx - x) * _msPerPx).round();
        final fade = clampDuration(
          Duration(milliseconds: anchor.inMilliseconds + deltaMs),
          Duration.zero,
          segment.maxFadeOut,
        );
        widget.onSegmentChanged?.call(
          segment.copyWith(
            fadeOut: fade,
            volume: _videoAudioVolumeFromDrag(downLocal, local),
          ),
        );
      case TimelineDragTarget.transitionBody:
        break;
      case TimelineDragTarget.transitionStart:
      case TimelineDragTarget.transitionEnd:
        final index = _dragTransitionAfterIndex;
        final anchor = _transitionAnchorDuration;
        final downLocal = _pointerDownLocal;
        if (index == null ||
            anchor == null ||
            downLocal == null ||
            index >= _cutMarkerExclusiveEnd) {
          return;
        }
        final msPerPx = _msPerPx;
        // Either edge expands/shrinks duration around the cut (×2 for both sides).
        final signed = _dragTarget == TimelineDragTarget.transitionEnd
            ? ((x - downLocal.dx) * msPerPx * 2).round()
            : ((downLocal.dx - x) * msPerPx * 2).round();
        final outgoing = widget.segments[index];
        final next = isEndCutIndex(widget.segments, index)
            ? syntheticBlackPadSegment(
                blackPadDuration(
                  segments: widget.segments,
                  sequenceDuration: _envelopeDuration,
                ),
              )
            : widget.segments[index + 1];
        final maxMs = [
          outgoing.duration.inMilliseconds,
          next.duration.inMilliseconds,
        ].reduce((a, b) => a < b ? a : b);
        final limit = maxMs > 100 ? maxMs - 50 : maxMs;
        final ms = (anchor.inMilliseconds + signed).clamp(50, limit);
        final nextDuration = Duration(milliseconds: ms);
        widget.onSegmentChanged?.call(
          outgoing.copyWith(transitionDuration: nextDuration),
        );
        // Preview the dragged edge of the transition window.
        final updated = outgoing.copyWith(transitionDuration: nextDuration);
        final span = transitionSequenceSpan(
          [
            for (var i = 0; i < widget.segments.length; i++)
              if (i == index) updated else widget.segments[i],
          ],
          index,
          sequenceDuration: _envelopeDuration,
        );
        if (span != null) {
          final edgeSeq = _dragTarget == TimelineDragTarget.transitionEnd
              ? span.end
              : span.start;
          _previewEdgeDragTime(_uiTimeFromSequence(edgeSeq));
        }
    }
  }

  ProjectMusic? _liveMusic(ProjectMusic? fallback) {
    if (fallback == null) return null;
    for (final music in widget.musicTracks) {
      if (music.id == fallback.id) return music;
    }
    return fallback;
  }

  ClipSegment? _liveSegment(ClipSegment? fallback) {
    if (fallback == null) return null;
    for (final segment in widget.segments) {
      if (segment.id == fallback.id) return segment;
    }
    return fallback;
  }

  /// Same-lane clip that starts at/after [clip] — blocks extending the end.
  /// No video-duration ceiling: text may extend past the picture.
  Duration _overlayTrimMaxEnd(TextOverlay clip) {
    var maxEnd = const Duration(days: 365);
    for (final other in widget.overlays) {
      if (other.id == clip.id || other.lane != clip.lane) continue;
      if (other.start >= clip.start && other.start < maxEnd) {
        maxEnd = other.start;
      }
    }
    return maxEnd;
  }

  /// Same-lane clip that ends at/before [clip] — blocks pulling the start left.
  Duration _overlayTrimMinStart(TextOverlay clip) {
    var minStart = Duration.zero;
    for (final other in widget.overlays) {
      if (other.id == clip.id || other.lane != clip.lane) continue;
      if (other.start < clip.start &&
          other.end <= clip.end &&
          other.end > minStart) {
        minStart = other.end;
      }
    }
    return minStart;
  }

  /// Neighbor wall only — music may extend past the video (file EOF still applies).
  Duration _musicTrimMaxEnd(ProjectMusic clip) {
    var maxEnd = const Duration(days: 365);
    for (final other in widget.musicTracks) {
      if (other.id == clip.id || other.lane != clip.lane) continue;
      if (other.timelineStart >= clip.timelineStart &&
          other.timelineStart < maxEnd) {
        maxEnd = other.timelineStart;
      }
    }
    return maxEnd;
  }

  Duration _musicTrimMinStart(ProjectMusic clip) {
    var minStart = Duration.zero;
    for (final other in widget.musicTracks) {
      if (other.id == clip.id || other.lane != clip.lane) continue;
      if (other.timelineStart < clip.timelineStart &&
          other.timelineEnd <= clip.timelineEnd &&
          other.timelineEnd > minStart) {
        minStart = other.timelineEnd;
      }
    }
    return minStart;
  }

  /// Packed sequence time of [local] on [segment]'s own media clock.
  ///
  /// Uses the live [segment] in/out (not the possibly-stale list entry) so
  /// extending an image hold during drag maps past the old end.
  Duration _sequenceTimeForSegmentLocal(ClipSegment segment, Duration local) {
    var offset = Duration.zero;
    for (final s in widget.segments) {
      if (s.id == segment.id) {
        final clamped = local < segment.start
            ? segment.start
            : (local > segment.end ? segment.end : local);
        return offset + segment.localAt(clamped);
      }
      offset += s.duration;
    }
    return local;
  }

  void _previewEdgeDragTime(Duration sourceTime, {ClipSegment? forSegment}) {
    // Multi-source: UI + native share the packed sequence clock.
    var seq = _usesPackedPlayhead
        ? (forSegment != null
              ? _sequenceTimeForSegmentLocal(forSegment, sourceTime)
              : sourceTime)
        : (sourceTimeToExportTime(widget.segments, sourceTime) ?? sourceTime);
    // Exact segment end equals the next clip's start on the packed clock —
    // nudge back so the preview stays on this clip (photo, not the next video).
    if (_usesPackedPlayhead && forSegment != null) {
      final end = _sequenceTimeForSegmentLocal(forSegment, forSegment.end);
      if (seq >= end && end > Duration.zero) {
        seq = end - const Duration(milliseconds: 1);
        if (seq < Duration.zero) seq = Duration.zero;
      }
    }
    if (_edgeDragSequenceTime == seq && _edgeDragSourceTime == sourceTime) {
      return;
    }
    setState(() {
      _edgeDragSequenceTime = seq;
      _edgeDragSourceTime = sourceTime;
    });
    // Packed mode: seek the native timeline with [seq]. Converting back to
    // per-asset local time made image-hold drags seek into the previous video.
    if (_usesPackedPlayhead) {
      widget.onEdgeFramePreview?.call(seq);
      return;
    }
    final frameSource = exportTimeToSourceTime(widget.segments, seq);
    widget.onEdgeFramePreview?.call(frameSource);
  }

  bool get _isEdgeResizeTarget {
    return _dragTarget == TimelineDragTarget.segmentStart ||
        _dragTarget == TimelineDragTarget.segmentEnd ||
        _dragTarget == TimelineDragTarget.overlayStart ||
        _dragTarget == TimelineDragTarget.overlayEnd ||
        _dragTarget == TimelineDragTarget.musicStart ||
        _dragTarget == TimelineDragTarget.musicEnd ||
        _dragTarget == TimelineDragTarget.trimStart ||
        _dragTarget == TimelineDragTarget.trimEnd ||
        _dragTarget == TimelineDragTarget.transitionStart ||
        _dragTarget == TimelineDragTarget.transitionEnd;
  }

  /// Drag up → louder. Uses the volume at pointer-down as the anchor.
  /// In step with the enlarged picture in the loupe, so the finger can stop on
  /// a single percent.
  double _musicVolumeFromDrag(Offset downLocal, Offset local) {
    final anchor = _musicAnchorVolume ?? 0.0;
    final usable = (_musicTrackHeight - 8).clamp(1.0, double.infinity);
    return (anchor - (local.dy - downLocal.dy) / _loupeScale / usable).clamp(
      0.0,
      1.0,
    );
  }

  double _videoAudioVolumeFromDrag(Offset downLocal, Offset local) {
    final anchor = _videoAudioAnchorVolume ?? 0.0;
    final usable = (_videoAudioHeight - 8).clamp(1.0, double.infinity);
    return (anchor - (local.dy - downLocal.dy) / _loupeScale / usable).clamp(
      0.0,
      1.0,
    );
  }

  /// Float the pressed clip; crossing a neighbor's center swaps into that slot
  /// so the hole moves under the finger (C past B mid → A, hole, B).
  void _updateSegmentReorder(double x) {
    if (!_segmentReorderActive) return;
    final preview = _segmentReorderPreview;
    final draggingId = _segmentReorderDraggingId;
    final stripLeft = _segmentReorderStripLeft;
    if (preview == null ||
        draggingId == null ||
        stripLeft == null ||
        preview.length < 2) {
      return;
    }

    final cell = _videoTrackHeight;
    final stride = cell + _segmentReorderCellGap;
    final next = List<ClipSegment>.of(preview);
    var from = next.indexWhere((s) => s.id == draggingId);
    if (from < 0) return;

    var swapped = false;
    while (from > 0) {
      final neighborCenter =
          reorderStripSlotLeft(
            index: from - 1,
            stripLeft: stripLeft,
            stride: stride,
          ) +
          cell / 2;
      if (x >= neighborCenter) break;
      final item = next.removeAt(from);
      next.insert(from - 1, item);
      from -= 1;
      swapped = true;
    }
    while (from < next.length - 1) {
      final neighborCenter =
          reorderStripSlotLeft(
            index: from + 1,
            stripLeft: stripLeft,
            stride: stride,
          ) +
          cell / 2;
      if (x <= neighborCenter) break;
      final item = next.removeAt(from);
      next.insert(from + 1, item);
      from += 1;
      swapped = true;
    }

    if (!swapped && _segmentReorderFingerX == x) return;
    if (swapped) HapticFeedback.selectionClick();
    setState(() {
      if (swapped) _segmentReorderPreview = next;
      _segmentReorderFingerX = x;
    });
  }

  void _commitSegmentReorderIfNeeded() {
    final onReorder = widget.onSegmentsReordered;
    final preview = _segmentReorderPreview;
    final draggingId = _segmentReorderDraggingId;
    if (!_segmentReorderActive || onReorder == null || preview == null) return;
    if (draggingId == null) return;
    if (preview.length != widget.segments.length) return;
    var changed = false;
    for (var i = 0; i < preview.length; i++) {
      if (preview[i].id != widget.segments[i].id) {
        changed = true;
        break;
      }
    }
    if (!changed) return;
    onReorder(dropMovedSegmentTransition(preview, draggingId));
  }

  void _announceSelection() {
    final overlay = _dragOverlay;
    if (overlay != null && !_selectionAnnounced) {
      _selectionAnnounced = true;
      widget.onOverlaySelected?.call(overlay);
      return;
    }
    final music = _dragMusic;
    if (music != null && !_selectionAnnounced) {
      _selectionAnnounced = true;
      widget.onMusicSelected?.call(music);
      return;
    }
    final transitionIndex = _tapTransitionAfterIndex;
    if (transitionIndex != null && !_selectionAnnounced) {
      _selectionAnnounced = true;
      widget.onTransitionSelected?.call(transitionIndex);
      return;
    }
    // Filmstrip or source-audio band: focus the main video segment.
    // onSegmentSelected already clears transition selection — do not call
    // onTransitionSelected(null) here (that handler clears the segment id).
    final segment = _dragSegment ?? _tapSegment;
    if (segment != null && !_selectionAnnounced) {
      _selectionAnnounced = true;
      widget.onSegmentSelected?.call(segment);
    }
  }

  void _endSingle() {
    final down = _pointerDownLocal;
    final hadFrozenDuration = _frozenEnvelopeDuration != null;
    final hadTrimGlow = _trimLimitGlow > 0;
    final hadPictureEndGuide = _pictureEndGuideVisible;
    final hadPressHighlight = _hasPressHighlight;
    final edgeSeek = _isEdgeResizeTarget ? _edgeDragSequenceTime : null;
    if (_isPinching || down == null) {
      _resetSingleGesture();
      if ((hadFrozenDuration ||
              hadTrimGlow ||
              hadPictureEndGuide ||
              hadPressHighlight) &&
          mounted) {
        setState(() {});
      }
      return;
    }

    // Use peak travel during the gesture — up near the start after a pan
    // must not count as a tap / selection.
    final tapped = _maxTravelFromDown < _segmentTapSlop;
    final onClipTrack = down.dy < _videoTrackHeight;
    var didSelectItem = false;

    if (tapped && _dragOverlay != null && _overlayDragOnBar) {
      _announceSelection();
      didSelectItem = true;
    } else if (tapped && _dragMusic != null) {
      _announceSelection();
      didSelectItem = true;
    } else if (tapped &&
        (_dragTarget == TimelineDragTarget.transitionBody ||
            _dragTarget == TimelineDragTarget.transitionStart ||
            _dragTarget == TimelineDragTarget.transitionEnd)) {
      _announceSelection();
      didSelectItem = true;
    } else if (tapped && onClipTrack) {
      final segment = _segmentAtViewportX(down.dx) ?? _tapSegment;
      if (segment != null) {
        widget.onSegmentSelected?.call(segment);
        didSelectItem = true;
      }
      // Empty filmstrip taps must not seek — only a drag pans time.
    } else if (_segmentReorderActive && !tapped) {
      _commitSegmentReorderIfNeeded();
    } else if (_dragTarget == TimelineDragTarget.panTimeline &&
        !tapped &&
        _didMove) {
      // Pan / scrub — keep the current selection.
      final velocityPx =
          _velocityTracker?.getVelocity().pixelsPerSecond.dx ?? 0;
      _resetSingleGesture();
      if ((hadFrozenDuration ||
              hadTrimGlow ||
              hadPictureEndGuide ||
              hadPressHighlight) &&
          mounted) {
        setState(() {});
      }
      _startPanFling(velocityPx);
      return;
    }

    // Empty-area tap (not drag) clears focus; drag never reaches here for pan.
    if (tapped &&
        !didSelectItem &&
        _hasFocusedTimelineItem &&
        (_dragTarget == TimelineDragTarget.panTimeline ||
            _dragTarget == TimelineDragTarget.scrollLanes ||
            (onClipTrack &&
                (_segmentAtViewportX(down.dx) ?? _tapSegment) == null))) {
      widget.onSelectionCleared?.call();
    }

    _resetSingleGesture();
    // After resizing an edge, ease the centre playhead onto that edge.
    if (edgeSeek != null && !tapped) {
      _animatePlayheadTo(edgeSeek);
    }
    // Refresh envelope / clear trim-limit glow / EOF guide / press highlights.
    if ((hadFrozenDuration ||
            hadTrimGlow ||
            hadPictureEndGuide ||
            hadPressHighlight) &&
        mounted) {
      setState(() {});
    }
  }

  bool get _hasFocusedTimelineItem =>
      widget.selectedOverlayId != null ||
      widget.selectedSegmentId != null ||
      widget.selectedMusicId != null ||
      widget.selectedTransitionAfterIndex != null;

  void _clearTrimLimitGlow() {
    if (_trimLimitGlow == 0) return;
    setState(() => _trimLimitGlow = 0);
  }

  /// Android-style edge cue when the finger keeps dragging past a trim stop.
  void _updateTrimLimitGlow({
    required bool atStart,
    required int desiredMs,
    required int clampedMs,
    required double msPerPx,
  }) {
    if (msPerPx <= 0) {
      _clearTrimLimitGlow();
      return;
    }
    final excessPx = (desiredMs - clampedMs).abs() / msPerPx;
    final next = (excessPx / 28.0).clamp(0.0, 1.0);
    if (next == 0) {
      _clearTrimLimitGlow();
      return;
    }
    if ((next - _trimLimitGlow).abs() < 0.015 &&
        atStart == _trimLimitGlowAtStart) {
      return;
    }
    setState(() {
      _trimLimitGlow = next;
      _trimLimitGlowAtStart = atStart;
    });
  }

  void _resetSingleGesture() {
    _loupe = null;
    _cancelSegmentLongPress();
    _dragOverlay = null;
    _dragMusic = null;
    _dragSegment = null;
    _tapSegment = null;
    _segmentReorderActive = false;
    _segmentReorderDraggingId = null;
    _segmentReorderPreview = null;
    _segmentReorderFingerX = null;
    _segmentReorderStripLeft = null;
    _segmentAnchorStart = null;
    _segmentAnchorEnd = null;
    _overlayAnchorStart = null;
    _overlayAnchorEnd = null;
    _overlayAnchorExportStart = null;
    _overlayAnchorExportEnd = null;
    _overlayDragOnBar = false;
    _musicAnchorStart = null;
    _musicAnchorSpan = null;
    _musicAnchorVolume = null;
    _musicAnchorFadeIn = null;
    _musicAnchorFadeOut = null;
    _volumeDragFadeIn = null;
    _videoAudioAnchorVolume = null;
    _videoAudioAnchorFadeIn = null;
    _videoAudioAnchorFadeOut = null;
    _tapTransitionAfterIndex = null;
    _dragTransitionAfterIndex = null;
    _transitionAnchorDuration = null;
    _pointerDownLocal = null;
    _lastSingleLocal = null;
    _panAnchorSequenceTime = null;
    _velocityTracker = null;
    _panPinnedToEnd = false;
    _trimLimitGlow = 0;
    _pictureEndGuideVisible = false;
    _dragAxis = null;
    _selectionAnnounced = false;
    _didMove = false;
    _maxTravelFromDown = 0;
    _dragTarget = TimelineDragTarget.panTimeline;
    _frozenEnvelopeDuration = null;
    _frozenScaleReference = null;
    _frozenEditableDuration = null;
    if (_edgeDragSourceTime != null || _edgeDragSequenceTime != null) {
      widget.onEdgeFramePreview?.call(null);
    }
    _edgeDragSequenceTime = null;
    _edgeDragSourceTime = null;
  }

  bool get _holdsVolumeControl =>
      _pressedVolumeMusicId != null || _pressedVolumeSegmentId != null;

  /// Measured on pointer events, when sizes can be read; drawn in build.
  void _placeLoupe(PointerEvent event) {
    if (!_holdsVolumeControl) return;
    final surface = _trackSurfaceKey.currentContext?.findRenderObject();
    final area = Overlay.maybeOf(context)?.context.findRenderObject();
    if (surface is! RenderBox || area is! RenderBox) return;
    setState(() {
      _loupe = _LoupePlace(
        finger: area.globalToLocal(event.position),
        area: area.size,
        surface: surface.size,
      );
    });
  }

  /// The held point of the volume line, and its volume.
  ({Offset focus, double volume})? get _heldVolume {
    final finger = _lastSingleLocal;
    if (finger == null) return null;
    final music = _pressedVolumeMusicId == null ? null : _liveMusic(_dragMusic);
    if (music != null) {
      final span = musicSequenceSpan(music, widget.segments);
      if (span == null) return null;
      final left = _viewportXForSequence(span.start);
      final right = _viewportXForSequence(span.end);
      final focus = switch (_dragTarget) {
        TimelineDragTarget.musicFadeIn => _fadeInHandle(music, left, right),
        TimelineDragTarget.musicFadeOut => _fadeOutHandle(music, left, right),
        _ => Offset(finger.dx, _volumeLineY(music)),
      };
      return (focus: focus, volume: music.volume);
    }
    if (_pressedVolumeSegmentId == null) return null;
    final segment = _liveSegment(_dragSegment);
    final bounds = segment == null ? null : _segmentAudioBounds(segment);
    if (segment == null || bounds == null) return null;
    final focus = switch (_dragTarget) {
      TimelineDragTarget.videoAudioFadeIn => _videoFadeInHandle(
        segment,
        bounds.left,
        bounds.right,
      ),
      TimelineDragTarget.videoAudioFadeOut => _videoFadeOutHandle(
        segment,
        bounds.left,
        bounds.right,
      ),
      _ => Offset(finger.dx, _videoVolumeLineY(segment)),
    };
    return (focus: focus, volume: segment.volume);
  }

  Widget _buildLoupe(BuildContext context) {
    final place = _loupe;
    final held = _heldVolume;
    if (place == null || held == null) return const SizedBox.shrink();
    final height = _loupeLabelHeight + _loupeSize.height;
    final maxLeft = place.area.width - _loupeSize.width - _loupeScreenMargin;
    final left = _within(
      place.finger.dx - _loupeSize.width / 2,
      _loupeScreenMargin,
      maxLeft,
    );
    final top = math.max(
      MediaQuery.paddingOf(context).top + _loupeScreenMargin,
      place.finger.dy - _loupeFingerGap - height,
    );
    return Positioned(
      left: left,
      top: top,
      width: _loupeSize.width,
      height: height,
      child: IgnorePointer(
        child: _VolumeLoupe(
          key: const Key('timeline-volume-loupe'),
          painter: _LoupePainter(
            timeline: _timelinePainter(context),
            surface: place.surface,
            focus: held.focus,
          ),
          percent: (held.volume.clamp(0.0, 1.0) * 100).round(),
        ),
      ),
    );
  }

  void _onPointerDown(PointerDownEvent event) {
    _stopPanFling();
    _stopEdgeSettle();
    _velocityTracker = VelocityTracker.withKind(event.kind)
      ..addPosition(event.timeStamp, event.position);
    _pointers[event.pointer] = event.localPosition;
    if (_pointers.length == 2) {
      _loupe = null;
      _beginPinch();
      return;
    }
    if (_pointers.length == 1) {
      _beginSingle(event.localPosition);
      _placeLoupe(event);
    }
  }

  void _onPointerMove(PointerMoveEvent event) {
    if (!_pointers.containsKey(event.pointer)) return;
    _velocityTracker?.addPosition(event.timeStamp, event.position);
    _pointers[event.pointer] = event.localPosition;
    if (_pointers.length >= 2) {
      _updatePinch();
      return;
    }
    _updateSingle(event.localPosition);
    _placeLoupe(event);
  }

  void _onPointerUp(PointerEvent event) {
    _pointers.remove(event.pointer);
    if (_pointers.length >= 2) {
      _beginPinch();
      return;
    }
    if (_pointers.length == 1) {
      // Dropped out of pinch → resume single-finger from remaining pointer.
      _pinchStartDistance = null;
      final remaining = _pointers.values.first;
      _beginSingle(remaining);
      return;
    }
    _pinchStartDistance = null;
    _endSingle();
  }

  @override
  void didUpdateWidget(covariant TimelineWidget oldWidget) {
    super.didUpdateWidget(oldWidget);
    // Zoom is pinch / +/- only. Duration changes from trim/select/pack must
    // never reset the factor (that jumped min-zoom → 1x on a right-handle tap).
    if (_zoom > _maxZoom) {
      _zoom = _maxZoom;
    }

    // Deleting layers can leave the scroll past the end.
    if (_lanesScrollY > _maxLanesScroll) {
      _lanesScrollY = _maxLanesScroll;
    }

    // Do not use oldWidget.overlays.length — the list is mutated in place.
    final gainedLayer = widget.overlays.length > _knownOverlayCount;
    final selectionMoved = widget.selectedOverlayId != _knownSelectedOverlayId;
    _knownOverlayCount = widget.overlays.length;
    _knownSelectedOverlayId = widget.selectedOverlayId;

    if (gainedLayer || selectionMoved) {
      // Sync before this build so the bar can paint on-screen immediately.
      final selected = _overlayById(widget.selectedOverlayId);
      if (selected != null) {
        _applyRevealContentRange(
          top: _textLaneContentTop(selected.lane),
          height: _laneHeight,
        );
      }
      // Viewport height may change when a 4th+ lane appears.
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (!mounted) return;
        revealSelectedOverlay();
      });
    }

    if (widget.selectedMusicId != oldWidget.selectedMusicId &&
        widget.selectedMusicId != null) {
      revealSelectedMusic();
    }
  }

  @override
  void dispose() {
    _stopPanFling();
    _stopEdgeSettle();
    _cancelSegmentLongPress();
    _panFling.dispose();
    _edgeSettle.dispose();
    super.dispose();
  }

  /// Always pinned to the video-track viewport's trailing edge (never follows
  /// the last clip, including when scrubbed past picture end).
  Widget _buildAddMediaButton() {
    const size = _addButtonSize;
    final left = (_viewportWidth - size - _addButtonInset).clamp(
      0.0,
      double.infinity,
    );
    final top = ((_videoTrackHeight - size) / 2).clamp(0.0, _videoTrackHeight);

    return Positioned(
      left: left,
      top: top,
      width: size,
      height: size,
      child: Tooltip(
        message: widget.addMediaTooltip ?? '+',
        child: Material(
          color: AppTheme.ink,
          shape: const CircleBorder(),
          child: InkWell(
            customBorder: const CircleBorder(),
            onTap: widget.onAddMedia,
            child: const Icon(Icons.add, size: 22, color: AppTheme.background),
          ),
        ),
      ),
    );
  }

  /// CapCut-style "+ 엔딩" chip riding on the end of the last clip; null
  /// while that end is off screen or under the fixed + button.
  Widget? _buildAddEndingChip() {
    if (widget.segments.isEmpty) return null;
    const gap = 6.0;
    // A selected last clip draws its end cap outside the clip, right where
    // the chip sits: step past the cap so the handle stays fully visible.
    final lastSelected =
        widget.selectedSegmentId != null &&
        widget.selectedSegmentId == widget.segments.last.id;
    final left =
        _viewportXForSequence(_pictureEnd) +
        gap +
        (lastSelected ? _overlayHandleWidth : 0);
    final plusLeft = _viewportWidth - _addButtonSize - _addButtonInset;
    if (left < 0 || left > plusLeft - 70) return null;
    // Same box as a clip: full video track height, square corners.
    return Positioned(
      left: left,
      top: 0,
      height: _videoTrackHeight,
      child: Material(
        key: const Key('timeline-add-ending'),
        color: AppTheme.surfaceElevated,
        borderRadius: const BorderRadius.all(_clipRadius),
        clipBehavior: Clip.antiAlias,
        child: InkWell(
          onTap: widget.onAddEnding,
          child: Padding(
            padding: const EdgeInsets.symmetric(horizontal: 10),
            child: Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                const Icon(Icons.add, size: 16, color: Colors.white),
                const SizedBox(width: 4),
                Text(
                  widget.addEndingLabel ?? 'Ending',
                  style: const TextStyle(
                    color: Colors.white,
                    fontSize: 12,
                    fontWeight: FontWeight.w600,
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }

  static const _leadingTileWidth = 66.0;
  static const _leadingTileStyle = TextStyle(
    color: AppTheme.ink,
    fontSize: 11,
    height: 1.2,
    fontWeight: FontWeight.w600,
  );

  /// Mirror of the "+ 엔딩" chip on the other end: rides just before the
  /// first clip, hidden once that space scrolls off screen.
  Widget? _buildAutoCaptionsChip() {
    if (widget.segments.isEmpty) return null;
    final firstSelected =
        widget.selectedSegmentId != null &&
        widget.selectedSegmentId == widget.segments.first.id;
    return _buildLeadingTile(
      key: const Key('timeline-auto-captions'),
      label: widget.autoCaptionsLabel ?? 'Auto captions',
      icon: Icons.auto_awesome,
      magic: true,
      top: 0,
      // As far from the buttons below as those from each other.
      height: _videoTrackHeight - _laneGap,
      handleShift: firstSelected,
      onTap: widget.onAutoCaptions,
    );
  }

  /// Auto captions chip on the first lane that holds a voice recording.
  Widget? _buildRecordingCaptionsChip() {
    final takes = widget.musicTracks.where((m) => m.isRecording);
    if (takes.isEmpty) return null;
    final lane = takes.map((m) => m.lane).reduce(math.min);
    final top = _musicLaneTop(lane);
    if (top < _scrollRegionTop - 0.5 ||
        top + _musicTrackHeight > _bodyHeight + 0.5) {
      return null;
    }
    final selectedId = widget.selectedMusicId;
    final selectedAtStart =
        selectedId != null &&
        widget.musicTracks.any(
          (m) =>
              m.id == selectedId &&
              m.lane == lane &&
              m.timelineStart <= const Duration(milliseconds: 1),
        );
    return _buildLeadingTile(
      key: const Key('timeline-auto-captions-recording'),
      label: widget.autoCaptionsLabel ?? 'Auto captions',
      icon: Icons.auto_awesome,
      magic: true,
      top: top,
      height: _musicTrackHeight,
      handleShift: selectedAtStart,
      onTap: widget.onAutoCaptionsRecording,
    );
  }

  /// Edit and voice buttons of each text lane, for that lane's clips only.
  /// Lanes with only stickers get none; they hide once their lane scrolls out
  /// of the lane viewport.
  List<Widget> _buildLaneTextsChips() {
    final lanes = <int>{
      for (final o in widget.overlays)
        if (o.isText) o.lane,
    }.toList()..sort();
    final selectedId = widget.selectedOverlayId;
    final chips = <Widget>[];
    for (final lane in lanes) {
      final top =
          _scrollRegionTop +
          _musicContentHeight +
          lane * _laneStride -
          _lanesScrollY;
      if (top < _scrollRegionTop - 0.5 ||
          top + _laneHeight > _bodyHeight + 0.5) {
        continue;
      }
      final selectedAtStart =
          selectedId != null &&
          widget.overlays.any(
            (o) =>
                o.id == selectedId &&
                o.lane == lane &&
                o.start <= const Duration(milliseconds: 1),
          );
      // Lane 0 keeps the original key (integration tests find it).
      final edit = Key(
        lane == 0 ? 'timeline-edit-all-texts' : 'timeline-edit-texts-$lane',
      );
      final buttons = [
        if (widget.onLaneVoice case final onVoice?)
          (
            key: Key('timeline-voice-$lane'),
            label: widget.laneVoiceLabel ?? 'Voice',
            icon: Icons.record_voice_over_outlined,
            onTap: onVoice,
          ),
        if (widget.onEditLaneTexts case final onEdit?)
          (
            key: edit,
            label: widget.editLaneTextsLabel ?? 'Edit text',
            icon: Icons.edit_note_rounded,
            onTap: onEdit,
          ),
      ];
      for (final (place, button) in buttons.indexed) {
        final tile = _buildLeadingTile(
          key: button.key,
          label: button.label,
          icon: button.icon,
          place: place,
          top: top,
          height: _laneHeight,
          handleShift: selectedAtStart,
          onTap: () => button.onTap(lane),
        );
        if (tile != null) chips.add(tile);
      }
    }
    return chips;
  }

  /// A small button, icon over label, in the empty space left of timeline
  /// start: all of one size and as high as their track, [place] 0 right at
  /// the track and the next ones further left. Null once scrolled away. Two
  /// always fit beside an unscrolled timeline, narrower on a small phone.
  Widget? _buildLeadingTile({
    required Key key,
    required String label,
    required IconData icon,
    required double top,
    required double height,
    required bool handleShift,
    required VoidCallback? onTap,
    int place = 0,
    bool magic = false,
  }) {
    const gap = 4.0;
    const edge = 4.0;
    final inset = gap + (handleShift ? _overlayHandleWidth : 0);
    final space = _contentInsetX - gap - _overlayHandleWidth - edge;
    final width = math.min(_leadingTileWidth, (space - gap) / 2);
    final left =
        _viewportXForSequence(Duration.zero) -
        inset -
        width -
        place * (width + gap);
    if (left < edge - 0.5) return null;
    final image = Icon(icon, size: 19, color: AppTheme.ink);
    return Positioned(
      left: left,
      top: top,
      height: height,
      width: width,
      child: Material(
        key: key,
        color: AppTheme.surfaceElevated,
        borderRadius: BorderRadius.circular(AppRadius.s),
        clipBehavior: Clip.antiAlias,
        child: InkWell(
          onTap: onTap,
          child: Padding(
            padding: const EdgeInsets.symmetric(horizontal: 4, vertical: 3),
            child: FittedBox(
              fit: BoxFit.scaleDown,
              child: Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  magic
                      ? ShaderMask(
                          blendMode: BlendMode.srcIn,
                          shaderCallback: AppTheme.magic.createShader,
                          child: image,
                        )
                      : image,
                  const SizedBox(height: 2),
                  Text(
                    label,
                    maxLines: 1,
                    softWrap: false,
                    style: _leadingTileStyle,
                  ),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }

  /// Play button, current/total time, and zoom controls.
  Widget _buildTransportRow() {
    final labelStyle = Theme.of(context).textTheme.bodySmall;

    return MediaQuery.withClampedTextScaling(
      // A dense numeric strip; past this it cannot fit a small phone at all.
      maxScaleFactor: 1.3,
      // Time · play · zoom: play sits dead centre, over the playhead.
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: AppSpace.l),
        child: Row(
          children: [
            Expanded(
              child: FittedBox(
                fit: BoxFit.scaleDown,
                alignment: Alignment.centerLeft,
                child: _buildClockReadout(labelStyle),
              ),
            ),
            if (widget.onTogglePlay != null)
              IconButton(
                visualDensity: VisualDensity.compact,
                padding: EdgeInsets.zero,
                constraints: const BoxConstraints(minWidth: 56, minHeight: 44),
                tooltip: widget.isPlaying ? 'Pause' : 'Play',
                onPressed: widget.onTogglePlay,
                icon: Icon(
                  widget.isPlaying
                      ? Icons.pause_rounded
                      : Icons.play_arrow_rounded,
                  size: 36,
                  color: AppTheme.ink,
                ),
              ),
            Expanded(
              child: FittedBox(
                fit: BoxFit.scaleDown,
                alignment: Alignment.centerRight,
                child: Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    IconButton(
                      visualDensity: VisualDensity.compact,
                      tooltip: 'Zoom out',
                      onPressed: _zoom <= minTimelineZoom
                          ? null
                          : () => _zoomByFactor(1 / 1.4),
                      icon: const Icon(Icons.remove, size: 18),
                    ),
                    Text(_formatZoomLabel(_zoom), style: labelStyle),
                    IconButton(
                      visualDensity: VisualDensity.compact,
                      tooltip: 'Zoom in',
                      onPressed: _zoom >= _maxZoom
                          ? null
                          : () => _zoomByFactor(1.4),
                      icon: const Icon(Icons.add, size: 18),
                    ),
                  ],
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }

  /// CapCut-style second / frame labels; shares scroll+zoom with the strip.
  Widget _buildTimeRuler() {
    return SizedBox(
      height: 14,
      width: double.infinity,
      child: LayoutBuilder(
        builder: (context, constraints) {
          // Keep scale in sync when the ruler is laid out before the strip.
          if (constraints.maxWidth > 0) {
            _viewportWidth = constraints.maxWidth;
          }
          return CustomPaint(
            painter: TimelineRulerPainter(
              sequenceDuration: _editableTimelineDuration,
              scrollPx: _scrollPx,
              contentWidth: _contentWidth,
              contentInsetX: _contentInsetX,
              msPerPx: _msPerPx,
            ),
          );
        },
      ),
    );
  }

  _TimelinePainter _timelinePainter(BuildContext context) => _TimelinePainter(
    sequenceDuration: _editableTimelineDuration,
    envelopeDuration: _envelopeDuration,
    sequencePlayhead: _sequencePlayhead,
    // Snapshot refs so in-place segment edits (e.g. transition
    // duration) still trip shouldRepaint vs the previous frame.
    segments: List<ClipSegment>.of(widget.segments),
    overlays: widget.overlays,
    // Snapshot so in-place volume/fade edits trip shouldRepaint.
    musicTracks: List<ProjectMusic>.of(widget.musicTracks),
    musicWaveforms: widget.musicWaveforms,
    sourceAudioWaveforms: widget.sourceAudioWaveforms,
    sourceAudioDurations: widget.sourceAudioDurations,
    hasSourceAudio: widget.hasSourceAudio,
    sourceDuration: widget.duration,
    mediaAssets: widget.mediaAssets,
    filmstrip: widget.filmstrip,
    selectedOverlayId: widget.selectedOverlayId,
    selectedSegmentId: widget.selectedSegmentId,
    selectedMusicId: widget.selectedMusicId,
    selectedTransitionAfterIndex: widget.selectedTransitionAfterIndex,
    pressedVolumeSegmentId: _pressedVolumeSegmentId,
    pressedVolumeMusicId: _pressedVolumeMusicId,
    pressedSegmentHandleAtStart: _pressedSegmentHandleAtStart,
    pressedMusicHandleAtStart: _pressedMusicHandleAtStart,
    pressedOverlayHandleAtStart: _pressedOverlayHandleAtStart,
    pressedMusicFadeAtIn: _pressedMusicFadeAtIn,
    pressedSegmentFadeAtIn: _pressedSegmentFadeAtIn,
    pressedMusicMove: _pressedMusicMove,
    pressedOverlayMove: _pressedOverlayMove,
    pressedSegmentMove: _pressedSegmentMove,
    segmentReorderActive: _segmentReorderActive,
    segmentReorderPreview: _segmentReorderPreview,
    segmentReorderDraggingId: _segmentReorderDraggingId,
    segmentReorderFingerX: _segmentReorderFingerX,
    segmentReorderStripLeft: _segmentReorderStripLeft,
    scrollPx: _scrollPx,
    contentWidth: _contentWidth,
    contentInsetX: _contentInsetX,
    zoom: _zoom,
    lanesScrollY: _lanesScrollY,
    lanesContentHeight: _lanesContentHeight,
    musicContentHeight: _musicContentHeight,
    languageCode: Localizations.localeOf(context).languageCode,
    laneLabelStyle: const TextStyle(
      fontSize: 11,
      fontWeight: FontWeight.w600,
      color: Colors.white,
      letterSpacing: 0.2,
    ),
    trimLimitGlow: _trimLimitGlow,
    trimLimitGlowAtStart: _trimLimitGlowAtStart,
    pictureEndGuideVisible: _pictureEndGuideVisible,
  );

  /// Current, slash, and total as separate fixed-width slots so scrubbing
  /// never shifts neighbors when digit glyphs change width.
  Widget _buildClockReadout(TextStyle? base) {
    final total = _envelopeDuration;
    // Edge-trim drag: show the handle time. Otherwise follow the playhead.
    final rawCurrent = _edgeDragSequenceTime ?? _sequencePlayhead;
    // Never show current past total (scrub / mapping can be a few ms over).
    final current = rawCurrent > total ? total : rawCurrent;
    final useHours = current.inHours > 0 || total.inHours > 0;
    final style = (base ?? const TextStyle()).copyWith(
      fontFeatures: const [FontFeature.tabularFigures()],
    );
    final currentText = formatTimelineClock(current, useHours: useHours);
    final totalText = formatTimelineClock(total, useHours: useHours);
    // Proportional fonts often ignore tabular figures — measure the widest
    // digit run (`8`) plus live strings so "00:32" is never clipped to "00:3".
    final widestSample = useHours ? '88:88:88' : '88:88';
    final scaler = MediaQuery.textScalerOf(context);
    double measure(String text) {
      final painter = TextPainter(
        text: TextSpan(text: text, style: style),
        textDirection: TextDirection.ltr,
        textScaler: scaler,
        maxLines: 1,
      )..layout();
      final w = painter.width;
      painter.dispose();
      return w;
    }

    final slotW = [
      measure(widestSample),
      measure(currentText),
      measure(totalText),
    ].reduce((a, b) => a > b ? a : b);

    Text clock(String text) => Text(
      text,
      style: style,
      textAlign: TextAlign.left,
      maxLines: 1,
      softWrap: false,
      overflow: TextOverflow.visible,
    );

    return Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        SizedBox(width: slotW, child: clock(currentText)),
        Text(' / ', style: style),
        SizedBox(width: slotW, child: clock(totalText)),
      ],
    );
  }

  @override
  Widget build(BuildContext context) {
    // Empty picture track (all clips deleted) still shows chrome + the add
    // button so the user can import again.
    final body = LayoutBuilder(
      builder: (context, constraints) {
        _viewportWidth = constraints.maxWidth;
        if (widget.expandToFill && constraints.maxHeight.isFinite) {
          _filledLanesViewportHeight =
              (constraints.maxHeight - _videoTrackHeight).clamp(0.0, 4000.0);
        } else {
          _filledLanesViewportHeight = null;
        }

        final bodyHeight = widget.expandToFill && constraints.maxHeight.isFinite
            ? constraints.maxHeight
            : _bodyHeight;
        return SizedBox(
          height: bodyHeight,
          width: double.infinity,
          child: Stack(
            clipBehavior: Clip.none,
            children: [
              Positioned.fill(
                child: Listener(
                  key: _trackSurfaceKey,
                  behavior: HitTestBehavior.opaque,
                  onPointerDown: _onPointerDown,
                  onPointerMove: _onPointerMove,
                  onPointerUp: _onPointerUp,
                  onPointerCancel: _onPointerUp,
                  child: ClipRect(
                    child: CustomPaint(
                      painter: _timelinePainter(context),
                      child: const SizedBox.expand(),
                    ),
                  ),
                ),
              ),
              if (widget.onAddEnding != null) ?_buildAddEndingChip(),
              if (widget.onAutoCaptions != null) ?_buildAutoCaptionsChip(),
              if (widget.onAutoCaptionsRecording != null)
                ?_buildRecordingCaptionsChip(),
              ..._buildLaneTextsChips(),
              if (widget.onAddMedia != null) _buildAddMediaButton(),
            ],
          ),
        );
      },
    );

    final timeline = LayoutBuilder(
      builder: (context, outerConstraints) {
        final maxH = outerConstraints.maxHeight;
        // Collapse-to-full-video: parent can be a few px tall — paint nothing.
        if (widget.expandToFill && maxH.isFinite && maxH < 36) {
          return const SizedBox.expand();
        }
        final tight = widget.expandToFill && maxH.isFinite && maxH < 88;
        // Keep play row whenever it fits; never force it into a sub-44px dock.
        final showTransport = !maxH.isFinite || maxH >= 48;
        // Edge to edge: tracks use the whole width of the phone.
        return Padding(
          padding: EdgeInsets.only(bottom: tight ? 2 : 4),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              if (showTransport) ...[
                GestureDetector(
                  behavior: HitTestBehavior.translucent,
                  onVerticalDragUpdate: widget.onHandleDragUpdate,
                  onVerticalDragEnd: widget.onHandleDragEnd,
                  child: _buildTransportRow(),
                ),
                const SizedBox(height: 2),
              ],
              if (widget.expandToFill)
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      if (!tight && showTransport) ...[
                        _buildTimeRuler(),
                        const SizedBox(height: 2),
                      ],
                      Expanded(child: body),
                    ],
                  ),
                )
              else ...[
                if (!tight) ...[_buildTimeRuler(), const SizedBox(height: 2)],
                body,
              ],
            ],
          ),
        );
      },
    );
    return OverlayPortal(
      controller: _loupePortal,
      overlayChildBuilder: _buildLoupe,
      child: timeline,
    );
  }
}

/// Where the loupe goes: [finger] in the overlay of size [area], showing a
/// part of the tracks painted at the size [surface].
class _LoupePlace {
  const _LoupePlace({
    required this.finger,
    required this.area,
    required this.surface,
  });

  final Offset finger;
  final Size area;
  final Size surface;
}

class _VolumeLoupe extends StatelessWidget {
  const _VolumeLoupe({super.key, required this.painter, required this.percent});

  final _LoupePainter painter;
  final int percent;

  @override
  Widget build(BuildContext context) {
    const shape = BorderRadius.all(Radius.circular(20));
    return Column(
      children: [
        SizedBox(
          height: _loupeLabelHeight,
          child: Align(
            alignment: Alignment.topCenter,
            child: DecoratedBox(
              decoration: const ShapeDecoration(
                color: Colors.black,
                shape: StadiumBorder(),
              ),
              child: Padding(
                padding: const EdgeInsets.symmetric(horizontal: 10),
                child: Text(
                  '$percent%',
                  textScaler: TextScaler.noScaling,
                  style: const TextStyle(
                    fontSize: 13,
                    height: 1.6,
                    fontWeight: FontWeight.w600,
                    color: Colors.white,
                    decoration: TextDecoration.none,
                    fontFeatures: [FontFeature.tabularFigures()],
                  ),
                ),
              ),
            ),
          ),
        ),
        DecoratedBox(
          decoration: const BoxDecoration(
            color: AppTheme.background,
            borderRadius: shape,
            boxShadow: [BoxShadow(color: Colors.black54, blurRadius: 12)],
          ),
          child: DecoratedBox(
            position: DecorationPosition.foreground,
            decoration: BoxDecoration(
              borderRadius: shape,
              border: Border.all(color: Colors.white, width: 2),
            ),
            child: ClipRRect(
              borderRadius: shape,
              child: CustomPaint(size: _loupeSize, painter: painter),
            ),
          ),
        ),
      ],
    );
  }
}

/// The tracks painted again, larger, with [focus] in the middle: sharp, unlike
/// an enlarged picture of the screen.
class _LoupePainter extends CustomPainter {
  const _LoupePainter({
    required this.timeline,
    required this.surface,
    required this.focus,
  });

  final _TimelinePainter timeline;
  final Size surface;
  final Offset focus;

  @override
  void paint(Canvas canvas, Size size) {
    canvas.translate(size.width / 2, size.height / 2);
    canvas.scale(_loupeScale);
    canvas.translate(-focus.dx, -focus.dy);
    canvas.clipRect(Offset.zero & surface);
    timeline.paint(canvas, surface);
  }

  @override
  bool shouldRepaint(_LoupePainter oldDelegate) =>
      oldDelegate.focus != focus ||
      oldDelegate.surface != surface ||
      timeline.shouldRepaint(oldDelegate.timeline);
}

class _TimelinePainter extends CustomPainter {
  _TimelinePainter({
    required this.sequenceDuration,
    required this.envelopeDuration,
    required this.sequencePlayhead,
    required this.segments,
    required this.overlays,
    required this.musicTracks,
    required this.musicWaveforms,
    required this.sourceAudioWaveforms,
    required this.sourceAudioDurations,
    required this.hasSourceAudio,
    required this.sourceDuration,
    required this.scrollPx,
    required this.contentWidth,
    required this.contentInsetX,
    required this.zoom,
    required this.lanesScrollY,
    required this.lanesContentHeight,
    required this.musicContentHeight,
    required this.laneLabelStyle,
    required this.languageCode,
    this.mediaAssets = const [],
    required this.filmstrip,
    this.selectedOverlayId,
    this.selectedSegmentId,
    this.selectedMusicId,
    this.selectedTransitionAfterIndex,
    this.pressedVolumeSegmentId,
    this.pressedVolumeMusicId,
    this.pressedSegmentHandleAtStart,
    this.pressedMusicHandleAtStart,
    this.pressedOverlayHandleAtStart,
    this.pressedMusicFadeAtIn,
    this.pressedSegmentFadeAtIn,
    this.pressedMusicMove = false,
    this.pressedOverlayMove = false,
    this.pressedSegmentMove = false,
    this.segmentReorderActive = false,
    this.segmentReorderPreview,
    this.segmentReorderDraggingId,
    this.segmentReorderFingerX,
    this.segmentReorderStripLeft,
    this.trimLimitGlow = 0,
    this.trimLimitGlowAtStart = true,
    this.pictureEndGuideVisible = false,
  });

  /// Coordinate total (content + edit runway).
  final Duration sequenceDuration;

  /// Committed project length drawn behind the filmstrip (may lag mid-drag).
  final Duration envelopeDuration;
  final Duration sequencePlayhead;
  final List<ClipSegment> segments;
  final List<TextOverlay> overlays;
  final List<ProjectMusic> musicTracks;
  final Map<String, List<double>> musicWaveforms;
  final Map<String, List<double>> sourceAudioWaveforms;
  final Map<String, Duration> sourceAudioDurations;
  final bool hasSourceAudio;
  final Duration sourceDuration;
  final List<MediaAsset> mediaAssets;
  final double scrollPx;
  final double contentWidth;
  final double contentInsetX;
  final double zoom;
  final double lanesScrollY;
  final double lanesContentHeight;
  final double musicContentHeight;
  final TextStyle laneLabelStyle;

  /// For the names of effects, which come from the server.
  final String languageCode;
  final TimelineFilmstrip filmstrip;
  final String? selectedOverlayId;
  final String? selectedSegmentId;
  final String? selectedMusicId;
  final int? selectedTransitionAfterIndex;

  /// Volume envelope lit only while the volume line is pressed.
  final String? pressedVolumeSegmentId;
  final String? pressedVolumeMusicId;

  /// Edge resize caps: null = idle, true = start, false = end.
  final bool? pressedSegmentHandleAtStart;
  final bool? pressedMusicHandleAtStart;
  final bool? pressedOverlayHandleAtStart;

  /// Fade knobs: null = idle, true = fade-in, false = fade-out.
  final bool? pressedMusicFadeAtIn;
  final bool? pressedSegmentFadeAtIn;

  /// Whole-clip move / body press — lights both caps + top/bottom rails.
  final bool pressedMusicMove;
  final bool pressedOverlayMove;
  final bool pressedSegmentMove;

  /// Long-press equal-width reorder (neighbors shift past midpoints).
  final bool segmentReorderActive;
  final List<ClipSegment>? segmentReorderPreview;
  final String? segmentReorderDraggingId;
  final double? segmentReorderFingerX;
  final double? segmentReorderStripLeft;

  final double trimLimitGlow;
  final bool trimLimitGlowAtStart;

  /// Soft-snap guide at picture EOF while dragging text / sticker / music.
  final bool pictureEndGuideVisible;

  double get _scrollRegionTop => _videoTrackHeight;

  double _x(Duration sequenceTime) {
    return durationToContentX(sequenceTime, sequenceDuration, contentWidth) -
        scrollPx +
        contentInsetX;
  }

  @override
  void paint(Canvas canvas, Size size) {
    _paintClipTrack(canvas, size);
    _paintScrollTracks(canvas, size);
    _paintPictureEndGuide(canvas, size);
    _paintPlayhead(canvas, size);
  }

  void _paintPictureEndGuide(Canvas canvas, Size size) {
    if (!pictureEndGuideVisible) return;
    final videoPacked = exportTimelineDuration(segments);
    if (videoPacked <= Duration.zero) return;
    final x = _x(videoPacked);
    if (x < -2 || x > size.width + 2) return;
    final paint = Paint()
      ..color = AppTheme.accent.withValues(alpha: 0.92)
      ..strokeWidth = 1.5
      ..style = PaintingStyle.stroke;
    // Dashed vertical through filmstrip + music/text lanes.
    const dash = 5.0;
    const gap = 4.0;
    var y = 0.0;
    while (y < size.height) {
      final y2 = math.min(y + dash, size.height);
      canvas.drawLine(Offset(x, y), Offset(x, y2), paint);
      y = y2 + gap;
    }
  }

  void _paintScrollTracks(Canvas canvas, Size size) {
    final viewportHeight = size.height - _scrollRegionTop;
    if (viewportHeight <= 0) return;

    canvas.save();
    canvas.clipRect(
      Rect.fromLTWH(0, _scrollRegionTop, size.width, viewportHeight),
    );
    canvas.translate(0, _scrollRegionTop - lanesScrollY);

    _paintMusicInScrollContent(canvas, size, viewportHeight);
    _paintTextInScrollContent(canvas, size, viewportHeight);

    canvas.restore();
    _paintLaneScrollbar(canvas, size, viewportHeight);
  }

  void _paintMusicInScrollContent(
    Canvas canvas,
    Size size,
    double viewportHeight,
  ) {
    if (musicTracks.isEmpty || musicContentHeight <= 0) return;

    final laneCount = musicLaneCount(musicTracks);
    for (var lane = 0; lane < laneCount; lane++) {
      final top = lane * _musicLaneStride;
      if (top - lanesScrollY > viewportHeight ||
          top - lanesScrollY + _musicTrackHeight < 0) {
        continue;
      }
      canvas.drawRRect(
        RRect.fromRectAndRadius(
          Rect.fromLTRB(0, top, size.width, top + _musicTrackHeight),
          const Radius.circular(4),
        ),
        Paint()..color = AppTheme.surface,
      );
    }

    for (final music in musicTracks) {
      if (music.id == selectedMusicId) continue;
      _paintMusicClip(canvas, size, music, selected: false);
    }
    for (final music in musicTracks) {
      if (music.id != selectedMusicId) continue;
      _paintMusicClip(canvas, size, music, selected: true);
    }
  }

  void _paintMusicClip(
    Canvas canvas,
    Size size,
    ProjectMusic music, {
    required bool selected,
  }) {
    final span = musicSequenceSpan(music, segments);
    if (span == null) return;
    final left = _x(span.start);
    final right = _x(span.end);
    if (right < 0 || left > size.width) return;

    final top = music.lane * _musicLaneStride;
    final bottom = top + _musicTrackHeight;
    final viewportHeight = size.height - _scrollRegionTop;
    if (top - lanesScrollY > viewportHeight || bottom - lanesScrollY < 0) {
      return;
    }

    final rect = Rect.fromLTRB(left, top, right, bottom);

    canvas.save();
    canvas.clipRRect(
      RRect.fromRectAndRadius(rect, selected ? Radius.zero : _clipRadius),
    );

    canvas.drawRect(rect, Paint()..color = _capCutAudioBg);

    final peaks = musicWaveforms[music.fileName] ?? const <double>[];
    final clipMs = music.clipDuration.inMilliseconds.clamp(1, 1 << 31);
    _paintCapCutWaveform(
      canvas,
      rect,
      _musicPeakSlice(music, peaks),
      viewWidth: size.width,
      volumeAt: (t) {
        final local = Duration(milliseconds: (clipMs * t).round());
        return music.volumeAt(local);
      },
    );

    final volumePressed = music.id == pressedVolumeMusicId;
    canvas.drawPath(
      _musicEnvelopePath(music, rect),
      Paint()
        ..color = volumePressed
            ? AppTheme.accent.withValues(alpha: 0.95)
            : Colors.white.withValues(alpha: selected ? 0.72 : 0.45)
        ..style = PaintingStyle.stroke
        ..strokeWidth = volumePressed ? 2.0 : 1.0
        ..strokeCap = StrokeCap.round
        ..strokeJoin = StrokeJoin.round,
    );

    _paintAudioTitleBadge(canvas, rect, music.title);
    canvas.restore();

    if (selected) {
      if (kDebugMode) {
        _paintMusicDebugHitZones(
          canvas,
          music,
          left: left,
          right: right,
          top: top,
          bottom: bottom,
        );
      }
      final movePressed = music.id == selectedMusicId && pressedMusicMove;
      final edge = music.id == selectedMusicId
          ? pressedMusicHandleAtStart
          : null;
      final fade = music.id == selectedMusicId ? pressedMusicFadeAtIn : null;
      _paintClipSelectionChrome(
        canvas,
        rect,
        strokeWidth: 2,
        startPressed: movePressed || edge == true,
        endPressed: movePressed || edge == false,
        railsPressed: movePressed,
      );
      _paintFadeHandle(
        canvas,
        _fadeHandleOffset(music, left, right, fadeIn: true),
        pressed: fade == true,
      );
      _paintFadeHandle(
        canvas,
        _fadeHandleOffset(music, left, right, fadeIn: false),
        pressed: fade == false,
      );
    }
  }

  /// Debug overlay for music trim / fade / volume hit targets.
  void _paintMusicDebugHitZones(
    Canvas canvas,
    ProjectMusic music, {
    required double left,
    required double right,
    required double top,
    required double bottom,
  }) {
    _paintDebugEdgeHitZone(
      canvas,
      left,
      top: top,
      bottom: bottom,
      atStart: true,
    );
    _paintDebugEdgeHitZone(
      canvas,
      right,
      top: top,
      bottom: bottom,
      atStart: false,
    );

    final width = right - left;
    if (width < _minAudioFadeBarWidth) return;

    final fadeIn = _fadeHandleOffset(music, left, right, fadeIn: true);
    final fadeOut = _fadeHandleOffset(music, left, right, fadeIn: false);
    final hitFill = Paint()..color = const Color(0x55FF9800);
    final hitStroke = Paint()
      ..color = const Color(0xCCFF9800)
      ..style = PaintingStyle.stroke
      ..strokeWidth = 1.2;

    canvas.drawCircle(fadeIn, _musicFadeHitSlop, hitFill);
    canvas.drawCircle(fadeIn, _musicFadeHitSlop, hitStroke);
    canvas.drawCircle(fadeOut, _musicFadeHitSlop, hitFill);
    canvas.drawCircle(fadeOut, _musicFadeHitSlop, hitStroke);

    const pad = 4.0;
    final usable = (_musicTrackHeight - pad * 2).clamp(1.0, double.infinity);
    final volumeY = bottom - pad - music.volume.clamp(0.0, 1.0) * usable;
    final volLeft = fadeIn.dx + _audioFadeKnobRadius;
    final volRight = fadeOut.dx - _audioFadeKnobRadius;
    if (volRight <= volLeft) return;

    final volumeRect = Rect.fromLTRB(
      volLeft,
      volumeY - _musicVolumeHitSlop,
      volRight,
      volumeY + _musicVolumeHitSlop,
    );
    canvas.drawRRect(
      RRect.fromRectAndRadius(volumeRect, const Radius.circular(2)),
      Paint()..color = const Color(0x4400E5FF),
    );
    canvas.drawRRect(
      RRect.fromRectAndRadius(volumeRect, const Radius.circular(2)),
      Paint()
        ..color = const Color(0xAA00E5FF)
        ..style = PaintingStyle.stroke
        ..strokeWidth = 1,
    );
  }

  Path _musicEnvelopePath(ProjectMusic music, Rect rect) {
    const pad = 4.0;
    final usable = (rect.height - pad * 2).clamp(1.0, double.infinity);
    final bottom = rect.bottom - pad;
    final path = Path();
    const samples = 64;
    final clipMs = music.clipDuration.inMilliseconds.clamp(1, 1 << 31);
    for (var i = 0; i <= samples; i++) {
      final t = i / samples;
      final local = Duration(milliseconds: (clipMs * t).round());
      final y = bottom - music.volumeAt(local) * usable;
      final x = rect.left + rect.width * t;
      if (i == 0) {
        path.moveTo(x, y);
      } else {
        path.lineTo(x, y);
      }
    }
    return path;
  }

  Offset _fadeHandleOffset(
    ProjectMusic music,
    double left,
    double right, {
    required bool fadeIn,
  }) {
    final xs = audioFadeHandleXs(
      left: left,
      right: right,
      fadeIn: music.effectiveFadeIn,
      fadeOut: music.effectiveFadeOut,
      duration: music.clipDuration,
    );
    const pad = 4.0;
    final usable = (_musicTrackHeight - pad * 2).clamp(1.0, double.infinity);
    final top = music.lane * _musicLaneStride;
    final bottom = top + _musicTrackHeight;
    final y = bottom - pad - music.volume.clamp(0.0, 1.0) * usable;
    return Offset(fadeIn ? xs.inX : xs.outX, y);
  }

  void _paintFadeHandle(Canvas canvas, Offset center, {bool pressed = false}) {
    canvas.drawCircle(
      center,
      _audioFadeKnobRadius,
      Paint()..color = pressed ? AppTheme.accent : AppTheme.ink,
    );
    canvas.drawCircle(
      center,
      _audioFadeKnobRadius,
      Paint()
        ..color = pressed ? Colors.white : Colors.white.withValues(alpha: 0.95)
        ..style = PaintingStyle.stroke
        ..strokeWidth = pressed ? 2.0 : 1.2,
    );
  }

  List<double> _musicPeakSlice(ProjectMusic music, List<double> peaks) {
    if (peaks.isEmpty) return const [];
    final fileMs = music.fileDuration?.inMilliseconds;
    if (fileMs == null || fileMs <= 0) return peaks;

    final startF = (music.sourceOffset.inMilliseconds / fileMs).clamp(0.0, 1.0);
    final endF =
        ((music.sourceOffset + music.clipDuration).inMilliseconds / fileMs)
            .clamp(startF + 0.001, 1.0);

    final i0 = (startF * (peaks.length - 1)).floor().clamp(0, peaks.length - 1);
    final i1 = (endF * (peaks.length - 1)).ceil().clamp(i0 + 1, peaks.length);
    return peaks.sublist(i0, i1);
  }

  /// CapCut-style: bars grow upward from the bottom baseline (not mirrored).
  ///
  /// [volumeAt] maps 0..1 across the clip to a gain (volume × fades) so the
  /// waveform height follows the volume envelope while dragging.
  void _paintCapCutWaveform(
    Canvas canvas,
    Rect rect,
    List<double> peaks, {
    required double viewWidth,
    double Function(double t)? volumeAt,
  }) {
    if (peaks.isEmpty || rect.width < 4 || rect.height < 6) return;

    const pitch = 3.0;
    const barW = 2.0;
    final barCount = math.max(1, (rect.width / pitch).floor());
    // Zoomed in, a long clip has tens of thousands of bars; only those on
    // screen are read and drawn.
    final firstBar = math.max(0, (-rect.left / pitch).floor() - 1);
    final endBar = math.min(
      barCount,
      ((viewWidth - rect.left) / pitch).ceil() + 1,
    );

    const bottomPad = 3.0;
    const topPad = 10.0; // leave room for the title badge
    final baseline = rect.bottom - bottomPad;
    final maxH = (rect.height - bottomPad - topPad).clamp(4.0, rect.height);
    const tipH = 2.2;
    const peakThreshold = 0.72;

    canvas.drawLine(
      Offset(rect.left, baseline),
      Offset(rect.right, baseline),
      Paint()
        ..color = _capCutAudioBaseline
        ..strokeWidth = 1,
    );

    final barPaint = Paint()..color = _capCutAudioBar;
    final tipPaint = Paint()..color = _capCutAudioPeakTip;

    for (var i = firstBar; i < endBar; i++) {
      final t = barCount <= 1 ? 0.0 : (i + 0.5) / barCount;
      final gain = (volumeAt?.call(t) ?? 1.0).clamp(0.0, 1.0);
      final amp = (_peakForBar(peaks, i, barCount) * gain).clamp(0.0, 1.0);
      if (amp < 0.015) continue;
      final h = math.max(1.0, maxH * amp);
      final left = rect.left + i * pitch + (pitch - barW) / 2;
      final top = baseline - h;
      final barRect = RRect.fromRectAndRadius(
        Rect.fromLTWH(left, top, barW, h),
        const Radius.circular(0.8),
      );
      canvas.drawRRect(barRect, barPaint);

      if (amp >= peakThreshold && h > tipH + 1) {
        canvas.drawRRect(
          RRect.fromRectAndRadius(
            Rect.fromLTWH(left, top, barW, tipH),
            const Radius.circular(0.6),
          ),
          tipPaint,
        );
      }
    }
  }

  /// Loudest of the [peaks] that fall on bar [i] of [barCount].
  double _peakForBar(List<double> peaks, int i, int barCount) {
    final a = (i * peaks.length / barCount).floor();
    final b = (((i + 1) * peaks.length / barCount).ceil()).clamp(
      a + 1,
      peaks.length,
    );
    var m = 0.0;
    for (var j = a; j < b; j++) {
      if (peaks[j] > m) m = peaks[j];
    }
    return m;
  }

  void _paintAudioTitleBadge(Canvas canvas, Rect rect, String title) {
    final trimmed = title.trim();
    if (trimmed.isEmpty || rect.width < 28) return;

    const padH = 6.0;
    const padV = 3.0;
    const margin = 4.0;
    final maxTextW = rect.width - margin * 2 - padH * 2;
    if (maxTextW < 12) return;

    final painter = TextPainter(
      text: TextSpan(
        text: trimmed,
        style: const TextStyle(
          fontSize: 10,
          fontWeight: FontWeight.w600,
          color: Colors.white,
          height: 1.1,
        ),
      ),
      maxLines: 1,
      ellipsis: '…',
      textDirection: TextDirection.ltr,
    )..layout(maxWidth: maxTextW);

    final badge = Rect.fromLTWH(
      rect.left + margin,
      rect.top + margin,
      painter.width + padH * 2,
      painter.height + padV * 2,
    );
    canvas.drawRect(badge, Paint()..color = _capCutAudioTitleBg);
    painter.paint(
      canvas,
      Offset(rect.left + margin + padH, rect.top + margin + padV),
    );
    painter.dispose();
  }

  void _paintClipTrack(Canvas canvas, Size size) {
    if (segments.isEmpty) return;

    final filmTop = 0.0;
    final filmBottom = hasSourceAudio
        ? _videoFilmstripHeight
        : _videoTrackHeight;
    final audioTop = _videoFilmstripHeight;
    final audioBottom = _videoTrackHeight;
    final preview = segmentReorderPreview;
    final reordering =
        segmentReorderActive &&
        preview != null &&
        preview.length > 1 &&
        segmentReorderDraggingId != null;

    if (reordering) {
      _paintEqualWidthReorderTrack(
        canvas,
        preview: preview,
        draggingId: segmentReorderDraggingId!,
        fingerX: segmentReorderFingerX ?? 0,
        stripLeft: segmentReorderStripLeft ?? 0,
        filmTop: filmTop,
        filmBottom: filmBottom,
        audioTop: audioTop,
        viewWidth: size.width,
        audioBottom: audioBottom,
      );
      return;
    }

    // Full committed duration behind the filmstrip — video ∪ music ∪ text.
    // Tails past the last picture are solid black (export matches).
    final envelopeLeft = _x(Duration.zero);
    final envelopeRight = _x(envelopeDuration);
    if (envelopeRight > envelopeLeft) {
      canvas.drawRect(
        Rect.fromLTRB(envelopeLeft, filmTop, envelopeRight, audioBottom),
        Paint()..color = Colors.black.withValues(alpha: 0.4),
      );
    }

    final videoPacked = exportTimelineDuration(segments);
    var sequenceOffset = Duration.zero;
    for (var i = 0; i < segments.length; i++) {
      final segment = segments[i];
      if (segment.duration <= Duration.zero) {
        sequenceOffset += segment.duration;
        continue;
      }

      final rawLeft = _x(sequenceOffset);
      final rawRight = _x(sequenceOffset + segment.duration);
      final bounds = segmentBlockBounds(
        rawLeft: rawLeft,
        rawRight: rawRight,
        gapBefore: i > 0,
        gapAfter: i < segments.length - 1,
      );
      if (bounds.left > size.width + _offscreenMargin) break;
      if (bounds.right < -_offscreenMargin) {
        sequenceOffset += segment.duration;
        continue;
      }

      final selected = segment.id == selectedSegmentId;
      final showAudio = hasSourceAudio && !_segmentIsImage(segment);
      final clipFilmBottom = showAudio
          ? _videoFilmstripHeight
          : _videoTrackHeight;
      final filmRect = Rect.fromLTRB(
        bounds.left,
        filmTop,
        bounds.right,
        clipFilmBottom,
      );

      _paintFilmstrip(canvas, filmRect, segment, viewWidth: size.width);

      canvas.drawRect(
        filmRect,
        Paint()..color = Colors.black.withValues(alpha: 0.12),
      );

      if (showAudio) {
        final audioRect = Rect.fromLTRB(
          bounds.left,
          audioTop,
          bounds.right,
          audioBottom,
        );
        _paintSourceAudioBand(
          canvas,
          audioRect,
          segment,
          selected: selected,
          viewWidth: size.width,
        );
      }
      if (segment.speed != 1) _paintSpeedBadge(canvas, filmRect, segment.speed);

      sequenceOffset += segment.duration;
    }

    // Music/text past picture → black pad on the video track to the project end.
    if (envelopeDuration > videoPacked && videoPacked > Duration.zero) {
      final padLeft = _x(videoPacked);
      final padRight = _x(envelopeDuration);
      if (padRight > padLeft) {
        canvas.drawRect(
          Rect.fromLTRB(padLeft, filmTop, padRight, audioBottom),
          Paint()..color = Colors.black,
        );
        if (hasSourceAudio) {
          canvas.drawRect(
            Rect.fromLTRB(padLeft, audioTop, padRight, audioBottom),
            Paint()..color = const Color(0xFF0A0A0A),
          );
        }
      }
    }

    _paintCutMarkers(canvas, size, filmTop, filmBottom, audioBottom);

    // Selected trim caps last — outside end-caps would otherwise be covered by
    // the next segment painted later in the loop.
    _paintSelectedSegmentHandles(canvas, filmTop, audioBottom);
  }

  /// Equal-width slots; neighbors shift when the float crosses their center.
  void _paintEqualWidthReorderTrack(
    Canvas canvas, {
    required List<ClipSegment> preview,
    required String draggingId,
    required double fingerX,
    required double stripLeft,
    required double filmTop,
    required double filmBottom,
    required double audioTop,
    required double audioBottom,
    required double viewWidth,
  }) {
    final cell = _videoTrackHeight;
    final stride = cell + _segmentReorderCellGap;
    final dragIndex = preview.indexWhere((s) => s.id == draggingId);
    if (dragIndex < 0) return;

    ClipSegment? floating;

    for (var i = 0; i < preview.length; i++) {
      final segment = preview[i];
      final left = reorderStripSlotLeft(
        index: i,
        stripLeft: stripLeft,
        stride: stride,
      );
      final right = left + cell;
      final fullRect = Rect.fromLTRB(left, filmTop, right, audioBottom);

      if (segment.id == draggingId) {
        floating = segment;
        canvas.drawRRect(
          RRect.fromRectAndRadius(fullRect, const Radius.circular(6)),
          Paint()..color = Colors.white.withValues(alpha: 0.08),
        );
        canvas.drawRRect(
          RRect.fromRectAndRadius(fullRect, const Radius.circular(6)),
          Paint()
            ..color = Colors.white.withValues(alpha: 0.25)
            ..style = PaintingStyle.stroke
            ..strokeWidth = 1.5,
        );
        continue;
      }

      final showAudio = hasSourceAudio && !_segmentIsImage(segment);
      final clipFilmBottom = showAudio
          ? _videoFilmstripHeight
          : _videoTrackHeight;
      final clipFilmRect = Rect.fromLTRB(left, filmTop, right, clipFilmBottom);
      _paintFilmstrip(canvas, clipFilmRect, segment, viewWidth: viewWidth);
      canvas.drawRect(
        clipFilmRect,
        Paint()..color = Colors.black.withValues(alpha: 0.12),
      );
      if (showAudio) {
        final audioRect = Rect.fromLTRB(left, audioTop, right, audioBottom);
        _paintSourceAudioBand(
          canvas,
          audioRect,
          segment,
          selected: false,
          viewWidth: viewWidth,
        );
      }
      canvas.drawRRect(
        RRect.fromRectAndRadius(fullRect, const Radius.circular(6)),
        Paint()
          ..color = Colors.white.withValues(alpha: 0.16)
          ..style = PaintingStyle.stroke
          ..strokeWidth = 1,
      );
    }

    if (floating == null) return;
    final floatLeft = fingerX - cell / 2;
    final floatRect = Rect.fromLTRB(
      floatLeft,
      filmTop,
      floatLeft + cell,
      audioBottom,
    );
    final floatShowAudio = hasSourceAudio && !_segmentIsImage(floating);
    final filmFloat = Rect.fromLTRB(
      floatRect.left,
      filmTop,
      floatRect.right,
      floatShowAudio ? _videoFilmstripHeight : _videoTrackHeight,
    );
    canvas.save();
    canvas.drawRRect(
      RRect.fromRectAndRadius(floatRect, const Radius.circular(6)),
      Paint()..color = Colors.black.withValues(alpha: 0.5),
    );
    _paintFilmstrip(canvas, filmFloat, floating, viewWidth: viewWidth);
    canvas.drawRect(
      filmFloat,
      Paint()..color = Colors.black.withValues(alpha: 0.08),
    );
    if (floatShowAudio) {
      final audioRect = Rect.fromLTRB(
        floatRect.left,
        audioTop,
        floatRect.right,
        audioBottom,
      );
      _paintSourceAudioBand(
        canvas,
        audioRect,
        floating,
        selected: true,
        viewWidth: viewWidth,
      );
    }
    canvas.drawRRect(
      RRect.fromRectAndRadius(floatRect, const Radius.circular(6)),
      Paint()
        ..color = AppTheme.accent
        ..style = PaintingStyle.stroke
        ..strokeWidth = 2,
    );
    canvas.restore();
  }

  void _paintSelectedSegmentHandles(
    Canvas canvas,
    double filmTop,
    double audioBottom,
  ) {
    final id = selectedSegmentId;
    if (id == null) return;

    var sequenceOffset = Duration.zero;
    for (var i = 0; i < segments.length; i++) {
      final segment = segments[i];
      if (segment.duration <= Duration.zero) {
        sequenceOffset += segment.duration;
        continue;
      }
      if (segment.id != id) {
        sequenceOffset += segment.duration;
        continue;
      }

      final rawLeft = _x(sequenceOffset);
      final rawRight = _x(sequenceOffset + segment.duration);
      final bounds = segmentBlockBounds(
        rawLeft: rawLeft,
        rawRight: rawRight,
        gapBefore: i > 0,
        gapAfter: i < segments.length - 1,
      );
      final edge = pressedSegmentHandleAtStart;
      _paintClipSelectionChrome(
        canvas,
        Rect.fromLTRB(bounds.left, filmTop, bounds.right, audioBottom),
        strokeWidth: 2,
        startPressed: pressedSegmentMove || edge == true,
        endPressed: pressedSegmentMove || edge == false,
        railsPressed: pressedSegmentMove,
      );
      return;
    }
  }

  void _paintCutMarkers(
    Canvas canvas,
    Size size,
    double filmTop,
    double filmBottom,
    double audioBottom,
  ) {
    final picture = exportTimelineDuration(segments);
    final includeEnd = envelopeDuration > picture && picture > Duration.zero;
    final end = includeEnd ? segments.length : segments.length - 1;
    if (end <= 0) return;

    var cutAt = Duration.zero;
    for (var i = 0; i < end; i++) {
      final segment = segments[i];
      final clipLeft = _x(cutAt);
      cutAt += segment.duration;
      if (clipLeft > size.width + _offscreenMargin) break;
      // The band of a transition stays inside the two clips it joins; the
      // last cut's runs into the black tail.
      final reach = i < segments.length - 1
          ? cutAt + segments[i + 1].duration
          : envelopeDuration;
      if (_x(reach) < -_offscreenMargin) continue;
      if (_cutMarkerHiddenBySegmentFocus(i)) continue;
      final hasFx = segment.hasTransition;
      final selected = selectedTransitionAfterIndex == i;
      final cutX = _x(cutAt);

      // Applied transition: translucent yellow duration band (start→end).
      if (hasFx) {
        final span = transitionSequenceSpan(
          segments,
          i,
          sequenceDuration: envelopeDuration,
          pictureDuration: picture,
          cutAt: cutAt,
        );
        if (span != null) {
          var left = _x(span.start);
          var right = _x(span.end);
          if (right - left < _transitionMinPixelWidth) {
            final mid = (left + right) / 2;
            left = mid - _transitionMinPixelWidth / 2;
            right = mid + _transitionMinPixelWidth / 2;
          }
          final band = Rect.fromLTRB(left, filmTop, right, audioBottom);
          canvas.drawRRect(
            RRect.fromRectAndRadius(band, const Radius.circular(3)),
            Paint()
              ..color = AppTheme.accent.withValues(
                alpha: selected ? 0.38 : 0.28,
              ),
          );
        }
      }

      final chip = Rect.fromCenter(
        center: Offset(cutX, (filmTop + audioBottom) / 2),
        width: _cutMarkerWidth,
        height: _cutMarkerHeight,
      );
      final rounded = RRect.fromRectAndRadius(
        chip,
        const Radius.circular(_cutMarkerRadius),
      );

      // Soft shadow so the chip reads on bright filmstrip tiles.
      canvas.drawRRect(
        rounded.shift(const Offset(0, 0.8)),
        Paint()..color = Colors.black.withValues(alpha: 0.22),
      );
      // Translucent chip — filmstrip / audio peek through underneath.
      canvas.drawRRect(
        rounded,
        Paint()..color = Colors.white.withValues(alpha: 0.72),
      );

      _paintCutMarkerIcon(
        canvas,
        chip,
        hasTransition: hasFx,
        selected: selected,
      );
    }
  }

  bool _cutMarkerHiddenBySegmentFocus(int afterIndex) {
    final selectedId = selectedSegmentId;
    if (selectedId == null || afterIndex < 0 || afterIndex >= segments.length) {
      return false;
    }
    if (isEndCutIndex(segments, afterIndex)) {
      return segments[afterIndex].id == selectedId;
    }
    if (afterIndex >= segments.length - 1) return false;
    return segments[afterIndex].id == selectedId ||
        segments[afterIndex + 1].id == selectedId;
  }

  void _paintCutMarkerIcon(
    Canvas canvas,
    Rect chip, {
    required bool hasTransition,
    bool selected = false,
  }) {
    // Selected: warm amber so the cut chip alone reads as focused.
    final color = selected
        ? AppTheme.accent
        : const Color(0xFF1F1F1F).withValues(alpha: 0.88);
    if (!hasTransition) {
      paintHardCutIcon(canvas, chip, color: color);
      return;
    }
    paintTransitionCutIcon(canvas, chip, color: color);
  }

  void _paintSourceAudioBand(
    Canvas canvas,
    Rect rect,
    ClipSegment segment, {
    required bool selected,
    required double viewWidth,
  }) {
    canvas.drawRect(rect, Paint()..color = _capCutAudioBg);

    canvas.save();
    canvas.clipRect(rect);

    _paintSegmentWaveform(canvas, rect, segment, viewWidth: viewWidth);

    final volumePressed = segment.id == pressedVolumeSegmentId;
    canvas.drawPath(
      _segmentEnvelopePath(segment, rect),
      Paint()
        ..color = volumePressed
            ? AppTheme.accent.withValues(alpha: 0.95)
            : Colors.white.withValues(alpha: selected ? 0.72 : 0.45)
        ..style = PaintingStyle.stroke
        ..strokeWidth = volumePressed ? 2.0 : 1.0
        ..strokeCap = StrokeCap.round
        ..strokeJoin = StrokeJoin.round,
    );
    canvas.restore();

    if (selected) {
      final fade = segment.id == selectedSegmentId
          ? pressedSegmentFadeAtIn
          : null;
      _paintFadeHandle(
        canvas,
        _segmentFadeHandleOffset(segment, rect.left, rect.right, fadeIn: true),
        pressed: fade == true,
      );
      _paintFadeHandle(
        canvas,
        _segmentFadeHandleOffset(segment, rect.left, rect.right, fadeIn: false),
        pressed: fade == false,
      );
    }
  }

  Path _segmentEnvelopePath(ClipSegment segment, Rect rect) {
    const pad = 3.0;
    final usable = (rect.height - pad * 2).clamp(1.0, double.infinity);
    final bottom = rect.bottom - pad;
    final path = Path();
    const samples = 48;
    final clipMs = segment.duration.inMilliseconds.clamp(1, 1 << 31);
    for (var i = 0; i <= samples; i++) {
      final t = i / samples;
      final local = Duration(milliseconds: (clipMs * t).round());
      final y = bottom - segment.volumeAt(local) * usable;
      final x = rect.left + rect.width * t;
      if (i == 0) {
        path.moveTo(x, y);
      } else {
        path.lineTo(x, y);
      }
    }
    return path;
  }

  Offset _segmentFadeHandleOffset(
    ClipSegment segment,
    double left,
    double right, {
    required bool fadeIn,
  }) {
    final xs = audioFadeHandleXs(
      left: left,
      right: right,
      fadeIn: segment.effectiveFadeIn,
      fadeOut: segment.effectiveFadeOut,
      duration: segment.duration,
    );
    const pad = 3.0;
    final usable = (_videoAudioHeight - pad * 2).clamp(1.0, double.infinity);
    final top = _videoFilmstripHeight;
    final bottom = top + _videoAudioHeight;
    final y = bottom - pad - segment.volume.clamp(0.0, 1.0) * usable;
    return Offset(fadeIn ? xs.inX : xs.outX, y);
  }

  List<double> _sourcePeaksForSegment(ClipSegment segment) {
    // Stills have no source audio — never borrow another clip's peaks.
    if (_segmentIsImage(segment)) return const [];
    final mediaId = segment.mediaId;
    if (mediaId != null) {
      final peaks = sourceAudioWaveforms[mediaId];
      if (peaks != null && peaks.isNotEmpty) return peaks;
      // Known media with no peaks of its own (silent video / still mis-tag).
      return const [];
    }
    // Single-source / untagged clips: use the only decoded strip.
    if (sourceAudioWaveforms.length == 1) {
      return sourceAudioWaveforms.values.first;
    }
    final emptyKey = sourceAudioWaveforms[''];
    if (emptyKey != null && emptyKey.isNotEmpty) return emptyKey;
    return const [];
  }

  Duration _sourceDurationForSegment(ClipSegment segment, List<double> peaks) {
    final mediaId = segment.mediaId;
    if (mediaId != null) {
      final known = sourceAudioDurations[mediaId];
      if (known != null && known > Duration.zero) return known;
      for (final asset in mediaAssets) {
        if (asset.id == mediaId && asset.duration > Duration.zero) {
          return asset.duration;
        }
      }
    }
    if (sourceAudioDurations.length == 1) {
      final only = sourceAudioDurations.values.first;
      if (only > Duration.zero) return only;
    }
    if (mediaAssets.length == 1 && mediaAssets.first.duration > Duration.zero) {
      return mediaAssets.first.duration;
    }
    if (segment.end > Duration.zero) return segment.end;
    // Last resort: stretch the whole peak strip across the clip body.
    return segment.duration > Duration.zero
        ? segment.duration
        : const Duration(milliseconds: 1);
  }

  void _paintSegmentWaveform(
    Canvas canvas,
    Rect rect,
    ClipSegment segment, {
    required double viewWidth,
  }) {
    if (rect.width < 4) return;
    final peaks = _sourcePeaksForSegment(segment);
    if (peaks.isEmpty) return;

    // segment.start/end are local media times — never map against packed
    // project.duration (sourceDuration), which collapses the waveform.
    final totalMs = _sourceDurationForSegment(
      segment,
      peaks,
    ).inMilliseconds.clamp(1, 1 << 31);

    // After split/delete, start can sit at/near the source end — never call
    // clamp(lower, upper) with lower > upper (e.g. startF+0.001 > 1.0).
    var startF = (segment.start.inMilliseconds / totalMs).clamp(0.0, 1.0);
    var endF = (segment.end.inMilliseconds / totalMs).clamp(0.0, 1.0);
    if (endF < startF) {
      final swap = startF;
      startF = endF;
      endF = swap;
    }
    if (endF - startF < 0.001) {
      if (startF >= 0.999) {
        startF = 0.999;
        endF = 1.0;
      } else {
        endF = (startF + 0.001).clamp(0.0, 1.0);
      }
    }

    final lastPeak = peaks.length - 1;
    final i0 = (startF * lastPeak).floor().clamp(0, lastPeak);
    final i1Lower = (i0 + 1).clamp(0, peaks.length);
    final i1 = (endF * lastPeak).ceil().clamp(i1Lower, peaks.length);
    final clipMs = segment.duration.inMilliseconds.clamp(1, 1 << 31);
    _paintCapCutWaveform(
      canvas,
      rect,
      peaks.sublist(i0, i1),
      viewWidth: viewWidth,
      volumeAt: (t) {
        final local = Duration(milliseconds: (clipMs * t).round());
        return segment.volumeAt(local);
      },
    );
  }

  void _paintTextInScrollContent(
    Canvas canvas,
    Size size,
    double viewportHeight,
  ) {
    final textOrigin = musicContentHeight;
    final laneCount = overlays.isEmpty ? 1 : overlayLaneCount(overlays);
    for (var lane = 0; lane < laneCount; lane++) {
      final laneTop = textOrigin + lane * _laneStride;
      if (laneTop - lanesScrollY > viewportHeight ||
          laneTop - lanesScrollY + _laneHeight < 0) {
        continue;
      }
      canvas.drawRRect(
        RRect.fromRectAndRadius(
          Rect.fromLTRB(0, laneTop, size.width, laneTop + _laneHeight),
          const Radius.circular(4),
        ),
        Paint()..color = AppTheme.surface,
      );
    }

    for (final overlay in overlays) {
      if (overlay.id == selectedOverlayId) continue;
      _paintOverlayClip(canvas, size, overlay, selected: false);
    }
    for (final overlay in overlays) {
      if (overlay.id != selectedOverlayId) continue;
      _paintOverlayClip(canvas, size, overlay, selected: true);
    }
  }

  void _paintOverlayClip(
    Canvas canvas,
    Size size,
    TextOverlay overlay, {
    required bool selected,
  }) {
    final laneTop = musicContentHeight + overlay.lane * _laneStride;
    final viewportHeight = size.height - _scrollRegionTop;
    if (laneTop - lanesScrollY > viewportHeight ||
        laneTop - lanesScrollY + _laneHeight < 0) {
      return;
    }

    final span = overlayTimelineSpan(overlay, segments);
    if (span == null) return;

    final left = _x(span.start);
    final right = _x(span.end);
    if (right < 0 || left > size.width) return;

    final rect = Rect.fromLTRB(left, laneTop, right, laneTop + _laneHeight);

    // Stickers and effects share the text track, each with its own fill.
    final fill = switch (overlay.kind) {
      OverlayKind.text => _textClipFill,
      OverlayKind.sticker => _stickerClipFill,
      OverlayKind.effect => _effectClipFill,
    };
    canvas.drawRRect(
      RRect.fromRectAndRadius(
        // A hairline of lane between neighbours so each bar reads apart.
        selected ? rect : Rect.fromLTRB(left, rect.top, right - 1, rect.bottom),
        selected ? Radius.zero : _clipRadius,
      ),
      Paint()..color = fill,
    );
    _paintLaneLabel(canvas, rect, switch (overlay.kind) {
      OverlayKind.text => overlay.text,
      OverlayKind.sticker =>
        overlay.text.trim().isEmpty ? 'Sticker' : overlay.text,
      OverlayKind.effect when overlay.isBeatHits => lookupAppLocalizations(
        Locale(languageCode),
      ).beatEffects,
      OverlayKind.effect => overlay.effect?.title(languageCode) ?? '',
    });

    if (selected) {
      final movePressed = overlay.id == selectedOverlayId && pressedOverlayMove;
      final edge = overlay.id == selectedOverlayId
          ? pressedOverlayHandleAtStart
          : null;
      _paintClipSelectionChrome(
        canvas,
        rect,
        strokeWidth: 2,
        startPressed: movePressed || edge == true,
        endPressed: movePressed || edge == false,
        railsPressed: movePressed,
      );
    }
  }

  /// Selection frame flush with side caps: filled top/bottom strips (not a
  /// centered stroke, which visually shortens the body vs the handles).
  void _paintClipSelectionChrome(
    Canvas canvas,
    Rect content, {
    required double strokeWidth,
    bool startPressed = false,
    bool endPressed = false,
    bool railsPressed = false,
  }) {
    final sw = strokeWidth.clamp(1.0, content.height / 2);
    final railColor = railsPressed ? AppTheme.accent : Colors.white;
    final paint = Paint()..color = railColor;
    canvas.drawRect(
      Rect.fromLTRB(content.left, content.top, content.right, content.top + sw),
      paint,
    );
    canvas.drawRect(
      Rect.fromLTRB(
        content.left,
        content.bottom - sw,
        content.right,
        content.bottom,
      ),
      paint,
    );
    if (trimLimitGlow > 0.01) {
      _paintTrimLimitGlow(
        canvas,
        content,
        atStart: trimLimitGlowAtStart,
        strength: trimLimitGlow,
      );
    }
    _drawHandle(
      canvas,
      content.left,
      top: content.top,
      bottom: content.bottom,
      color: startPressed ? AppTheme.accent : Colors.white,
      atStart: true,
      pressed: startPressed,
    );
    _drawHandle(
      canvas,
      content.right,
      top: content.top,
      bottom: content.bottom,
      color: endPressed ? AppTheme.accent : Colors.white,
      atStart: false,
      pressed: endPressed,
    );
  }

  /// Soft edge wash when a trim handle is held past its stop (Android-like).
  void _paintTrimLimitGlow(
    Canvas canvas,
    Rect content, {
    required bool atStart,
    required double strength,
  }) {
    if (content.width < 8 || content.height < 4) return;
    const glowW = 28.0;
    final width = math.min(glowW, content.width * 0.55);
    final rect = atStart
        ? Rect.fromLTWH(content.left, content.top, width, content.height)
        : Rect.fromLTWH(
            content.right - width,
            content.top,
            width,
            content.height,
          );
    final shader = LinearGradient(
      begin: atStart ? Alignment.centerLeft : Alignment.centerRight,
      end: atStart ? Alignment.centerRight : Alignment.centerLeft,
      colors: [
        Colors.white.withValues(alpha: 0.72 * strength),
        AppTheme.accent.withValues(alpha: 0.38 * strength),
        Colors.transparent,
      ],
      stops: const [0.0, 0.4, 1.0],
    ).createShader(rect);
    canvas.drawRect(rect, Paint()..shader = shader);
  }

  /// Names the layer inside its bar so stacked lanes stay distinguishable.
  void _paintLaneLabel(Canvas canvas, Rect rect, String text) {
    const padding = 8.0;
    final trimmed = text.trim();
    if (trimmed.isEmpty) return;
    final maxWidth = rect.width - padding * 2;
    if (maxWidth < 16) return;

    final painter = TextPainter(
      text: TextSpan(
        text: trimmed,
        style: laneLabelStyle.copyWith(
          shadows: const [Shadow(blurRadius: 2, color: Color(0x66000000))],
        ),
      ),
      maxLines: 1,
      ellipsis: '…',
      textDirection: TextDirection.ltr,
    )..layout(maxWidth: maxWidth);

    canvas.save();
    canvas.clipRect(rect.deflate(1));
    painter.paint(
      canvas,
      Offset(rect.left + padding, rect.center.dy - painter.height / 2),
    );
    canvas.restore();
    painter.dispose();
  }

  void _paintLaneScrollbar(Canvas canvas, Size size, double viewportHeight) {
    if (viewportHeight <= 4 || lanesContentHeight <= viewportHeight) return;

    final rawThumb = viewportHeight * viewportHeight / lanesContentHeight;
    // When the dock is tiny, min thumb must not exceed viewport or clamp throws.
    final minThumb = math.min(18.0, viewportHeight);
    final thumbHeight = rawThumb.clamp(minThumb, viewportHeight);
    final maxScroll = lanesContentHeight - viewportHeight;
    if (maxScroll <= 0) return;
    final progress = (lanesScrollY / maxScroll).clamp(0.0, 1.0);
    final top = _scrollRegionTop + progress * (viewportHeight - thumbHeight);

    canvas.drawRRect(
      RRect.fromRectAndRadius(
        Rect.fromLTWH(size.width - 3, top, 3, thumbHeight),
        const Radius.circular(2),
      ),
      Paint()..color = Colors.white.withValues(alpha: 0.3),
    );
  }

  void _paintPlayhead(Canvas canvas, Size size) {
    // Pinned to the centre by construction: scrollPx is derived from playhead.
    final headX = size.width / 2;
    canvas.drawLine(
      Offset(headX, 0),
      Offset(headX, size.height),
      Paint()
        ..color = Colors.white
        ..strokeWidth = 2,
    );
  }

  void _paintFilmstrip(
    Canvas canvas,
    Rect rect,
    ClipSegment segment, {
    required double viewWidth,
  }) {
    if (filmstrip.frames.isEmpty ||
        rect.width <= 0 ||
        segment.duration <= Duration.zero) {
      return;
    }

    canvas.save();
    canvas.clipRect(rect);

    final tileCount = math.max(1, (rect.width / _filmstripTileWidth).ceil());
    // Zoomed in, a clip is thousands of tiles wide; only those on screen draw.
    final firstVisible = math.max(
      0,
      (-rect.left / _filmstripTileWidth).floor(),
    );
    for (var i = firstVisible; i < tileCount; i++) {
      final left = rect.left + i * _filmstripTileWidth;
      if (left >= rect.right || left >= viewWidth) break;

      // Fixed tile width — only the last tile stretches to the segment edge.
      // Using (rect.right - left) for every tile made sampleX the midpoint of
      // the *remaining* span, so early tiles showed mid/end frames (e.g. E
      // under a playhead that should show A).
      final isLast =
          i == tileCount - 1 || left + _filmstripTileWidth >= rect.right;
      final width = isLast ? (rect.right - left) : _filmstripTileWidth;
      if (width <= 0) break;

      final centerFraction = ((left - rect.left) + width / 2) / rect.width;
      final sourceMs =
          segment.start.inMilliseconds +
          (segment.sourceDuration.inMilliseconds *
                  centerFraction.clamp(0.0, 1.0))
              .round();
      final endMs = segment.end.inMilliseconds - 1;
      final upperMs = endMs >= segment.start.inMilliseconds
          ? endMs
          : segment.start.inMilliseconds;
      final clampedMs = sourceMs.clamp(segment.start.inMilliseconds, upperMs);
      final frame = _nearestFilmstripFrame(
        Duration(milliseconds: clampedMs.toInt()),
        within: segment,
      );
      if (frame == null) continue;
      // debugDisposed throws in release/profile (asserts off) and aborted the
      // whole CustomPaint — filmstrip + centre playhead both vanished.
      if (kDebugMode && frame.image.debugDisposed) continue;

      paintImage(
        canvas: canvas,
        rect: Rect.fromLTWH(left, rect.top, width, rect.height),
        image: frame.image,
        fit: BoxFit.cover,
        filterQuality: FilterQuality.low,
      );
    }
    canvas.restore();
  }

  /// `2x` in the clip's lower left; left out when the clip is too narrow.
  void _paintSpeedBadge(Canvas canvas, Rect rect, double speed) {
    final text = TextPainter(
      text: TextSpan(
        text: clipSpeedLabel(speed),
        style: AppType.micro.copyWith(color: AppTheme.ink),
      ),
      textDirection: TextDirection.ltr,
    )..layout();
    const pad = 4.0;
    // Clear of the trim handle, and in view while the clip is scrolled.
    final left = math.max(rect.left + 14, 4.0);
    final box = Rect.fromLTWH(
      left,
      rect.bottom - text.height - 4,
      text.width + pad * 2,
      text.height + 2,
    );
    if (box.right <= rect.right - 14) {
      canvas.drawRRect(
        RRect.fromRectAndRadius(box, const Radius.circular(4)),
        Paint()..color = AppTheme.background.withValues(alpha: 0.72),
      );
      text.paint(canvas, box.topLeft + const Offset(pad, 1));
    }
    text.dispose();
  }

  bool _segmentIsImage(ClipSegment segment) {
    final id = segment.mediaId;
    if (id == null) return false;
    for (final asset in mediaAssets) {
      if (asset.id == id) return asset.isImage;
    }
    return false;
  }

  TimelineFilmstripFrame? _nearestFilmstripFrame(
    Duration sourceTime, {
    required ClipSegment within,
  }) {
    // Image holds: one still tiles across the whole clip width.
    final still = _segmentIsImage(within);
    return filmstrip.nearest(
      sourceTime,
      mediaId: within.mediaId,
      start: still ? null : within.start,
      end: still ? null : within.end,
    );
  }

  void _drawHandle(
    Canvas canvas,
    double x, {
    required double top,
    required double bottom,
    required Color color,
    required bool atStart,
    bool pressed = false,
  }) {
    final rect = overlayEdgeHandleRect(
      x,
      top: top,
      bottom: bottom,
      atStart: atStart,
    );
    canvas.drawRect(rect, Paint()..color = color);
    // CapCut-style grip cue down the middle of trim caps.
    final midX = rect.center.dx;
    canvas.drawLine(
      Offset(midX, rect.top + 5),
      Offset(midX, rect.bottom - 5),
      Paint()
        ..color = pressed
            ? Colors.white.withValues(alpha: 0.85)
            : const Color(0x66000000)
        ..strokeWidth = 1.5
        ..strokeCap = StrokeCap.round,
    );
  }

  /// Visualizes the exact start/end hit rect (outside the clip) in debug.
  void _paintDebugEdgeHitZone(
    Canvas canvas,
    double edgeX, {
    required double top,
    required double bottom,
    required bool atStart,
  }) {
    final rect = overlayEdgeHandleRect(
      edgeX,
      top: top,
      bottom: bottom,
      atStart: atStart,
    );
    canvas.drawRect(
      rect,
      Paint()..color = const Color(0x59FFFF00), // yellow ~35% alpha
    );
    canvas.drawRect(
      rect,
      Paint()
        ..color = const Color(0xCCFFEB3B)
        ..style = PaintingStyle.stroke
        ..strokeWidth = 1.5,
    );
  }

  @override
  bool shouldRepaint(covariant _TimelinePainter oldDelegate) {
    return oldDelegate.sequenceDuration != sequenceDuration ||
        oldDelegate.envelopeDuration != envelopeDuration ||
        oldDelegate.sequencePlayhead != sequencePlayhead ||
        oldDelegate.segments != segments ||
        oldDelegate.scrollPx != scrollPx ||
        oldDelegate.contentWidth != contentWidth ||
        oldDelegate.contentInsetX != contentInsetX ||
        oldDelegate.zoom != zoom ||
        oldDelegate.lanesScrollY != lanesScrollY ||
        oldDelegate.lanesContentHeight != lanesContentHeight ||
        oldDelegate.selectedOverlayId != selectedOverlayId ||
        oldDelegate.selectedSegmentId != selectedSegmentId ||
        oldDelegate.selectedMusicId != selectedMusicId ||
        oldDelegate.selectedTransitionAfterIndex !=
            selectedTransitionAfterIndex ||
        oldDelegate.pressedVolumeSegmentId != pressedVolumeSegmentId ||
        oldDelegate.pressedVolumeMusicId != pressedVolumeMusicId ||
        oldDelegate.pressedSegmentHandleAtStart !=
            pressedSegmentHandleAtStart ||
        oldDelegate.pressedMusicHandleAtStart != pressedMusicHandleAtStart ||
        oldDelegate.pressedOverlayHandleAtStart !=
            pressedOverlayHandleAtStart ||
        oldDelegate.pressedMusicFadeAtIn != pressedMusicFadeAtIn ||
        oldDelegate.pressedSegmentFadeAtIn != pressedSegmentFadeAtIn ||
        oldDelegate.pressedMusicMove != pressedMusicMove ||
        oldDelegate.pressedOverlayMove != pressedOverlayMove ||
        oldDelegate.pressedSegmentMove != pressedSegmentMove ||
        oldDelegate.segmentReorderActive != segmentReorderActive ||
        oldDelegate.segmentReorderPreview != segmentReorderPreview ||
        oldDelegate.segmentReorderDraggingId != segmentReorderDraggingId ||
        oldDelegate.segmentReorderFingerX != segmentReorderFingerX ||
        oldDelegate.segmentReorderStripLeft != segmentReorderStripLeft ||
        oldDelegate.musicContentHeight != musicContentHeight ||
        oldDelegate.filmstrip != filmstrip ||
        oldDelegate.mediaAssets != mediaAssets ||
        oldDelegate.musicTracks != musicTracks ||
        oldDelegate.musicWaveforms != musicWaveforms ||
        oldDelegate.sourceAudioWaveforms != sourceAudioWaveforms ||
        oldDelegate.sourceAudioDurations != sourceAudioDurations ||
        oldDelegate.hasSourceAudio != hasSourceAudio ||
        oldDelegate.sourceDuration != sourceDuration ||
        oldDelegate.overlays != overlays ||
        oldDelegate.trimLimitGlow != trimLimitGlow ||
        oldDelegate.trimLimitGlowAtStart != trimLimitGlowAtStart ||
        oldDelegate.pictureEndGuideVisible != pictureEndGuideVisible;
  }
}

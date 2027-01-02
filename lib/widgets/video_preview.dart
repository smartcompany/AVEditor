import 'dart:io';
import 'dart:math' as math;

import 'package:aveditor/models/clip_segment.dart';
import 'package:aveditor/models/text_composition.dart';
import 'package:aveditor/models/text_entrance_animation.dart';
import 'package:aveditor/models/text_overlay.dart';
import 'package:aveditor/utils/clip_segment_ops.dart';
import 'package:aveditor/theme/app_theme.dart';
import 'package:aveditor/utils/overlay_event_log.dart';
import 'package:aveditor/utils/overlay_guides.dart';
import 'package:aveditor/widgets/beat_motion.dart';
import 'package:aveditor/widgets/basic_text_edit_toolbar.dart';
import 'package:aveditor/widgets/outlined_caret.dart';
import 'package:aveditor/widgets/overlay_geometry.dart';
import 'package:aveditor/utils/text_fx_eval.dart';
import 'package:aveditor/widgets/overlay_text_layout.dart';
import 'package:aveditor/widgets/overflow_hit_stack.dart';
import 'package:aveditor/widgets/text_composition_paint.dart';
import 'package:aveditor/widgets/text_entrance.dart';
import 'package:aveditor/services/text_template_pack_service.dart';
import 'package:aveditor/widgets/text_template_pack_browser.dart';
import 'package:aveditor/widgets/video_effect_paint.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:path/path.dart' as p;

export 'overlay_geometry.dart' show OverlayGeometry, OverlayBox;

/// Metrics for the hidden edit field when a composition pack paints per-slot
/// sizes (e.g. Chat Message bubbles at ~0.55× overlay fontSize).
({double fontSize, double? lineHeight, double padV}) _editMetricsForComposition(
  TextComposition? composition,
  double baseFontSize,
) {
  if (composition == null || composition.slots.isEmpty) {
    return (fontSize: baseFontSize, lineHeight: null, padV: 0);
  }
  var maxFactor = 0.0;
  var padVSum = 0.0;
  var padVCount = 0;
  for (final s in composition.slots) {
    if (s.fontSizeFactor > maxFactor) maxFactor = s.fontSizeFactor;
    if (s.boxFillArgb != null) {
      padVSum += s.boxPadVFactor;
      padVCount++;
    }
  }
  if (maxFactor <= 0) maxFactor = 1;
  final fontSize = (baseFontSize * maxFactor).clamp(10.0, baseFontSize);
  final padVFactor = padVCount > 0 ? padVSum / padVCount : 0.0;
  final padV = fontSize * padVFactor;
  // Match composition row advance: glyph + bubble pads + inter-slot gap.
  final slotH = fontSize * 1.05 + padV * 2;
  final gap = baseFontSize * composition.gapFactor;
  final lineHeight = ((slotH + gap) / fontSize).clamp(1.0, 4.0);
  return (fontSize: fontSize, lineHeight: lineHeight, padV: padV);
}

/// Limits in frame pixels — see [kOverlayFrameWidth].
const double minOverlayFontSize = 24;
const double maxOverlayFontSize = 240;

/// Normalized offset from center — allows placing boxes into letterbox / past edges.
const double maxOverlayOffset = 3.5;

/// An overlay's geometry after a drag, in frame pixels.
@immutable
class OverlayTransform {
  const OverlayTransform({
    required this.width,
    required this.height,
    required this.fontSize,
    required this.offset,
    required this.rotation,
  });

  final double width;
  final double height;
  final double fontSize;
  final Offset offset;
  final double rotation;
}

/// Reports a drag result: box and font always scale by the same factor.
typedef OverlayBoxChanged =
    void Function(TextOverlay overlay, OverlayTransform transform);

/// 9:16 preview with time-bound, draggable text overlays.
class VideoPreviewWithOverlays extends StatefulWidget {
  const VideoPreviewWithOverlays({
    super.key,
    required this.videoChild,
    required this.videoAspectRatio,
    this.canvasAspectRatio = 9 / 16,
    required this.overlays,
    required this.position,
    this.isPlaying = false,
    this.segments = const [],
    this.clipRotation = 0,
    this.selectedOverlayId,
    this.editingOverlayId,
    this.selectAllOnEdit = false,
    this.textHint,
    this.onOverlayDragStarted,
    this.onOverlayOffsetChanged,
    this.onOverlayBoxChanged,
    this.onOverlaySelected,
    this.onOverlayTextChanged,
    this.onEditingComplete,
    this.onRequestEdit,
    this.onBackgroundTap,
    this.onOverlayDeleted,
    this.onOverlayDuplicated,
    this.onOverlayEdit,
    this.hostViewportSize,
    this.projectDir,
    this.canDeleteAndCopy = true,
  });

  /// Null draws the texts alone, over whatever is behind.
  final Widget? videoChild;
  final double videoAspectRatio;

  /// Project frame. The video is fitted inside this shape.
  final double canvasAspectRatio;
  final List<TextOverlay> overlays;
  final Duration position;

  /// Playback flag. Short entrances also sample the playhead while scrubbing
  /// mid-entrance; crawl always tracks the playhead.
  final bool isPlaying;
  final List<ClipSegment> segments;

  /// Clockwise tilt of the video frame, in radians.
  final double clipRotation;
  final String? selectedOverlayId;
  final String? editingOverlayId;

  /// When entering inline edit, select the whole string (fresh text add).
  final bool selectAllOnEdit;

  final String? textHint;

  /// A move, resize or pinch really began (not a tap). Playback must stop, or
  /// the text leaves the screen under the finger.
  final VoidCallback? onOverlayDragStarted;
  final void Function(TextOverlay overlay, Offset offset)?
  onOverlayOffsetChanged;
  final OverlayBoxChanged? onOverlayBoxChanged;
  final ValueChanged<TextOverlay>? onOverlaySelected;
  final void Function(TextOverlay overlay, String text)? onOverlayTextChanged;
  final void Function(String source)? onEditingComplete;
  final ValueChanged<TextOverlay>? onRequestEdit;

  /// Tap that landed on the canvas but on no overlay.
  final VoidCallback? onBackgroundTap;

  /// Top-left corner handle.
  final ValueChanged<TextOverlay>? onOverlayDeleted;

  /// Bottom-left corner handle.
  final ValueChanged<TextOverlay>? onOverlayDuplicated;

  /// Top-right corner handle — opens the style / text editor sheet.
  final ValueChanged<TextOverlay>? onOverlayEdit;

  /// Editor slot size that letterboxes this canvas ([FittedBox] host).
  ///
  /// Knob chrome clamps to this viewport (video + gutters), not just the frame.
  final Size? hostViewportSize;

  /// Project root for resolving sticker relative paths (`media/stickers/…`).
  final String? projectDir;

  /// Whether the selected text has the delete and copy corner knobs.
  final bool canDeleteAndCopy;

  @override
  State<VideoPreviewWithOverlays> createState() =>
      VideoPreviewWithOverlaysState();
}

/// Which selection-chrome corner knob to resolve for coach marks.
enum OverlayChromeKnobKind { delete, edit, duplicate, resizeRotate }

/// Public state for [GlobalKey] pointer routing from [EditorScreen].
class VideoPreviewWithOverlaysState extends State<VideoPreviewWithOverlays> {
  /// Travel below this stays a tap instead of becoming a drag.
  /// Travel beyond this cancels a plain tap (select / open editor).
  static const _tapSlop = 18.0;

  final _canvasKey = GlobalKey();

  /// Corner X / copy / edit may jitter more than [_tapSlop] before we treat
  /// the press as a cancelled drag-away.
  static const _tapActionCancelSlop = 32.0;

  /// Finger jitter of a tap stays below this; beyond it the text is dragged.
  static const _dragStartSlop = 4.0;

  OverlayDrag? _activeDrag;
  bool _dragStartReported = false;
  int? _activePointer;
  TextOverlay? _tapTarget;

  /// Overlay under the active pointer — may differ from [widget.selectedOverlayId]
  /// until the parent rebuilds after a fresh select-on-down.
  TextOverlay? _gestureOverlay;

  /// True when this press selected a new overlay; release must not open edit.
  bool _suppressEditOnRelease = false;
  Offset? _lastLocal;
  bool _pointerMoved = false;
  double _pointerTravel = 0;
  int _moveLogCounter = 0;
  OverlayBox? _liveBox;
  OverlayBox? _resizeStartBox;
  Offset _resizeAccumulated = Offset.zero;

  /// Pointer vector from the box centre when a resize+rotate drag began.
  Offset? _rotateStartVector;

  /// Finger span when a two-finger pinch began.
  double? _pinchStartSpan;

  /// Alignment guides shown while moving / rotating.
  Set<OverlayGuide> _activeGuides = {};

  /// Every pointer currently down, in canvas coordinates. A second finger
  /// cancels any in-progress overlay gesture without affecting the video.
  final Map<int, Offset> _downPointers = {};
  double _previewW = 0;
  double _previewH = 0;

  double get _clipRotation => widget.clipRotation;

  TextOverlay? _overlayById(String? id) {
    if (id == null) return null;
    for (final overlay in widget.overlays) {
      // Effects cover the frame: nothing to grab, drag or edit on it.
      if (overlay.id == id && !overlay.isEffect) return overlay;
    }
    return null;
  }

  TextOverlay? get _selectedOverlay => _overlayById(widget.selectedOverlayId);

  TextOverlay? get _editingOverlay => _overlayById(widget.editingOverlayId);

  bool _isOnScreen(TextOverlay overlay) => widget.segments.isEmpty
      ? overlay.isVisibleAt(widget.position)
      : isOverlayVisibleAt(overlay, widget.segments, widget.position);

  /// Texts and stickers.
  List<TextOverlay> get _visibleOverlays => widget.overlays
      .where((overlay) => !overlay.isEffect && _isOnScreen(overlay))
      .toList(growable: false);

  Iterable<TextOverlay> get _visibleEffects => widget.overlays.where(
    (overlay) => overlay.isEffect && _isOnScreen(overlay),
  );

  /// Preview-canvas pixels per frame pixel.
  double get _frameScale => _previewW / kOverlayFrameWidth;

  /// FittedBox scale: on-screen px per canvas px (dock height changes this).
  double get _canvasScreenScale => OverlayGeometry.canvasScreenScale(
    previewW: _previewW,
    previewH: _previewH,
    hostViewport: widget.hostViewportSize,
  );

  /// Knob clamp in preview coords — video frame plus letterbox gutters.
  Rect get _knobClampRect {
    final host = widget.hostViewportSize;
    if (host == null || _previewW <= 0 || _previewH <= 0) {
      return OverlayGeometry.previewClampRect(_previewW, _previewH);
    }
    return OverlayGeometry.viewportClampRect(
      previewW: _previewW,
      previewH: _previewH,
      hostViewport: host,
    );
  }

  /// [overlay]'s box in canvas pixels, including any in-progress drag.
  OverlayBox _boxOf(TextOverlay overlay) {
    final liveId = _gestureOverlay?.id ?? widget.selectedOverlayId;
    if (overlay.id == liveId) {
      final live = _liveBox;
      if (live != null) return live;
    }
    return overlayBoxForFrame(overlay, frameWidth: _previewW);
  }

  /// Selected overlay's chrome knob in [ancestor] coordinates (coach marks).
  Rect? chromeKnobRectIn(
    RenderBox ancestor, {
    required OverlayChromeKnobKind kind,
  }) {
    final overlay = _overlayById(widget.selectedOverlayId);
    if (overlay == null || _previewW <= 0 || _previewH <= 0) return null;
    // Inline edit hides the corner knobs.
    if (overlay.id == widget.editingOverlayId && !overlay.isSticker) {
      return null;
    }
    final box = _boxOf(overlay);
    final scale = _canvasScreenScale;
    final corners = OverlayGeometry.resolveChromeCorners(
      previewW: _previewW,
      previewH: _previewH,
      box: box,
      clampRect: _knobClampRect,
      screenScale: scale,
    );
    final origin = OverlayGeometry.chromeTopLeft(
      previewW: _previewW,
      previewH: _previewH,
      box: box,
      screenScale: scale,
    );
    final localCenter =
        origin +
        switch (kind) {
          OverlayChromeKnobKind.delete => corners.delete,
          OverlayChromeKnobKind.edit => corners.edit,
          OverlayChromeKnobKind.duplicate => corners.duplicate,
          OverlayChromeKnobKind.resizeRotate => corners.resizeRotate,
        };
    final knob = OverlayGeometry.knobSize / scale;
    final local = Rect.fromCenter(
      center: localCenter,
      width: knob,
      height: knob,
    ).inflate(6);
    final canvas = _canvasKey.currentContext?.findRenderObject() as RenderBox?;
    if (canvas == null || !canvas.hasSize) return null;
    final topLeft = canvas.localToGlobal(local.topLeft, ancestor: ancestor);
    final bottomRight = canvas.localToGlobal(
      local.bottomRight,
      ancestor: ancestor,
    );
    return Rect.fromPoints(topLeft, bottomRight);
  }

  void _clearLiveGeometry() {
    _liveBox = null;
    _activeGuides = {};
  }

  void _setGuides(Set<OverlayGuide> next) {
    if (_sameGuides(_activeGuides, next)) return;
    if (next.isNotEmpty && next.difference(_activeGuides).isNotEmpty) {
      HapticFeedback.selectionClick();
    }
    _activeGuides = next;
  }

  bool _sameGuides(Set<OverlayGuide> a, Set<OverlayGuide> b) {
    if (identical(a, b)) return true;
    if (a.length != b.length) return false;
    return a.containsAll(b);
  }

  void _clearDragState() {
    _activeDrag = null;
    _activePointer = null;
    _tapTarget = null;
    _gestureOverlay = null;
    _suppressEditOnRelease = false;
    _lastLocal = null;
    _pointerMoved = false;
    _pointerTravel = 0;
    _moveLogCounter = 0;
    _resizeStartBox = null;
    _resizeAccumulated = Offset.zero;
    _rotateStartVector = null;
    _pinchStartSpan = null;
    _clearLiveGeometry();
  }

  @override
  void didUpdateWidget(covariant VideoPreviewWithOverlays oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.editingOverlayId != null && widget.editingOverlayId == null) {
      _clearDragState();
    }
    if (oldWidget.selectedOverlayId != widget.selectedOverlayId &&
        _activePointer == null) {
      _clearLiveGeometry();
    }
  }

  void _moveBy(TextOverlay overlay, Offset delta) {
    final box = _boxOf(overlay);
    final raw = Offset(
      (box.offset.dx + delta.dx / (_previewW / 2)).clamp(
        -maxOverlayOffset,
        maxOverlayOffset,
      ),
      (box.offset.dy + delta.dy / (_previewH / 2)).clamp(
        -maxOverlayOffset,
        maxOverlayOffset,
      ),
    );
    final snapped = snapOverlayGuides(
      offset: raw,
      rotation: box.rotation,
      box: box.copyWith(offset: raw),
      previewW: _previewW,
      previewH: _previewH,
      snapPosition: true,
    );
    setState(() {
      _liveBox = box.copyWith(offset: snapped.offset);
      _setGuides(snapped.guides);
    });
  }

  /// Corner drags scale the box and the font by one factor, so the text keeps
  /// filling the box and never distorts.
  void _resizeBy(
    TextOverlay overlay, {
    required Offset delta,
    required bool fromLeft,
    required bool fromTop,
  }) {
    final start = _resizeStartBox ?? _boxOf(overlay);
    _resizeStartBox ??= start;
    _resizeAccumulated += delta;

    final outward = Offset(
      fromLeft ? -_resizeAccumulated.dx : _resizeAccumulated.dx,
      fromTop ? -_resizeAccumulated.dy : _resizeAccumulated.dy,
    );
    // Project the drag onto the box diagonal so both axes contribute.
    final diagonal = Offset(start.width, start.height);
    final along =
        (outward.dx * diagonal.dx + outward.dy * diagonal.dy) /
        diagonal.distanceSquared;

    final scale = (1 + along).clamp(_minResizeScale(start), double.infinity);
    final next = start.scaled(scale);

    // Keep the opposite corner pinned. The box may be rotated, so the shift is
    // computed along the box's own axes and then rotated into canvas space.
    final signX = fromLeft ? -1.0 : 1.0;
    final signY = fromTop ? -1.0 : 1.0;
    final grow = Offset(
      signX * (next.width - start.width) / 2,
      signY * (next.height - start.height) / 2,
    );
    final rotated = _rotateVector(grow, start.rotation);
    final nextOffset = Offset(
      (start.offset.dx + rotated.dx / (_previewW / 2)).clamp(
        -maxOverlayOffset,
        maxOverlayOffset,
      ),
      (start.offset.dy + rotated.dy / (_previewH / 2)).clamp(
        -maxOverlayOffset,
        maxOverlayOffset,
      ),
    );

    setState(() => _liveBox = next.copyWith(offset: nextOffset));
  }

  /// Bottom-right corner: distance from the centre scales, angle rotates.
  ///
  /// The centre stays pinned so the box turns under the finger instead of
  /// swinging away from it.
  void _resizeRotateTo(TextOverlay overlay, Offset local) {
    final start = _resizeStartBox ?? _boxOf(overlay);
    _resizeStartBox ??= start;

    final centre = OverlayGeometry.boxCenter(
      previewW: _previewW,
      previewH: _previewH,
      box: start,
    );
    final from = _rotateStartVector;
    final to = local - centre;
    if (from == null || from.distance < 1 || to.distance < 1) return;

    final scale = math.max(to.distance / from.distance, _minResizeScale(start));
    final rawRotation = start.rotation + (to.direction - from.direction);
    final scaled = start.scaled(scale);
    final snapped = snapOverlayGuides(
      offset: scaled.offset,
      rotation: rawRotation,
      box: scaled,
      previewW: _previewW,
      previewH: _previewH,
      snapPosition: false,
      snapRotation: true,
    );

    setState(() {
      _liveBox = scaled.copyWith(rotation: snapped.rotation);
      _setGuides(snapped.guides);
    });
  }

  static Offset _rotateVector(Offset v, double radians) {
    if (radians == 0) return v;
    final cos = math.cos(radians);
    final sin = math.sin(radians);
    return Offset(v.dx * cos - v.dy * sin, v.dx * sin + v.dy * cos);
  }

  double _minResizeScale(OverlayBox start) {
    final scale = _frameScale;
    return [
      minOverlayBoxWidth * scale / start.width,
      minOverlayBoxHeight * scale / start.height,
      minOverlayFontSize * scale / start.fontSize,
    ].reduce((a, b) => a > b ? a : b);
  }

  void _beginDrag(TextOverlay overlay, OverlayDrag drag, Offset local) {
    final box = _boxOf(overlay);
    OverlayEventLog.log('PreviewDrag', 'dragBegin', {
      'id': overlay.id.substring(0, 8),
      'drag': drag.label,
      'boxW': box.width,
      'boxH': box.height,
    });
    _activeDrag = drag;
    _dragStartReported = false;
    if (drag.isResize) {
      _resizeStartBox = box;
      _resizeAccumulated = Offset.zero;
      // Anchored on the press, not the first move, so a single large move
      // still rotates by the angle the finger actually swept.
      _rotateStartVector =
          local -
          OverlayGeometry.boxCenter(
            previewW: _previewW,
            previewH: _previewH,
            box: box,
          );
    }
  }

  void _commitDrag(TextOverlay overlay, bool moved) {
    final drag = _activeDrag;
    if (drag == null) return;
    // Geometry commits on any real travel — tap-vs-drag slop is larger and
    // must not swallow small resize/rotate adjustments.
    if (_pointerTravel < 1.0 && !moved) return;

    final box = _boxOf(overlay);
    final scale = _frameScale;
    OverlayEventLog.log('PreviewDrag', 'commitGeometry', {
      'id': overlay.id.substring(0, 8),
      'drag': drag.label,
      'frameW': box.width / scale,
      'frameH': box.height / scale,
      'font': box.fontSize / scale,
      'offset': box.offset,
      'rotation': box.rotation,
    });
    if (drag.isResize) {
      widget.onOverlayBoxChanged?.call(
        overlay,
        OverlayTransform(
          width: box.width / scale,
          height: box.height / scale,
          fontSize: box.fontSize / scale,
          offset: box.offset,
          rotation: box.rotation,
        ),
      );
    } else {
      widget.onOverlayOffsetChanged?.call(overlay, box.offset);
    }
    _clearLiveGeometry();
  }

  TextOverlay? _topmostBodyAt(Offset local) {
    for (final overlay in _visibleOverlays.reversed) {
      final hit = OverlayGeometry.bodyContains(
        local,
        previewW: _previewW,
        previewH: _previewH,
        box: _boxOf(overlay),
      );
      if (hit) return overlay;
    }
    return null;
  }

  /// Span between the two earliest active pointers (stable id order).
  double? _pointerSpan() {
    if (_downPointers.length < 2) return null;
    final ids = _downPointers.keys.toList()..sort();
    final a = _downPointers[ids[0]];
    final b = _downPointers[ids[1]];
    if (a == null || b == null) return null;
    return (a - b).distance;
  }

  void _beginPinch(TextOverlay overlay) {
    final start = _boxOf(overlay);
    final span = _pointerSpan();
    OverlayEventLog.log('PreviewDrag', 'pinchBegin', {
      'id': overlay.id.substring(0, 8),
      'span': span,
      'boxW': start.width,
      'boxH': start.height,
    });
    _activeDrag = OverlayDrag.pinch;
    _activePointer = null;
    _tapTarget = null;
    _suppressEditOnRelease = true;
    _gestureOverlay = overlay;
    _lastLocal = null;
    _pointerMoved = false;
    _pointerTravel = 0;
    _moveLogCounter = 0;
    _resizeStartBox = start;
    _resizeAccumulated = Offset.zero;
    _rotateStartVector = null;
    _pinchStartSpan = span;
    _liveBox = start;
    widget.onOverlayDragStarted?.call();
  }

  void _updatePinch() {
    final overlay = _gestureOverlay ?? _selectedOverlay;
    final start = _resizeStartBox;
    final startSpan = _pinchStartSpan;
    final span = _pointerSpan();
    if (overlay == null || start == null || startSpan == null || span == null) {
      return;
    }
    if (startSpan < 1) return;

    final scale = math.max(span / startSpan, _minResizeScale(start));
    if ((scale - 1).abs() > 0.01) _pointerMoved = true;
    setState(() => _liveBox = start.scaled(scale));
  }

  void _endPinch() {
    final overlay = _gestureOverlay ?? _selectedOverlay;
    final moved = _pointerMoved;
    if (overlay != null) {
      OverlayEventLog.log('PreviewDrag', 'pinchEnd', {
        'id': overlay.id.substring(0, 8),
        'moved': moved,
      });
      _commitDrag(overlay, moved);
      if (!moved && _liveBox != null) {
        setState(_clearLiveGeometry);
      }
    }
    _activeDrag = null;
    _activePointer = null;
    _tapTarget = null;
    _gestureOverlay = null;
    _suppressEditOnRelease = false;
    _lastLocal = null;
    _pointerMoved = false;
    _pointerTravel = 0;
    _moveLogCounter = 0;
    _resizeStartBox = null;
    _resizeAccumulated = Offset.zero;
    _rotateStartVector = null;
    _pinchStartSpan = null;
    if (_activeGuides.isNotEmpty) {
      setState(() => _activeGuides = {});
    }
  }

  /// No selected overlay (or editing): a second finger abandons the gesture.
  void _cancelForMultiTouch() {
    _clearDragState();
  }

  /// True when this pointer is already driving an overlay move/resize/pinch.
  bool isHandlingOverlayPointer(int pointer) =>
      _activePointer == pointer &&
      _activeDrag != null &&
      !_activeDrag!.isTapAction;

  /// Whether a press at [event] would grab an overlay (move, resize, chrome)
  /// instead of empty-canvas play/pause — used so dock-resize yields to text.
  bool claimsOverlayPointer(PointerDownEvent event) {
    final local = _toPreviewLocal(event);
    if (local == null) return false;
    // globalToLocal still returns a point when the finger is on the dock
    // resize strip below the preview; oversized text bodyRects can contain
    // that extrapolated point and steal the handle. Only claim inside canvas.
    if (local.dx < 0 ||
        local.dy < 0 ||
        local.dx > _previewW ||
        local.dy > _previewH) {
      return false;
    }

    final editing = _editingOverlay;
    if (editing != null) {
      return OverlayGeometry.chromeContains(
        local,
        previewW: _previewW,
        previewH: _previewH,
        box: _boxOf(editing),
        screenScale: _canvasScreenScale,
      );
    }

    final selected = _selectedOverlay;
    if (selected != null) {
      final drag = OverlayGeometry.hitTestPreviewPoint(
        local,
        previewW: _previewW,
        previewH: _previewH,
        box: _boxOf(selected),
        editing: false,
        clampRect: _knobClampRect,
        screenScale: _canvasScreenScale,
      );
      if (drag != null) return true;
    }

    return _topmostBodyAt(local) != null;
  }

  /// Single pointer entry point — the editor shell forwards every pointer in
  /// the preview slot here, including taps beside/outside the 9:16 canvas.
  void handlePointerDown(PointerDownEvent event) {
    final local = _toPreviewLocal(event);
    OverlayEventLog.log('PreviewCanvas', 'pointerDown', {
      'local': local,
      'pointer': event.pointer,
      'previewW': _previewW,
      'previewH': _previewH,
      'selectedId': widget.selectedOverlayId,
      'editingId': widget.editingOverlayId,
    });
    if (local == null) return;

    _downPointers[event.pointer] = local;
    if (_downPointers.length >= 2) {
      final overlay = _gestureOverlay ?? _selectedOverlay;
      if (overlay != null && _editingOverlay == null) {
        _beginPinch(overlay);
      } else {
        _cancelForMultiTouch();
      }
      return;
    }

    final editing = _editingOverlay;
    if (editing != null) {
      final insideChrome = OverlayGeometry.chromeContains(
        local,
        previewW: _previewW,
        previewH: _previewH,
        box: _boxOf(editing),
        screenScale: _canvasScreenScale,
      );
      if (insideChrome) return;
      // Another text under the finger: finish editing, then select that text
      // (and let the same press drag it). Otherwise the tap only dismissed.
      final other = _topmostBodyAt(local);
      if (other != null && other.id != editing.id) {
        OverlayEventLog.log('PreviewCanvas', 'dismissEditingSelectOther', {
          'local': local,
          'id': other.id,
        });
        widget.onEditingComplete?.call('select_other_overlay');
        widget.onOverlaySelected?.call(other);
        _grabBody(other, event.pointer, local, editOnRelease: false);
        return;
      }
      OverlayEventLog.log('PreviewCanvas', 'dismissEditing', {'local': local});
      widget.onEditingComplete?.call('preview_outside');
      return;
    }

    if (_activePointer != null) return;

    _suppressEditOnRelease = false;
    _gestureOverlay = null;

    final selected = _selectedOverlay;
    if (selected != null) {
      var drag = OverlayGeometry.hitTestPreviewPoint(
        local,
        previewW: _previewW,
        previewH: _previewH,
        box: _boxOf(selected),
        editing: false,
        clampRect: _knobClampRect,
        screenScale: _canvasScreenScale,
      );
      // Without those knobs their corners are just part of the text.
      if (!widget.canDeleteAndCopy &&
          (drag?.kind == OverlayDragKind.delete ||
              drag?.kind == OverlayDragKind.duplicate)) {
        drag = OverlayDrag.move;
      }
      if (drag != null) {
        OverlayEventLog.log('PreviewCanvas', 'dragStart', {
          'local': local,
          'drag': drag.label,
          'id': selected.id,
        });
        _activePointer = event.pointer;
        _lastLocal = local;
        _pointerMoved = false;
        _pointerTravel = 0;
        _moveLogCounter = 0;
        _gestureOverlay = selected;
        // A body press that never travels is a tap → open the inline editor.
        // Corner presses are resolved from the drag kind on release instead.
        _tapTarget = drag.kind == OverlayDragKind.move ? selected : null;
        _beginDrag(selected, drag, local);
        return;
      }
    }

    // Unselected (or another) text: grab immediately so the press never
    // falls through to video play/pause, and drag works without edit mode.
    final tapped = _topmostBodyAt(local);
    OverlayEventLog.log('PreviewCanvas', 'bodyProbe', {
      'local': local,
      'hit': tapped?.id,
    });
    if (tapped != null) {
      // First tap on another text only selects it (chrome appears); a second
      // tap on the now-selected text opens inline input.
      final alreadySelected = tapped.id == widget.selectedOverlayId;
      if (!alreadySelected) {
        widget.onOverlaySelected?.call(tapped);
      }
      _grabBody(
        tapped,
        event.pointer,
        local,
        editOnRelease: alreadySelected && !tapped.isSticker,
      );
      return;
    }

    // Empty canvas: releasing without travel toggles playback.
    _activePointer = event.pointer;
    _lastLocal = local;
    _pointerMoved = false;
    _pointerTravel = 0;
    _tapTarget = null;
  }

  /// Press on a text body: drag it as it moves; release without travel either
  /// opens inline input ([editOnRelease]) or just keeps it selected.
  void _grabBody(
    TextOverlay overlay,
    int pointer,
    Offset local, {
    required bool editOnRelease,
  }) {
    _activePointer = pointer;
    _lastLocal = local;
    _pointerMoved = false;
    _pointerTravel = 0;
    _moveLogCounter = 0;
    _gestureOverlay = overlay;
    _tapTarget = overlay;
    _suppressEditOnRelease = !editOnRelease;
    OverlayEventLog.log('PreviewCanvas', 'dragStart', {
      'local': local,
      'drag': 'move',
      'id': overlay.id,
    });
    _beginDrag(overlay, OverlayDrag.move, local);
  }

  void handlePointerMove(PointerMoveEvent event) {
    if (_downPointers.containsKey(event.pointer)) {
      final local = _toPreviewLocal(event);
      if (local != null) _downPointers[event.pointer] = local;
    }
    if (_downPointers.length >= 2) {
      if (_activeDrag?.kind == OverlayDragKind.pinch) {
        _updatePinch();
      }
      return;
    }

    if (event.pointer != _activePointer) return;
    _pointerTravel += event.delta.distance;
    if (_pointerTravel > _tapSlop) _pointerMoved = true;
    final overlay = _gestureOverlay ?? _selectedOverlay;
    final drag = _activeDrag;
    if (overlay == null || drag == null) return;
    if (!_dragStartReported &&
        !drag.isTapAction &&
        _pointerTravel > _dragStartSlop) {
      _dragStartReported = true;
      widget.onOverlayDragStarted?.call();
    }
    _onPreviewPointerMoveAt(event, overlay);
  }

  void handlePointerUp(int pointer) {
    _downPointers.remove(pointer);
    if (_downPointers.isNotEmpty) return;

    if (_activeDrag?.kind == OverlayDragKind.pinch) {
      _endPinch();
      return;
    }

    if (pointer != _activePointer) return;
    final target = _tapTarget;
    final drag = _activeDrag;
    final dragged = _gestureOverlay ?? _selectedOverlay;
    final suppressEdit = _suppressEditOnRelease;
    // Capture before [_onPreviewPointerEnd] clears travel counters.
    final travel = _pointerTravel;
    final moved = _pointerMoved || travel > _tapSlop;

    if (drag != null && dragged != null) {
      // Corner buttons commit on release themselves — don't treat jitter as a
      // geometry drag.
      if (!drag.isTapAction) {
        _onPreviewPointerEnd(dragged, pointer);
      } else {
        _activeDrag = null;
      }
    }

    _activePointer = null;
    _tapTarget = null;
    _gestureOverlay = null;
    _suppressEditOnRelease = false;
    _lastLocal = null;
    _pointerMoved = false;
    _pointerTravel = 0;

    if (drag != null && drag.isTapAction && dragged != null) {
      if (travel > _tapActionCancelSlop) {
        OverlayEventLog.log('PreviewCanvas', 'cornerActionCancelled', {
          'id': dragged.id,
          'drag': drag.label,
          'travel': travel,
        });
        return;
      }
      OverlayEventLog.log('PreviewCanvas', 'cornerAction', {
        'id': dragged.id,
        'drag': drag.label,
      });
      switch (drag.kind) {
        case OverlayDragKind.delete:
          widget.onOverlayDeleted?.call(dragged);
        case OverlayDragKind.duplicate:
          widget.onOverlayDuplicated?.call(dragged);
        case OverlayDragKind.edit:
          widget.onOverlayEdit?.call(dragged);
        case OverlayDragKind.move:
        case OverlayDragKind.resize:
        case OverlayDragKind.resizeRotate:
        case OverlayDragKind.pinch:
          break;
      }
      return;
    }

    // A real drag (move / resize) must never open the editor on release.
    if (moved) return;

    if (target == null) {
      // Corner presses also clear the tap target, so check no drag ran.
      if (drag != null) return;
      OverlayEventLog.log('PreviewCanvas', 'tapBackground', {});
      widget.onBackgroundTap?.call();
      return;
    }

    // Text body tap → inline edit (selection was applied on pointer-down).
    // Stickers have no text editor — keep selection only.
    if (!suppressEdit && !target.isSticker) {
      OverlayEventLog.log('PreviewCanvas', 'tapRequestEdit', {'id': target.id});
      widget.onRequestEdit?.call(target);
    } else {
      OverlayEventLog.log('PreviewCanvas', 'tapSelect', {'id': target.id});
      if (target.id != widget.selectedOverlayId) {
        widget.onOverlaySelected?.call(target);
      }
    }
  }

  void handlePointerCancel(int pointer) {
    _downPointers.remove(pointer);
    if (_downPointers.isNotEmpty) return;

    if (_activeDrag?.kind == OverlayDragKind.pinch) {
      _endPinch();
      return;
    }

    if (pointer != _activePointer) return;
    final overlay = _gestureOverlay ?? _selectedOverlay;
    if (overlay != null && _activeDrag != null) {
      _onPreviewPointerEnd(overlay, pointer);
    }
    _activePointer = null;
    _tapTarget = null;
    _gestureOverlay = null;
    _suppressEditOnRelease = false;
    _lastLocal = null;
    _pointerMoved = false;
    _pointerTravel = 0;
  }

  Offset? _toPreviewLocal(PointerEvent event) {
    final box = context.findRenderObject() as RenderBox?;
    if (box == null || !box.hasSize) return null;
    return box.globalToLocal(event.position);
  }

  void _onPreviewPointerMoveAt(PointerMoveEvent event, TextOverlay overlay) {
    if (event.pointer != _activePointer || _activeDrag == null) return;

    // Deltas are measured in preview coordinates, not screen pixels: the editor
    // scales the canvas down with a FittedBox, so raw deltas move too slowly.
    final local = _toPreviewLocal(event);
    final last = _lastLocal;
    if (local == null || last == null) return;
    final delta = local - last;
    _lastLocal = local;
    if (delta == Offset.zero) return;

    _moveLogCounter++;
    if (_moveLogCounter == 1 || _moveLogCounter % 12 == 0) {
      OverlayEventLog.log('PreviewDrag', 'pointerMove', {
        'pointer': event.pointer,
        'delta': delta,
        'drag': _activeDrag!.label,
        'count': _moveLogCounter,
      });
    }

    final drag = _activeDrag!;
    switch (drag.kind) {
      case OverlayDragKind.move:
        _moveBy(overlay, delta);
      case OverlayDragKind.resizeRotate:
        _resizeRotateTo(overlay, local);
      case OverlayDragKind.resize:
        _resizeBy(
          overlay,
          delta: delta,
          fromLeft: drag.fromLeft!,
          fromTop: drag.fromTop!,
        );
      case OverlayDragKind.pinch:
      case OverlayDragKind.delete:
      case OverlayDragKind.duplicate:
      case OverlayDragKind.edit:
        // Pinch is driven by multi-touch; corner buttons fire on release.
        break;
    }
  }

  void _onPreviewPointerEnd(TextOverlay overlay, int pointer) {
    if (pointer != _activePointer) return;
    final moved = _pointerMoved;
    OverlayEventLog.log('PreviewDrag', 'pointerUp', {
      'pointer': pointer,
      'moved': moved,
      'moveCount': _moveLogCounter,
    });
    _commitDrag(overlay, moved);
    if (!moved && _liveBox != null) {
      setState(_clearLiveGeometry);
    }
    _activeDrag = null;
    _activePointer = null;
    _lastLocal = null;
    _pointerMoved = false;
    _pointerTravel = 0;
    _moveLogCounter = 0;
    _resizeStartBox = null;
    _resizeAccumulated = Offset.zero;
    _rotateStartVector = null;
    _pinchStartSpan = null;
    if (_activeGuides.isNotEmpty) {
      setState(() => _activeGuides = {});
    }
  }

  @override
  Widget build(BuildContext context) {
    final visible = _visibleOverlays;

    return OverflowHitBox(
      child: AspectRatio(
        aspectRatio: widget.canvasAspectRatio,
        child: LayoutBuilder(
          builder: (context, constraints) {
            _previewW = constraints.maxWidth;
            _previewH = constraints.maxHeight;

            return OverflowHitStack(
              key: _canvasKey,
              clipBehavior: Clip.none,
              fit: StackFit.expand,
              children: [
                if (widget.videoChild case final videoChild?)
                  IgnorePointer(
                    child: BeatMotion(
                      hits: beatHitsIn(widget.overlays),
                      position: widget.position,
                      child: _VideoCanvasBackground(
                        videoAspectRatio: widget.videoAspectRatio,
                        videoChild: videoChild,
                        rotation: _clipRotation,
                      ),
                    ),
                  ),
                for (final overlay in _visibleEffects)
                  if (overlay.effect case final effect?)
                    VideoEffectView(
                      key: ValueKey(overlay.id),
                      effect: effect,
                      elapsed: widget.position - overlay.start,
                    ),
                ...visible.map(
                  (overlay) => _DraggableOverlayLabel(
                    key: ValueKey(overlay.id),
                    overlay: overlay,
                    box: _boxOf(overlay),
                    playhead: widget.position,
                    isPlaying: widget.isPlaying,
                    previewWidth: _previewW,
                    previewHeight: _previewH,
                    knobClampRect: _knobClampRect,
                    canvasScreenScale: _canvasScreenScale,
                    selected: overlay.id == widget.selectedOverlayId,
                    editing:
                        overlay.id == widget.editingOverlayId &&
                        !overlay.isSticker,
                    selectAllOnEdit:
                        widget.selectAllOnEdit &&
                        overlay.id == widget.editingOverlayId,
                    textHint: widget.textHint,
                    projectDir: widget.projectDir,
                    canDeleteAndCopy: widget.canDeleteAndCopy,
                    onTextChanged: (text) =>
                        widget.onOverlayTextChanged?.call(overlay, text),
                    onEditingComplete: widget.onEditingComplete,
                  ),
                ),
                if (_activeGuides.isNotEmpty)
                  Positioned.fill(
                    child: IgnorePointer(
                      child: CustomPaint(
                        painter: OverlayGuidePainter(
                          guides: _activeGuides,
                          previewW: _previewW,
                          previewH: _previewH,
                        ),
                      ),
                    ),
                  ),
              ],
            );
          },
        ),
      ),
    );
  }
}

class _DraggableOverlayLabel extends StatefulWidget {
  const _DraggableOverlayLabel({
    super.key,
    required this.overlay,
    required this.box,
    required this.playhead,
    required this.isPlaying,
    required this.previewWidth,
    required this.previewHeight,
    required this.knobClampRect,
    required this.canvasScreenScale,
    required this.selected,
    required this.editing,
    required this.onTextChanged,
    this.selectAllOnEdit = false,
    this.onEditingComplete,
    this.textHint,
    this.projectDir,
    required this.canDeleteAndCopy,
  });

  final bool canDeleteAndCopy;
  final TextOverlay overlay;

  /// Size, font and offset already resolved into canvas pixels.
  final OverlayBox box;
  final Duration playhead;
  final bool isPlaying;
  final double previewWidth;
  final double previewHeight;
  final Rect knobClampRect;

  /// FittedBox scale so corner knobs keep a fixed on-screen size.
  final double canvasScreenScale;
  final bool selected;
  final bool editing;
  final bool selectAllOnEdit;
  final String? textHint;
  final String? projectDir;
  final ValueChanged<String> onTextChanged;
  final void Function(String source)? onEditingComplete;

  @override
  State<_DraggableOverlayLabel> createState() => _DraggableOverlayLabelState();
}

class _DraggableOverlayLabelState extends State<_DraggableOverlayLabel> {
  late final TextEditingController _controller;
  late final FocusNode _focusNode;

  /// Per-bubble editors for composition packs (Chat Message). Indexed by line.
  final List<FocusNode> _lineFocusNodes = [];

  /// Wraps the inline [TextField] so caret drags can reach its editable.
  final GlobalKey _fieldKey = GlobalKey();

  /// On-screen pixels per layout pixel. The editor shrinks the video-sized
  /// canvas with a FittedBox, so a 2px caret would draw well under 1px.
  double _screenScale = 1;

  static const _caretDragSlop = 6.0;

  double get _cursorWidth =>
      (OutlinedCaret.screenWidth / _screenScale).clamp(2.0, 20.0);

  int? _caretPointer;
  Offset? _caretDownGlobal;
  bool _caretDragging = false;
  int _focusedLine = 0;

  FocusNode _lineFocusNode(int index) {
    while (_lineFocusNodes.length <= index) {
      _lineFocusNodes.add(
        FocusNode(debugLabel: 'compLine${_lineFocusNodes.length}'),
      );
    }
    return _lineFocusNodes[index];
  }

  void _disposeExtraLineFocus(int keepCount) {
    while (_lineFocusNodes.length > keepCount) {
      _lineFocusNodes.removeLast().dispose();
    }
  }

  List<String> _compositionLines() {
    final raw = _controller.text.replaceAll('\r\n', '\n');
    final lines = raw.split('\n');
    return lines.isEmpty ? [''] : lines;
  }

  void _commitCompositionLines(List<String> lines, {int? focusLine}) {
    final next = lines.isEmpty ? '' : lines.join('\n');
    if (next != _controller.text) {
      _controller.value = TextEditingValue(
        text: next,
        selection: TextSelection.collapsed(offset: next.length),
      );
      widget.onTextChanged(next);
    }
    if (focusLine != null) {
      _focusedLine = focusLine;
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (!mounted) return;
        _lineFocusNode(focusLine).requestFocus();
      });
    }
  }

  Widget _compositionLineField({
    required int index,
    required TextCompositionSlotFrame frame,
    required String text,
  }) {
    final caretShift = (_cursorWidth + 1) / 2;
    final focus = _lineFocusNode(index);
    return Positioned(
      left: frame.textOrigin.dx + caretShift,
      top: frame.textOrigin.dy,
      width: frame.textWidth + _cursorWidth + 1,
      height: math.max(frame.textHeight, frame.fontSize * 1.2),
      child: MediaQuery.withNoTextScaling(
        child: _CompositionBubbleField(
          key: ValueKey('comp-line-$index'),
          fieldKey: index == _focusedLine ? _fieldKey : null,
          text: text,
          focusNode: focus,
          autofocus: widget.editing && index == _focusedLine,
          fontSize: frame.fontSize,
          cursorWidth: _cursorWidth,
          cursorHeight: frame.fontSize * 1.1,
          screenScale: _screenScale,
          onFocused: () => _focusedLine = index,
          onChanged: (value) {
            final lines = _compositionLines();
            while (lines.length <= index) {
              lines.add('');
            }
            lines[index] = value;
            _commitCompositionLines(lines);
          },
          onEnter: () {
            final lines = _compositionLines();
            while (lines.length <= index) {
              lines.add('');
            }
            lines.insert(index + 1, '');
            _commitCompositionLines(lines, focusLine: index + 1);
          },
          onEmptyBackspace: index == 0
              ? null
              : () {
                  final lines = _compositionLines();
                  if (index >= lines.length) return;
                  lines.removeAt(index);
                  _commitCompositionLines(
                    lines.isEmpty ? [''] : lines,
                    focusLine: index - 1,
                  );
                },
          onCaretPointerDown: _onCaretPointerDown,
          onCaretPointerMove: _onCaretPointerMove,
          onCaretPointerEnd: _onCaretPointerEnd,
        ),
      ),
    );
  }

  EditableTextState? _editableState() =>
      findEditableText(_fieldKey.currentContext);

  void _syncScreenScale() {
    final box = context.findRenderObject();
    if (box is! RenderBox || !box.attached) return;
    // Measure with two mapped points: Matrix4.getMaxScaleOnAxis also counts
    // the untouched Z axis (1.0), so it never reports a FittedBox shrink.
    final scale =
        (box.localToGlobal(const Offset(100, 0)) -
                box.localToGlobal(Offset.zero))
            .distance /
        100;
    if (scale > 0 && (scale - _screenScale).abs() > 0.01) {
      setState(() => _screenScale = scale);
    }
  }

  // Drag anywhere in the text to move the caret. iOS ignores touch drags on
  // a field (only long-press moves it, then pops the Select All / Scan Text
  // menu on release); this gives both platforms a direct caret drag.
  void _onCaretPointerDown(PointerDownEvent e) {
    if (_caretPointer != null) return;
    _caretPointer = e.pointer;
    _caretDownGlobal = e.position;
    _caretDragging = false;
  }

  void _onCaretPointerMove(PointerMoveEvent e) {
    if (e.pointer != _caretPointer) return;
    final start = _caretDownGlobal;
    if (start == null) return;
    if (!_caretDragging) {
      if ((e.position - start).distance < _caretDragSlop) return;
      _caretDragging = true;
      _log('caretDragStart');
    }
    final editable = _editableState();
    if (editable == null) return;
    editable.renderEditable.selectPositionAt(
      from: e.position,
      cause: SelectionChangedCause.drag,
    );
    editable.hideToolbar(false);
  }

  void _onCaretPointerEnd(PointerEvent e) {
    if (e.pointer != _caretPointer) return;
    final dragged = _caretDragging;
    _caretPointer = null;
    _caretDownGlobal = null;
    _caretDragging = false;
    if (!dragged) return;
    _log('caretDragEnd', {'offset': _controller.selection.baseOffset});
    // A drag that also tripped iOS's long-press shows its menu on release.
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted) return;
      _editableState()?.hideToolbar(false);
    });
  }

  static const _logTag = 'OverlayLabel';

  String get _overlayIdShort => widget.overlay.id.length <= 8
      ? widget.overlay.id
      : widget.overlay.id.substring(0, 8);

  void _log(String event, [Map<String, Object?>? data]) {
    OverlayEventLog.log(_logTag, event, {
      'id': _overlayIdShort,
      'selected': widget.selected,
      'editing': widget.editing,
      'focus': _focusNode.hasFocus,
      ...?data,
    });
  }

  @override
  void initState() {
    super.initState();
    _controller = TextEditingController(text: widget.overlay.text);
    _focusNode = FocusNode();
    _focusNode.addListener(_onFocusChangedForRebuild);
    if (widget.editing) {
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (mounted) _focusNode.requestFocus();
      });
    }
  }

  void _onFocusChangedForRebuild() {
    _log('focusChanged', {'hasFocus': _focusNode.hasFocus});
  }

  @override
  void didUpdateWidget(covariant _DraggableOverlayLabel oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.editing && !widget.editing) {
      _log('editingEnded');
    }
    if (!oldWidget.editing && widget.editing) {
      _log('editingStarted');
    }
    if (!widget.editing && _controller.text != widget.overlay.text) {
      _controller.text = widget.overlay.text;
    }
    if (widget.editing && !oldWidget.editing) {
      _controller.text = widget.overlay.text;
      final lines = _compositionLines();
      _focusedLine = math.max(0, lines.length - 1);
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (!mounted) return;
        final pack = TextTemplatePackService.instance
            .itemById(widget.overlay.packItemId)
            ?.composition;
        if (pack != null) {
          _lineFocusNode(_focusedLine).requestFocus();
          return;
        }
        _focusNode.requestFocus();
        final text = _controller.text;
        if (widget.selectAllOnEdit && text.isNotEmpty) {
          _controller.selection = TextSelection(
            baseOffset: 0,
            extentOffset: text.length,
          );
        } else {
          _controller.selection = TextSelection.collapsed(offset: text.length);
        }
      });
    } else if (widget.editing &&
        (oldWidget.overlay.style != widget.overlay.style ||
            oldWidget.overlay.color != widget.overlay.color ||
            oldWidget.overlay.fontFamily != widget.overlay.fontFamily ||
            oldWidget.overlay.fontSize != widget.overlay.fontSize ||
            oldWidget.overlay.textAlign != widget.overlay.textAlign)) {
      // Style chrome can briefly drop focus on iOS — restore only if lost.
      // Do not call TextInput.show while the keyboard is already up (toggles off).
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (!mounted || !widget.editing) return;
        final pack = TextTemplatePackService.instance
            .itemById(widget.overlay.packItemId)
            ?.composition;
        if (pack != null) {
          final node = _lineFocusNode(_focusedLine);
          if (!node.hasFocus) node.requestFocus();
          return;
        }
        if (!_focusNode.hasFocus) _focusNode.requestFocus();
      });
    }
  }

  @override
  void dispose() {
    _focusNode.removeListener(_onFocusChangedForRebuild);
    _controller.dispose();
    _focusNode.dispose();
    for (final node in _lineFocusNodes) {
      node.dispose();
    }
    _lineFocusNodes.clear();
    super.dispose();
  }

  TextStyle get _fillStyle {
    final template = resolveOverlayTemplate(widget.overlay);
    return overlayTextFillStyle(
      color: widget.overlay.color,
      fontSize: widget.box.fontSize,
      style: overlayEffectiveBasicStyle(widget.overlay),
      fontFamily: widget.overlay.fontFamily,
      template: template,
    ).copyWith(
      color: template.resolveFill(widget.overlay.color),
      fontWeight: FontWeight.w700,
    );
  }

  Widget _buildStickerBody() {
    final relative = widget.overlay.stickerLocalPath;
    final root = widget.projectDir;
    if (relative == null || relative.isEmpty || root == null || root.isEmpty) {
      return const ColoredBox(
        color: Color(0x33FFFFFF),
        child: Center(child: Icon(Icons.sticky_note_2_outlined)),
      );
    }
    final file = File(p.join(root, relative));
    if (!file.existsSync()) {
      return const ColoredBox(
        color: Color(0x33FFFFFF),
        child: Center(child: Icon(Icons.broken_image_outlined)),
      );
    }
    // Fill the chrome box — box size is the sticker bound (not text-fitted).
    return Image.file(
      file,
      fit: BoxFit.fill,
      gaplessPlayback: true,
      filterQuality: FilterQuality.medium,
      errorBuilder: (_, _, _) =>
          const Center(child: Icon(Icons.broken_image_outlined)),
    );
  }

  Widget _buildBody() {
    if (widget.overlay.isSticker) {
      return _buildStickerBody();
    }
    final template = resolveOverlayTemplate(widget.overlay);
    final anim = fitScrollToFrame(
      resolveOverlayAnimation(widget.overlay),
      overlay: widget.overlay,
      box: widget.box,
      frameWidth: widget.previewWidth,
      frameHeight: widget.previewHeight,
    );
    final entranceProgress = entranceProgressAt(
      overlay: widget.overlay,
      position: widget.playhead,
      animation: anim,
    );
    // Dashboard always samples the playhead. In the editor:
    // - playing / crawl → live sample
    // - scrubbing mid-entrance (0 < t < 1) → live sample
    // - paused at start/end → finished look so overlays stay readable
    // - text editing → finished look
    final liveEntrance =
        !anim.isNone &&
        !widget.editing &&
        (anim.isContinuous ||
            widget.isPlaying ||
            (entranceProgress > 0 && entranceProgress < 1));
    final entrance = liveEntrance
        ? evaluateTextEntrance(
            animationId: anim.id,
            animation: anim,
            text: widget.overlay.text.isEmpty
                ? (widget.textHint ?? '')
                : widget.overlay.text,
            progress: entranceProgress,
            fontSize: widget.box.fontSize,
            slotCount: () {
              final composition = TextTemplatePackService.instance
                  .itemById(widget.overlay.packItemId)
                  ?.composition;
              if (composition == null) return null;
              final body = widget.overlay.text.isEmpty
                  ? (widget.textHint ?? '')
                  : widget.overlay.text;
              return composition.paintedSlotCount(body);
            }(),
          )
        : TextEntranceState.fullyVisible;

    // Text FX templates: same frame as export. Paused on the title's first
    // or last frame (or editing) shows the settled look so it stays readable.
    final fx = resolveOverlayFx(widget.overlay);
    final fxFrame = fx == null
        ? null
        : () {
            final spanMs =
                (widget.overlay.end - widget.overlay.start).inMilliseconds;
            final elapsedMs =
                (widget.playhead - widget.overlay.start).inMilliseconds;
            final rest =
                widget.editing ||
                (!widget.isPlaying && (elapsedMs <= 0 || elapsedMs >= spanMs));
            return evaluateTextFx(
              fx: fx,
              text: widget.overlay.text.isEmpty
                  ? (widget.textHint ?? '')
                  : widget.overlay.text,
              elapsedMs: elapsedMs,
              spanMs: spanMs,
              fontSize: widget.box.fontSize,
              rest: rest,
            );
          }();

    // Layout width = box minus pads so wrap matches fitOverlayBoxToText.
    final padH = overlayTextPadH(
      fontSize: widget.box.fontSize,
      template: template,
    );
    final contentMaxWidth = (widget.box.width - padH * 2).clamp(
      1.0,
      widget.box.width,
    );

    final packComposition = overlayComposition(widget.overlay);

    // Staged rise paints below the settled glyph box — pin top so ease-out
    // isn't vertically recentered (and clipped) each frame.
    final previewAlign =
        liveEntrance &&
            anim.id == TextEntranceIds.staged &&
            packComposition != null
        ? Alignment.topCenter
        : Alignment.center;

    double layoutMaxWidth(String displayText) {
      if (packComposition != null) {
        return measureTextCompositionSize(
          composition: packComposition,
          text: displayText.isEmpty ? ' ' : displayText,
          fontSize: widget.box.fontSize,
          maxWidth: maxOverlayBoxWidth,
          fallbackStyle: template,
          fontFamily: widget.overlay.fontFamily,
        ).width.clamp(1.0, maxOverlayBoxWidth);
      }
      // Shared with export ([overlayPaintMaxWidth]): long single lines overflow
      // and clip at the frame — they must not soft-wrap into the video.
      return overlayPaintMaxWidth(
        text: displayText,
        style: _fillStyle,
        contentMaxWidth: contentMaxWidth,
        textAlign: widget.overlay.textAlign,
        fallbackFontSize: widget.box.fontSize,
      );
    }

    Widget wrapPreview(Widget child) {
      return MediaQuery.withNoTextScaling(
        child: Align(
          alignment: previewAlign,
          child: OverflowBox(
            alignment: previewAlign,
            maxWidth: double.infinity,
            maxHeight: double.infinity,
            child: child,
          ),
        ),
      );
    }

    if (widget.editing) {
      final live = _controller.text;
      // Once the keyboard is up, hide the "tap to enter text" placeholder —
      // show only real typed characters (empty → caret only).
      final displayText = live;
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (mounted) _syncScreenScale();
      });

      // Chat Message etc.: each bubble has its own x (dx / align). One centered
      // multiline field cannot match odd (blue/start) and even (grey/dx) rows —
      // place a transparent field on every bubble frame instead.
      if (packComposition != null) {
        final measureText = live.isEmpty ? (widget.textHint ?? ' ') : live;
        final frames = layoutTextCompositionFrames(
          composition: packComposition,
          text: measureText,
          fontSize: widget.box.fontSize,
          maxWidth: maxOverlayBoxWidth,
          fallbackStyle: template,
          fontFamily: widget.overlay.fontFamily,
        );
        final size = measureTextCompositionSize(
          composition: packComposition,
          text: measureText,
          fontSize: widget.box.fontSize,
          maxWidth: maxOverlayBoxWidth,
          fallbackStyle: template,
          fontFamily: widget.overlay.fontFamily,
        );
        final painted = IgnorePointer(
          child: OverlayTextDisplay(
            text: displayText,
            color: widget.overlay.color,
            fontSize: widget.box.fontSize,
            maxWidth: size.width.clamp(1.0, maxOverlayBoxWidth),
            template: template,
            fontFamily: widget.overlay.fontFamily,
            textAlign: widget.overlay.textAlign,
            hintColor: null,
            entrance: TextEntranceState.fullyVisible,
            composition: packComposition,
          ),
        );
        final lines = live.replaceAll('\r\n', '\n').split('\n');
        final lineCount = math.max(frames.length, math.max(1, lines.length));
        _disposeExtraLineFocus(lineCount);
        final stack = SizedBox(
          width: size.width,
          height: size.height,
          child: Stack(
            clipBehavior: Clip.none,
            children: [
              painted,
              for (var i = 0; i < frames.length; i++)
                _compositionLineField(
                  index: i,
                  frame: frames[i],
                  text: i < lines.length ? lines[i] : '',
                ),
            ],
          ),
        );
        final packId = widget.overlay.packItemId;
        if (packId == null) return wrapPreview(stack);
        return wrapPreview(
          Stack(
            alignment: Alignment.center,
            clipBehavior: Clip.none,
            children: [
              IgnorePointer(
                child: PackLottieDecoration(
                  packItemId: packId,
                  width: widget.box.width * 1.15,
                  height: widget.box.height * 1.4,
                ),
              ),
              stack,
            ],
          ),
        );
      }

      // Multi-slot packs paint smaller than overlay.fontSize — size the hidden
      // field + caret to the dominant slot so the cursor is not box-tall.
      final editMetrics = _editMetricsForComposition(
        packComposition,
        widget.box.fontSize,
      );
      final editFontSize = editMetrics.fontSize;
      // Non-composition: same leading as paint (null = font metrics).
      // Composition: slot metrics size the caret / per-bubble fields.
      final editLineHeight = packComposition == null
          ? _fillStyle.height
          : editMetrics.lineHeight;
      final editStyle = _fillStyle.copyWith(
        fontSize: editFontSize,
        color: Colors.transparent,
        shadows: const [],
        letterSpacing: _fillStyle.letterSpacing ?? 0,
        wordSpacing: _fillStyle.wordSpacing ?? 0,
        height: editLineHeight,
      );
      final maxW = layoutMaxWidth(
        live.isEmpty ? (widget.textHint ?? '') : live,
      );
      final painted = IgnorePointer(
        child: OverlayTextDisplay(
          text: displayText,
          color: widget.overlay.color,
          fontSize: widget.box.fontSize,
          maxWidth: maxW,
          template: template,
          fontFamily: widget.overlay.fontFamily,
          textAlign: widget.overlay.textAlign,
          hintColor: null,
          entrance: TextEntranceState.fullyVisible,
          composition: packComposition,
        ),
      );
      // Glyph-tall caret (not chrome / full stack height).
      final caretHeight = math.min(widget.box.height, editFontSize * 1.35);
      final field = MediaQuery.withNoTextScaling(
        child: OutlinedCaret(
          width: _cursorWidth,
          child: TextField(
            key: _fieldKey,
            controller: _controller,
            focusNode: _focusNode,
            autofocus: true,
            maxLines: null,
            textAlign: widget.overlay.textAlign,
            // TextField merges the theme's bodyLarge into this style, and M3
            // bodyLarge carries letterSpacing 0.5. Pin spacing to the painted
            // style or the hidden field runs wider than the visible text and
            // taps / caret land on the wrong letter.
            style: editStyle,
            cursorColor: OutlinedCaret.color,
            cursorWidth: _cursorWidth,
            cursorHeight: caretHeight,
            cursorRadius: Radius.circular((1.5 / _screenScale).clamp(1.0, 8.0)),
            cursorOpacityAnimates: false,
            strutStyle: editLineHeight == null
                ? StrutStyle(
                    fontSize: editFontSize,
                    fontWeight: editStyle.fontWeight,
                    forceStrutHeight: false,
                  )
                : StrutStyle(
                    fontSize: editFontSize,
                    height: editLineHeight,
                    fontWeight: editStyle.fontWeight,
                    forceStrutHeight: true,
                    leadingDistribution: TextLeadingDistribution.even,
                  ),
            onTapOutside: (_) {},
            decoration: const InputDecoration(
              isDense: true,
              border: InputBorder.none,
              contentPadding: EdgeInsets.zero,
              isCollapsed: true,
            ),
            onChanged: widget.onTextChanged,
            onEditingComplete: () =>
                widget.onEditingComplete?.call('textfield_done'),
            onSubmitted: (_) =>
                widget.onEditingComplete?.call('textfield_submit'),
          ),
        ),
      );
      // Field height follows glyphs; composition paint is sized tightly so
      // centering inside the chrome pad does not leave hollow strips.
      final stack = Stack(
        alignment: Alignment.center,
        clipBehavior: Clip.none,
        children: [
          painted,
          // EditableText lays text out in (width - caret margin), where the
          // margin is cursorWidth + 1. Without the extra room the hidden
          // field wrapped ("hello" / "world") while the painted copy stayed
          // on one line, so taps and caret drags landed on the wrong letter.
          // Widen by the margin and shift right by half so the field's text
          // sits exactly on the painted text.
          Transform.translate(
            offset: Offset((_cursorWidth + 1) / 2, 0),
            child: SizedBox(
              width: maxW + _cursorWidth + 1,
              child: Listener(
                onPointerDown: _onCaretPointerDown,
                onPointerMove: _onCaretPointerMove,
                onPointerUp: _onCaretPointerEnd,
                onPointerCancel: _onCaretPointerEnd,
                child: field,
              ),
            ),
          ),
        ],
      );
      return wrapPreview(stack);
    }

    final isHint = widget.overlay.text.isEmpty;
    final displayText = isHint ? (widget.textHint ?? '') : widget.overlay.text;
    final maxW = layoutMaxWidth(displayText);
    final text = OverlayTextDisplay(
      text: displayText,
      color: widget.overlay.color,
      fontSize: widget.box.fontSize,
      maxWidth: maxW,
      template: template,
      fontFamily: widget.overlay.fontFamily,
      textAlign: widget.overlay.textAlign,
      // Hint uses the full text style (opaque, with outline/shadow) so it
      // stays readable on bright video.
      hintColor: null,
      entrance: entrance,
      // CapCut multi-slot packs (Chat Message, etc.) — same path as export.
      composition: packComposition,
      fx: fxFrame,
    );

    final packId = widget.overlay.packItemId;
    final body = packId == null
        ? text
        : Stack(
            alignment: Alignment.center,
            clipBehavior: Clip.none,
            children: [
              PackLottieDecoration(
                packItemId: packId,
                width: widget.box.width * 1.15,
                height: widget.box.height * 1.15,
              ),
              text,
            ],
          );

    return wrapPreview(body);
  }

  Widget _buildMoveGrip() {
    return DecoratedBox(
      decoration: const BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.all(Radius.circular(3)),
        boxShadow: [BoxShadow(blurRadius: 3, color: Colors.black54)],
      ),
      child: const SizedBox(width: 28, height: 6),
    );
  }

  static const _iconGlyphFactor = 28.0 / 50.0;

  double get _knobCanvasSize =>
      OverlayGeometry.knobSizeForScale(widget.canvasScreenScale);

  double get _iconGlyphSize => _knobCanvasSize * _iconGlyphFactor;

  Widget _buildIconKnob(IconData icon) {
    final size = _knobCanvasSize;
    return Container(
      width: size,
      height: size,
      decoration: BoxDecoration(
        color: Colors.white,
        shape: BoxShape.circle,
        boxShadow: const [
          BoxShadow(blurRadius: 6, offset: Offset(0, 1), color: Colors.black54),
        ],
      ),
      child: Center(
        child: Icon(icon, size: _iconGlyphSize, color: AppTheme.background),
      ),
    );
  }

  /// Centres [child] on a chrome-local knob anchor from
  /// [OverlayGeometry.resolveChromeCorners].
  Widget _knobAt(Offset chromeLocal, Widget child) {
    final size = _knobCanvasSize;
    return Positioned(
      left: chromeLocal.dx - size / 2,
      top: chromeLocal.dy - size / 2,
      width: size,
      height: size,
      child: child,
    );
  }

  @override
  Widget build(BuildContext context) {
    final showChrome = widget.selected || widget.editing;
    final screenScale = widget.canvasScreenScale;

    final topLeft = OverlayGeometry.chromeTopLeft(
      previewW: widget.previewWidth,
      previewH: widget.previewHeight,
      box: widget.box,
      screenScale: screenScale,
    );

    final boxW = widget.box.width;
    final boxH = widget.box.height;
    final corners = OverlayGeometry.resolveChromeCorners(
      previewW: widget.previewWidth,
      previewH: widget.previewHeight,
      box: widget.box,
      clampRect: widget.knobClampRect,
      screenScale: screenScale,
    );
    final pad = OverlayGeometry.handlePadForScale(screenScale);

    Widget chrome = SizedBox(
      width: boxW + pad * 2,
      height: boxH + pad * 2,
      child: Stack(
        clipBehavior: Clip.none,
        children: [
          Positioned(
            left: pad,
            top: pad,
            child: DecoratedBox(
              decoration: showChrome
                  ? BoxDecoration(
                      border: Border.all(color: AppTheme.accent, width: 2),
                      borderRadius: BorderRadius.circular(8),
                    )
                  : const BoxDecoration(),
              child: SizedBox(width: boxW, height: boxH, child: _buildBody()),
            ),
          ),
          if (showChrome && !widget.editing) ...[
            Positioned(
              left: pad + boxW / 2 - 14,
              top: pad + boxH + OverlayGeometry.gripOutset - 3,
              child: IgnorePointer(child: _buildMoveGrip()),
            ),
            if (widget.canDeleteAndCopy)
              _knobAt(corners.delete, _buildIconKnob(Icons.close_rounded)),
            _knobAt(corners.edit, _buildIconKnob(Icons.edit_rounded)),
            if (widget.canDeleteAndCopy)
              _knobAt(
                corners.duplicate,
                _buildIconKnob(Icons.copy_all_rounded),
              ),
            _knobAt(
              corners.resizeRotate,
              _buildIconKnob(Icons.open_in_full_rounded),
            ),
          ],
        ],
      ),
    );

    if (widget.box.rotation != 0) {
      chrome = Transform.rotate(angle: widget.box.rotation, child: chrome);
    }

    if (widget.editing) {
      chrome = TapRegion(
        groupId: kBasicTextEditTapGroup,
        onTapOutside: (_) {
          if (BasicTextEditDismissGuard.isArmed) {
            _log('tapOutsideIgnored', {'source': 'toolbar_guard'});
            return;
          }
          _log('tapOutsideDismiss', {'source': 'tap_region'});
          widget.onEditingComplete?.call('tap_region');
        },
        child: chrome,
      );
    }

    // Only the text field takes pointers; selection, move and resize are hit
    // tested in preview coordinates by [VideoPreviewWithOverlaysState].
    return Positioned(
      left: topLeft.dx,
      top: topLeft.dy,
      child: IgnorePointer(ignoring: !widget.editing, child: chrome),
    );
  }
}

class _VideoCanvasBackground extends StatelessWidget {
  const _VideoCanvasBackground({
    required this.videoAspectRatio,
    required this.videoChild,
    required this.rotation,
  });

  final double videoAspectRatio;
  final Widget videoChild;
  final double rotation;

  @override
  Widget build(BuildContext context) {
    Widget video = FittedBox(
      fit: BoxFit.contain,
      clipBehavior: Clip.hardEdge,
      child: SizedBox(
        width: videoAspectRatio * 1000,
        height: 1000,
        child: videoChild,
      ),
    );

    if (rotation != 0) {
      video = Transform.rotate(angle: rotation, child: video);
    }

    // Square and unframed: the preview shows exactly what gets exported.
    return ClipRect(
      child: ColoredBox(color: Colors.black, child: video),
    );
  }
}

/// Transparent single-line editor pinned to one composition bubble.
class _CompositionBubbleField extends StatefulWidget {
  const _CompositionBubbleField({
    super.key,
    this.fieldKey,
    required this.text,
    required this.focusNode,
    required this.autofocus,
    required this.fontSize,
    required this.cursorWidth,
    required this.cursorHeight,
    required this.screenScale,
    required this.onChanged,
    required this.onEnter,
    required this.onFocused,
    required this.onCaretPointerDown,
    required this.onCaretPointerMove,
    required this.onCaretPointerEnd,
    this.onEmptyBackspace,
  });

  final Key? fieldKey;
  final String text;
  final FocusNode focusNode;
  final bool autofocus;
  final double fontSize;
  final double cursorWidth;
  final double cursorHeight;
  final double screenScale;
  final ValueChanged<String> onChanged;
  final VoidCallback onEnter;
  final VoidCallback onFocused;
  final VoidCallback? onEmptyBackspace;
  final ValueChanged<PointerDownEvent> onCaretPointerDown;
  final ValueChanged<PointerMoveEvent> onCaretPointerMove;
  final ValueChanged<PointerEvent> onCaretPointerEnd;

  @override
  State<_CompositionBubbleField> createState() =>
      _CompositionBubbleFieldState();
}

class _CompositionBubbleFieldState extends State<_CompositionBubbleField> {
  late final TextEditingController _controller;
  var _syncing = false;

  @override
  void initState() {
    super.initState();
    _controller = TextEditingController(text: widget.text);
    widget.focusNode.addListener(_onFocus);
    if (widget.autofocus) {
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (mounted) widget.focusNode.requestFocus();
      });
    }
  }

  void _onFocus() {
    if (widget.focusNode.hasFocus) widget.onFocused();
  }

  @override
  void didUpdateWidget(covariant _CompositionBubbleField oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.focusNode != widget.focusNode) {
      oldWidget.focusNode.removeListener(_onFocus);
      widget.focusNode.addListener(_onFocus);
    }
    if (!_syncing &&
        widget.text != _controller.text &&
        !widget.focusNode.hasFocus) {
      _controller.value = TextEditingValue(
        text: widget.text,
        selection: TextSelection.collapsed(offset: widget.text.length),
      );
    }
  }

  @override
  void dispose() {
    widget.focusNode.removeListener(_onFocus);
    _controller.dispose();
    super.dispose();
  }

  KeyEventResult _onKey(FocusNode node, KeyEvent event) {
    if (event is! KeyDownEvent) return KeyEventResult.ignored;
    if (event.logicalKey == LogicalKeyboardKey.enter ||
        event.logicalKey == LogicalKeyboardKey.numpadEnter) {
      widget.onEnter();
      return KeyEventResult.handled;
    }
    if (event.logicalKey == LogicalKeyboardKey.backspace &&
        _controller.text.isEmpty &&
        widget.onEmptyBackspace != null) {
      widget.onEmptyBackspace!();
      return KeyEventResult.handled;
    }
    return KeyEventResult.ignored;
  }

  @override
  Widget build(BuildContext context) {
    final style = TextStyle(
      inherit: false,
      fontSize: widget.fontSize,
      height: 1.05,
      fontWeight: FontWeight.w500,
      textBaseline: TextBaseline.alphabetic,
      color: const Color(0x00000000),
      letterSpacing: 0,
      wordSpacing: 0,
    );
    return Listener(
      onPointerDown: widget.onCaretPointerDown,
      onPointerMove: widget.onCaretPointerMove,
      onPointerUp: widget.onCaretPointerEnd,
      onPointerCancel: widget.onCaretPointerEnd,
      child: Focus(
        onKeyEvent: _onKey,
        child: OutlinedCaret(
          width: widget.cursorWidth,
          child: TextField(
            key: widget.fieldKey,
            controller: _controller,
            focusNode: widget.focusNode,
            autofocus: widget.autofocus,
            maxLines: 1,
            textAlign: TextAlign.left,
            style: style,
            cursorColor: OutlinedCaret.color,
            cursorWidth: widget.cursorWidth,
            cursorHeight: widget.cursorHeight,
            cursorRadius: Radius.circular(
              (1.5 / widget.screenScale).clamp(1.0, 8.0),
            ),
            cursorOpacityAnimates: false,
            strutStyle: StrutStyle(
              fontSize: widget.fontSize,
              height: 1.05,
              fontWeight: FontWeight.w500,
              forceStrutHeight: true,
            ),
            onTapOutside: (_) {},
            decoration: const InputDecoration(
              isDense: true,
              border: InputBorder.none,
              contentPadding: EdgeInsets.zero,
              isCollapsed: true,
            ),
            onChanged: (value) {
              _syncing = true;
              widget.onChanged(value);
              _syncing = false;
            },
            textInputAction: TextInputAction.next,
            onSubmitted: (_) => widget.onEnter(),
          ),
        ),
      ),
    );
  }
}

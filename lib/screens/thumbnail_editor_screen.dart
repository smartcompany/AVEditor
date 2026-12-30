import 'dart:async';
import 'dart:io';
import 'dart:math' as math;
import 'dart:ui' as ui;

import 'package:aveditor/l10n/l10n_extensions.dart';
import 'package:aveditor/models/clip_segment.dart';
import 'package:aveditor/models/media_asset.dart';
import 'package:aveditor/models/text_overlay.dart';
import 'package:aveditor/models/thumbnail_draft.dart';
import 'package:aveditor/models/video_project.dart';
import 'package:aveditor/services/overlay_raster_service.dart';
import 'package:aveditor/services/photo_tool_service.dart';
import 'package:aveditor/services/video_filmstrip_cache.dart';
import 'package:aveditor/services/video_frame_grab.dart';
import 'package:aveditor/services/video_probe_service.dart';
import 'package:aveditor/theme/app_theme.dart';
import 'package:aveditor/utils/logged_snackbar.dart';
import 'package:aveditor/utils/photo_filters.dart';
import 'package:aveditor/widgets/basic_text_edit_toolbar.dart';
import 'package:aveditor/widgets/overlay_fonts.dart';
import 'package:aveditor/widgets/overlay_text_layout.dart';
import 'package:aveditor/widgets/video_preview.dart';
import 'package:flutter/foundation.dart';
import 'package:aveditor/services/analytics_service.dart';
import 'package:flutter/material.dart';

/// Makes a thumbnail from a moment of the video or the user's own picture,
/// with texts on it. Pops with a [ThumbnailResult].
class ThumbnailEditorScreen extends StatefulWidget {
  const ThumbnailEditorScreen({
    super.key,
    required this.project,
    required this.aspect,
    this.draft,
  });

  final VideoProject project;

  /// Width / height of the video that goes up; the thumbnail gets the same.
  final double aspect;

  /// Where the user left off last time.
  final ThumbnailDraft? draft;

  @override
  State<ThumbnailEditorScreen> createState() => _ThumbnailEditorScreenState();
}

class _ThumbnailEditorScreenState extends State<ThumbnailEditorScreen>
    with AnalyticsScreen {
  @override
  String get analyticsScreen => 'thumbnail';

  static const _longSide = 1920.0;

  late final _outSize = widget.aspect > 1
      ? Size(_longSide, (_longSide / widget.aspect).roundToDouble())
      : Size((_longSide * widget.aspect).roundToDouble(), _longSide);
  static const _stripHeight = 58.0;
  static const _topBar = 56.0;

  /// Filmstrip, the row of choices above it and their gaps.
  static const _bottomRows = _stripHeight + 44 + 30;

  final _previewKey = GlobalKey<VideoPreviewWithOverlaysState>();

  var _failed = false;
  var _saving = false;
  _Tray? _tray;
  late var _filterIndex = widget.draft?.filterIndex ?? 0;
  late var _scrub = widget.draft?.scrub ?? 0.0;
  late var _layout = widget.draft?.layout ?? ThumbnailLayout.fill;

  /// The user's own picture; stays at hand while a video frame is used.
  late var _photo = widget.draft?.photo;
  late var _usePhoto = widget.draft?.usePhoto ?? false;
  var _dragging = false;
  var _heroRequest = 0;

  /// When the project has no usable timeline (e.g. album-share stub), probe
  /// the source file so strip + hero still scrub the original content.
  var _probedDurationMs = 0;
  Uint8List? _hero;
  List<Uint8List?> _frames = const [];
  List<int> _frameMs = const [];
  late List<TextOverlay> _overlays = widget.draft?.overlays ?? const [];
  String? _selectedOverlayId;
  String? _editingOverlayId;

  @override
  void initState() {
    super.initState();
    unawaited(_loadFrames());
  }

  int get _scrubMs {
    final total = _timelineMaxMs;
    if (total <= 0) return 0;
    return (total * _scrub).round().clamp(0, total);
  }

  int _nearestFrame(int ms) {
    if (_frameMs.isEmpty) return 0;
    var best = 0;
    var bestDistance = 1 << 30;
    for (var i = 0; i < _frameMs.length; i++) {
      final distance = (_frameMs[i] - ms).abs();
      if (distance < bestDistance) {
        bestDistance = distance;
        best = i;
      }
    }
    return best;
  }

  Uint8List? get _selectedBytes {
    if (_usePhoto) return _photo;
    if (!_dragging && _hero != null) return _hero;
    final index = _nearestFrame(_scrubMs);
    if (index >= 0 && index < _frames.length) {
      final frame = _frames[index];
      if (frame != null) return frame;
    }
    return _hero;
  }

  Future<void> _loadHero() async {
    final request = ++_heroRequest;
    final sample = _sampleAt(_scrubMs);
    try {
      // Prefer a fast cache tile for the strip scrub; refine with accurate
      // decode only when confirming / when no strip tile exists.
      final cached = await VideoFilmstripCache.instance.getBytes(
        video: sample.path,
        timeMs: sample.timeMs,
        maxHeight: VideoFilmstripCache.stripMaxHeight,
        maxWidth: VideoFilmstripCache.stripMaxHeight,
        quality: VideoFilmstripCache.stripQuality,
      );
      if (!mounted || request != _heroRequest) return;
      if (cached != null && cached.isNotEmpty) {
        setState(() => _hero = cached);
      }
      final bytes = await const VideoFrameGrab().jpegBytes(
        video: sample.path,
        timeMs: sample.timeMs,
        maxHeight: 1280,
        maxWidth: 1280,
        quality: 86,
        accurate: true,
      );
      if (!mounted || request != _heroRequest) return;
      if (bytes == null || bytes.isEmpty) return;
      setState(() => _hero = bytes);
    } catch (error, stack) {
      debugPrint('[ThumbnailEditor] 미리보기 실패: $error\n$stack');
    }
  }

  Future<void> _loadFrames() async {
    if (_projectTimelineMs <= 0) {
      final probed = await const VideoProbeService().readDuration(
        widget.project.primaryVideoPath,
      );
      if (!mounted) return;
      if (probed != null && probed.inMilliseconds > 0) {
        setState(() => _probedDurationMs = probed.inMilliseconds);
      }
    }
    final times = _frameTimes();
    final frames = List<Uint8List?>.filled(times.length, null);
    if (!mounted) return;
    setState(() => _frameMs = times);

    // Same cache + parallel path as the share scrubber (accurate:false).
    // Share → YouTube → this screen then reuses tiles already decoded.
    try {
      final byPath = <String, List<int>>{};
      final sampleAt = <int, ({String path, int timeMs})>{};
      for (var i = 0; i < times.length; i++) {
        final sample = _sampleAt(times[i]);
        sampleAt[i] = sample;
        (byPath[sample.path] ??= <int>[]).add(i);
        final hit = VideoFilmstripCache.instance.peek(
          video: sample.path,
          timeMs: sample.timeMs,
          maxHeight: VideoFilmstripCache.stripMaxHeight,
          quality: VideoFilmstripCache.stripQuality,
        );
        if (hit != null) frames[i] = hit;
      }
      if (frames.any((f) => f != null)) {
        setState(() => _frames = List<Uint8List?>.of(frames));
      }

      for (final entry in byPath.entries) {
        final indexes = entry.value;
        final pathTimes = [for (final i in indexes) sampleAt[i]!.timeMs];
        await VideoFilmstripCache.instance.loadTimes(
          video: entry.key,
          timesMs: pathTimes,
          maxHeight: VideoFilmstripCache.stripMaxHeight,
          maxWidth: VideoFilmstripCache.stripMaxHeight,
          quality: VideoFilmstripCache.stripQuality,
          concurrency: 4,
          onFrame: (localIndex, bytes) {
            if (!mounted) return;
            final frameIndex = indexes[localIndex];
            frames[frameIndex] = bytes;
            setState(() => _frames = List<Uint8List?>.of(frames));
          },
        );
      }
    } catch (error, stack) {
      debugPrint('[ThumbnailEditor] 프레임 실패: $error\n$stack');
      if (!mounted) return;
      setState(() => _failed = true);
    }
    if (mounted) unawaited(_loadHero());
  }

  int get _stripFrameCount {
    final total = _timelineMaxMs;
    if (total <= 0) return 12;
    return (total / 400).ceil().clamp(12, 28);
  }

  List<int> _frameTimes() {
    final total = _timelineMaxMs;
    final count = _stripFrameCount;
    if (total <= 0) return const [0];
    if (count <= 1) return const [0];
    return [for (var i = 0; i < count; i++) (total * i / (count - 1)).round()];
  }

  int get _projectTimelineMs {
    final trimmed = widget.project.trimmedDuration.inMilliseconds;
    if (trimmed > 0) return trimmed;
    final duration = widget.project.duration.inMilliseconds;
    if (duration > 0) return duration;
    return 0;
  }

  int get _timelineMaxMs {
    final projectMs = _projectTimelineMs;
    if (projectMs > 0) return projectMs;
    return _probedDurationMs;
  }

  /// Map packed timeline time → the clip file and local seek time.
  ///
  /// Always using [VideoProject.sourcePath] made every strip cell grab the
  /// first import (often ~1s), then ffmpeg fell back to frame 0 → identical
  /// thumbnails and failed seeks at 10s+.
  ({String path, int timeMs}) _sampleAt(int timelineMs) {
    return thumbnailSampleAt(widget.project, timelineMs);
  }

  void _addText(ThumbnailTextKind kind) {
    final overlay = fitOverlayBoxToText(
      kind.create(_overlays, aspect: widget.aspect),
      emptyPlaceholder: context.l10n.textOverlayHint,
    );
    AnalyticsService.instance.log('thumbnail_text', {'kind': kind.name});
    unawaited(ensureOverlayFonts(overlay));
    setState(() {
      _overlays = [..._overlays, overlay];
      _selectedOverlayId = overlay.id;
      _editingOverlayId = null;
    });
  }

  /// The photo tile: back to the picked photo, or pick (another) one.
  Future<void> _onPhotoTile() async {
    if (_photo != null && !_usePhoto) {
      setState(() => _usePhoto = true);
      return;
    }
    try {
      final picked = await PhotoToolService.instance.pick(
        context,
        maxCount: 1,
        source: 'thumbnail',
      );
      if (!mounted || picked.isEmpty) return;
      AnalyticsService.instance.log('thumbnail_photo');
      setState(() {
        _photo = picked.first;
        _usePhoto = true;
      });
    } catch (error, stack) {
      if (!mounted) return;
      showLoggedSnackBar(
        context,
        context.l10n.thumbnailPhotoFailed,
        error: error,
        stackTrace: stack,
      );
    }
  }

  void _toggleTray(_Tray tray) =>
      setState(() => _tray = _tray == tray ? null : tray);

  TextOverlay? get _editingOverlay {
    final id = _editingOverlayId;
    if (id == null) return null;
    for (final overlay in _overlays) {
      if (overlay.id == id) return overlay;
    }
    return null;
  }

  void _patch(String id, TextOverlay Function(TextOverlay current) update) {
    setState(() {
      _overlays = [
        for (final overlay in _overlays)
          if (overlay.id == id) update(overlay) else overlay,
      ];
    });
  }

  void _applyToolbar(TextOverlay updated) {
    _patch(updated.id, (_) => fitOverlayBoxToText(updated));
  }

  Future<Uint8List?> _fullPicture() {
    if (_usePhoto) return Future.value(_photo);
    final sample = _sampleAt(_scrubMs);
    return const VideoFrameGrab().jpegBytes(
      video: sample.path,
      timeMs: sample.timeMs,
      maxHeight: 1920,
      maxWidth: 1920,
      quality: 92,
      accurate: true,
    );
  }

  Future<void> _confirm() async {
    if (_saving) return;
    FocusManager.instance.primaryFocus?.unfocus();
    setState(() => _saving = true);
    try {
      final bytes = await _fullPicture();
      if (bytes == null) throw StateError('thumbnail_empty');
      final codec = await ui.instantiateImageCodec(bytes);
      final frame = await codec.getNextFrame();
      final file = await _compose(frame.image);
      frame.image.dispose();
      if (!mounted) return;
      AnalyticsService.instance.log('thumbnail_saved', {
        'photo': _usePhoto,
        'layout': _layout.name,
        'filter': kPhotoFilters[_filterIndex].id,
        'texts': _overlays.where((o) => o.text.trim().isNotEmpty).length,
      });
      Navigator.of(context).pop(
        ThumbnailResult(
          path: file.path,
          draft: ThumbnailDraft(
            scrub: _scrub,
            photo: _photo,
            usePhoto: _usePhoto,
            layout: _layout,
            filterIndex: _filterIndex,
            overlays: _overlays,
          ),
        ),
      );
    } catch (error, stack) {
      if (!mounted) return;
      showLoggedSnackBar(
        context,
        context.l10n.exportFailed,
        error: error,
        stackTrace: stack,
      );
      setState(() => _saving = false);
    }
  }

  Future<File> _compose(ui.Image image) async {
    final texts = [
      for (final overlay in _overlays)
        if (overlay.text.trim().isNotEmpty) overlay,
    ];
    await OverlayFonts.waitFor(Future.wait(texts.map(ensureOverlayFonts)));
    final recorder = ui.PictureRecorder();
    final canvas = Canvas(recorder)
      ..drawRect(Offset.zero & _outSize, Paint()..color = Colors.black);
    final paint = Paint()..filterQuality = FilterQuality.high;
    if (kPhotoFilters[_filterIndex].matrix case final matrix?) {
      paint.colorFilter = ColorFilter.matrix(matrix);
    }
    final area = _layout.pictureRect(_outSize);
    final size = Size(image.width.toDouble(), image.height.toDouble());
    final fitted = applyBoxFit(_layout.fit, size, area.size);
    canvas.drawImageRect(
      image,
      Alignment.center.inscribe(fitted.source, Offset.zero & size),
      Alignment.center.inscribe(fitted.destination, area),
      paint,
    );
    for (final overlay in texts) {
      await const OverlayRasterService().paintOn(
        canvas,
        overlay,
        width: _outSize.width.round(),
        height: _outSize.height.round(),
      );
    }
    final picture = recorder.endRecording();
    final rendered = await picture.toImage(
      _outSize.width.round(),
      _outSize.height.round(),
    );
    final data = await rendered.toByteData(format: ui.ImageByteFormat.png);
    rendered.dispose();
    picture.dispose();
    if (data == null) throw StateError('thumbnail_encode_failed');
    final file = File(
      '${Directory.systemTemp.path}/aveditor_thumb_${DateTime.now().millisecondsSinceEpoch}.png',
    );
    await file.writeAsBytes(data.buffer.asUint8List());
    return file;
  }

  /// How far up the frame goes so the text being typed stays above the
  /// keyboard and its toolbar.
  double _typingLift(double height, double frameTop, double frameHeight) {
    final editing = _editingOverlay;
    if (editing == null) return 0;
    final keyboard = MediaQueryData.fromView(
      View.of(context),
    ).viewInsets.bottom;
    final textY = frameTop + frameHeight * (1 + editing.offset.dy) / 2;
    final room = height - keyboard - BasicTextEditToolbar.barHeight - 48;
    return math.max(0, textY - room);
  }

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    final still = _selectedBytes;
    final ready =
        _usePhoto || (_frames.any((frame) => frame != null) && !_failed);

    final editingOverlay = _editingOverlay;

    return Scaffold(
      backgroundColor: Colors.black,
      resizeToAvoidBottomInset: false,
      body: LayoutBuilder(
        builder: (context, constraints) {
          final width = constraints.maxWidth;
          final height = constraints.maxHeight;
          final aspect = _outSize.aspectRatio;
          // Between the buttons on top and the rows below, so nothing on the
          // thumbnail hides behind them.
          final safe = MediaQuery.paddingOf(context);
          final top = safe.top + _topBar;
          final room = height - top - safe.bottom - _bottomRows;
          final frameWidth = math.min(width, room * aspect);
          final fittedHeight = frameWidth / aspect;
          final frameTop = top + (room - fittedHeight) / 2;
          return Stack(
            fit: StackFit.expand,
            children: [
              // The whole screen: a text may lie outside a low thumbnail and
              // must still be picked up there.
              Listener(
                behavior: HitTestBehavior.opaque,
                onPointerDown: (event) =>
                    _previewKey.currentState?.handlePointerDown(event),
                onPointerMove: (event) =>
                    _previewKey.currentState?.handlePointerMove(event),
                onPointerUp: (event) =>
                    _previewKey.currentState?.handlePointerUp(event.pointer),
                onPointerCancel: (event) => _previewKey.currentState
                    ?.handlePointerCancel(event.pointer),
                child: Stack(
                  children: [
                    Positioned(
                      left: (width - frameWidth) / 2,
                      top: frameTop,
                      child: Transform.translate(
                        offset: Offset(
                          0,
                          -_typingLift(height, frameTop, fittedHeight),
                        ),
                        child: SizedBox(
                          width: frameWidth,
                          height: fittedHeight,
                          child: ready
                              ? VideoPreviewWithOverlays(
                                  key: _previewKey,
                                  videoChild: still == null
                                      ? const ColoredBox(color: Colors.black)
                                      : _picture(still),
                                  videoAspectRatio: aspect,
                                  overlays: _overlays,
                                  position: Duration.zero,
                                  selectedOverlayId: _selectedOverlayId,
                                  editingOverlayId: _editingOverlayId,
                                  selectAllOnEdit: true,
                                  textHint: l10n.textOverlayHint,
                                  onOverlaySelected: (overlay) {
                                    setState(
                                      () => _selectedOverlayId = overlay.id,
                                    );
                                  },
                                  onRequestEdit: (overlay) {
                                    setState(() {
                                      _selectedOverlayId = overlay.id;
                                      _editingOverlayId = overlay.id;
                                    });
                                  },
                                  onEditingComplete: (_) {
                                    setState(() => _editingOverlayId = null);
                                  },
                                  onBackgroundTap: () {
                                    setState(() {
                                      _selectedOverlayId = null;
                                      _editingOverlayId = null;
                                    });
                                  },
                                  onOverlayTextChanged: (overlay, text) {
                                    _patch(
                                      overlay.id,
                                      (current) => current.copyWith(text: text),
                                    );
                                  },
                                  onOverlayOffsetChanged: (overlay, offset) {
                                    _patch(
                                      overlay.id,
                                      (current) =>
                                          current.copyWith(offset: offset),
                                    );
                                  },
                                  onOverlayBoxChanged: (overlay, transform) {
                                    _patch(
                                      overlay.id,
                                      (current) => current.copyWith(
                                        boxWidth: transform.width,
                                        boxHeight: transform.height,
                                        fontSize: transform.fontSize,
                                        offset: transform.offset,
                                        rotation: transform.rotation,
                                      ),
                                    );
                                  },
                                  onOverlayDeleted: (overlay) {
                                    setState(() {
                                      _overlays = [
                                        for (final item in _overlays)
                                          if (item.id != overlay.id) item,
                                      ];
                                      if (_selectedOverlayId == overlay.id) {
                                        _selectedOverlayId = null;
                                        _editingOverlayId = null;
                                      }
                                    });
                                  },
                                )
                              : const ColoredBox(
                                  color: Colors.black,
                                  child: Center(
                                    child: CircularProgressIndicator(
                                      color: Colors.white,
                                    ),
                                  ),
                                ),
                        ),
                      ),
                    ),
                  ],
                ),
              ),
              SafeArea(
                child: Stack(
                  children: [
                    Positioned(
                      left: 12,
                      top: 8,
                      child: _roundButton(
                        icon: Icons.close,
                        onPressed: _saving
                            ? null
                            : () => Navigator.of(context).pop(),
                      ),
                    ),
                    Positioned(
                      right: 12,
                      top: 8,
                      child: _roundButton(
                        icon: Icons.check,
                        filled: true,
                        onPressed: !ready || _saving ? null : _confirm,
                      ),
                    ),
                    if (editingOverlay == null)
                      Positioned(
                        right: 12,
                        top: height * 0.32,
                        child: Column(
                          children: [
                            for (final (tray, icon, label) in [
                              (_Tray.text, Icons.title, l10n.thumbnailText),
                              (
                                _Tray.layout,
                                Icons.crop_portrait,
                                l10n.thumbnailLayout,
                              ),
                              (
                                _Tray.filter,
                                Icons.blur_on,
                                l10n.thumbnailFilter,
                              ),
                            ])
                              Padding(
                                padding: const EdgeInsets.only(bottom: 12),
                                child: _toolButton(
                                  key: Key('thumbnail-tool-${tray.name}'),
                                  icon: icon,
                                  label: label,
                                  selected: _tray == tray,
                                  onPressed: !ready || _saving
                                      ? null
                                      : () => _toggleTray(tray),
                                ),
                              ),
                          ],
                        ),
                      ),
                    if (editingOverlay == null)
                      Positioned(
                        left: 0,
                        right: 0,
                        bottom: 12,
                        child: Column(
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            ?switch (_tray) {
                              _Tray.text => _textRow(),
                              _Tray.layout => _layoutRow(),
                              _Tray.filter => _filterRow(),
                              null => null,
                            },
                            const SizedBox(height: 10),
                            Row(
                              children: [
                                const SizedBox(width: 12),
                                _photoTile(),
                                const SizedBox(width: 10),
                                Expanded(
                                  child: Opacity(
                                    opacity: _usePhoto ? 0.45 : 1,
                                    child: _filmstrip(),
                                  ),
                                ),
                              ],
                            ),
                          ],
                        ),
                      ),
                  ],
                ),
              ),
              if (editingOverlay != null)
                Positioned(
                  left: 0,
                  right: 0,
                  bottom: 0,
                  child: BasicTextEditKeyboardTray(
                    overlay: editingOverlay,
                    onChanged: _applyToolbar,
                    onDismissKeyboard: () {
                      FocusManager.instance.primaryFocus?.unfocus();
                      setState(() => _editingOverlayId = null);
                    },
                  ),
                ),
            ],
          );
        },
      ),
    );
  }

  Widget _picture(Uint8List bytes) {
    final image = Image.memory(bytes, fit: _layout.fit, gaplessPlayback: true);
    final matrix = kPhotoFilters[_filterIndex].matrix;
    return ColoredBox(
      color: Colors.black,
      // The preview lays this out on its own canvas, not at screen size.
      child: LayoutBuilder(
        builder: (context, canvas) => Stack(
          children: [
            Positioned.fromRect(
              rect: _layout.pictureRect(canvas.biggest),
              child: matrix == null
                  ? image
                  : ColorFiltered(
                      colorFilter: ColorFilter.matrix(matrix),
                      child: image,
                    ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _photoTile() {
    final l10n = context.l10n;
    final photo = _photo;
    return Semantics(
      button: true,
      selected: _usePhoto,
      label: l10n.thumbnailMyPhoto,
      excludeSemantics: true,
      child: GestureDetector(
        key: const Key('thumbnail-photo'),
        onTap: _saving ? null : _onPhotoTile,
        child: Container(
          width: _stripHeight,
          height: _stripHeight,
          clipBehavior: Clip.antiAlias,
          decoration: BoxDecoration(
            color: AppTheme.surfaceElevated,
            borderRadius: BorderRadius.circular(8),
          ),
          foregroundDecoration: BoxDecoration(
            borderRadius: BorderRadius.circular(8),
            border: Border.all(
              color: _usePhoto ? Colors.white : Colors.white24,
              width: _usePhoto ? 2.5 : 1,
            ),
          ),
          child: photo != null
              ? Image.memory(photo, fit: BoxFit.cover, cacheHeight: 200)
              : Column(
                  mainAxisAlignment: MainAxisAlignment.center,
                  children: [
                    const Icon(
                      Icons.add_photo_alternate_outlined,
                      color: Colors.white,
                      size: 22,
                    ),
                    const SizedBox(height: 2),
                    Text(
                      l10n.thumbnailMyPhoto,
                      style: AppType.micro.copyWith(color: Colors.white),
                      textScaler: TextScaler.noScaling,
                      maxLines: 1,
                    ),
                  ],
                ),
        ),
      ),
    );
  }

  /// Every tap adds one more text.
  Widget _textRow() {
    final l10n = context.l10n;
    return _chipRow([
      for (final kind in ThumbnailTextKind.values)
        _chip(
          key: Key('thumbnail-text-${kind.name}'),
          selected: false,
          onTap: () => _addText(kind),
          child: _sample(kind, switch (kind) {
            ThumbnailTextKind.title => l10n.thumbnailTextTitle,
            ThumbnailTextKind.accent => l10n.thumbnailTextAccent,
            ThumbnailTextKind.caption => l10n.thumbnailTextCaption,
            ThumbnailTextKind.box => l10n.thumbnailTextBox,
          }),
        ),
    ]);
  }

  /// The kind's name in its own look, painted as on the thumbnail.
  Widget _sample(ThumbnailTextKind kind, String name) {
    final overlay = fitOverlayBoxToText(
      kind.create(const [], aspect: 9 / 16).copyWith(text: name),
    );
    final size = Size(overlay.boxWidth, overlay.boxHeight);
    return SizedBox(
      height: 32,
      width: 32 * size.aspectRatio,
      child: CustomPaint(painter: _TextSamplePainter(overlay, size)),
    );
  }

  Widget _layoutRow() {
    final l10n = context.l10n;
    return _chipRow([
      for (final layout in ThumbnailLayout.values)
        _chip(
          key: Key('thumbnail-layout-${layout.name}'),
          selected: layout == _layout,
          onTap: () => setState(() => _layout = layout),
          child: Text(
            switch (layout) {
              ThumbnailLayout.fill => l10n.thumbnailLayoutFill,
              ThumbnailLayout.whole => l10n.thumbnailLayoutWhole,
              ThumbnailLayout.titleBand => l10n.thumbnailLayoutTitleBand,
            },
            style: const TextStyle(
              color: Colors.white,
              fontSize: 14,
              fontWeight: FontWeight.w600,
            ),
          ),
        ),
    ]);
  }

  Widget _chipRow(List<Widget> chips) => SingleChildScrollView(
    scrollDirection: Axis.horizontal,
    padding: const EdgeInsets.symmetric(horizontal: 12),
    child: Row(spacing: 8, children: chips),
  );

  Widget _chip({
    required Key key,
    required bool selected,
    required VoidCallback onTap,
    required Widget child,
  }) => Material(
    key: key,
    color: Colors.black.withValues(alpha: 0.7),
    shape: RoundedRectangleBorder(
      borderRadius: BorderRadius.circular(12),
      side: BorderSide(
        color: selected ? Colors.white : Colors.white24,
        width: selected ? 2 : 1,
      ),
    ),
    clipBehavior: Clip.antiAlias,
    child: InkWell(
      onTap: _saving ? null : onTap,
      child: Container(
        height: 44,
        padding: const EdgeInsets.symmetric(horizontal: 14),
        alignment: Alignment.center,
        child: child,
      ),
    ),
  );

  Widget _filmstrip() {
    return SizedBox(
      height: _stripHeight,
      width: double.infinity,
      child: LayoutBuilder(
        builder: (context, constraints) {
          final width = constraints.maxWidth;
          final count = _frameMs.isEmpty ? 1 : _frameMs.length;
          final tileWidth = width / count;
          final windowWidth = (width * 0.18).clamp(46.0, 72.0);
          final travel = (width - windowWidth).clamp(0.0, width);
          final windowLeft = travel * _scrub.clamp(0.0, 1.0);

          void seekTo(double localX) {
            if (_saving || travel <= 0) return;
            final next = ((localX - windowWidth / 2) / travel).clamp(0.0, 1.0);
            setState(() {
              _usePhoto = false;
              _dragging = true;
              _scrub = next;
            });
          }

          return GestureDetector(
            behavior: HitTestBehavior.opaque,
            onTapDown: (details) => seekTo(details.localPosition.dx),
            onHorizontalDragStart: (details) =>
                seekTo(details.localPosition.dx),
            onHorizontalDragUpdate: (details) {
              if (_saving || travel <= 0) return;
              setState(() {
                _dragging = true;
                _scrub = (_scrub + details.delta.dx / travel).clamp(0.0, 1.0);
              });
            },
            onHorizontalDragEnd: (_) {
              setState(() => _dragging = false);
              unawaited(_loadHero());
            },
            onTapUp: (_) {
              setState(() => _dragging = false);
              unawaited(_loadHero());
            },
            child: Stack(
              fit: StackFit.expand,
              clipBehavior: Clip.hardEdge,
              children: [
                Row(
                  children: [
                    for (var i = 0; i < count; i++)
                      SizedBox(
                        width: tileWidth,
                        height: _stripHeight,
                        child: i < _frames.length && _frames[i] != null
                            ? Image.memory(
                                _frames[i]!,
                                fit: BoxFit.cover,
                                gaplessPlayback: true,
                              )
                            : const ColoredBox(color: AppTheme.surfaceElevated),
                      ),
                  ],
                ),
                Positioned(
                  left: windowLeft,
                  top: 0,
                  width: windowWidth,
                  height: _stripHeight,
                  child: IgnorePointer(
                    child: DecoratedBox(
                      decoration: BoxDecoration(
                        borderRadius: BorderRadius.circular(8),
                        border: Border.all(color: Colors.white, width: 2.5),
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

  Widget _filterRow() {
    return SizedBox(
      height: 44,
      child: ListView.separated(
        scrollDirection: Axis.horizontal,
        padding: const EdgeInsets.symmetric(horizontal: 16),
        itemCount: kPhotoFilters.length,
        separatorBuilder: (_, _) => const SizedBox(width: 10),
        itemBuilder: (context, index) {
          final selected = index == _filterIndex;
          return GestureDetector(
            onTap: () => setState(() => _filterIndex = index),
            child: Container(
              width: 36,
              height: 36,
              decoration: BoxDecoration(
                color: kPhotoFilters[index].swatch,
                shape: BoxShape.circle,
                border: Border.all(
                  color: selected ? Colors.white : Colors.black26,
                  width: selected ? 3 : 1,
                ),
              ),
            ),
          );
        },
      ),
    );
  }

  Widget _roundButton({
    required IconData icon,
    required VoidCallback? onPressed,
    bool filled = false,
  }) {
    return Material(
      color: filled ? Colors.white : Colors.black.withValues(alpha: 0.45),
      shape: const CircleBorder(),
      clipBehavior: Clip.antiAlias,
      child: InkWell(
        onTap: onPressed,
        child: SizedBox(
          width: 40,
          height: 40,
          child: Icon(
            icon,
            color: filled ? Colors.black : Colors.white,
            size: 22,
          ),
        ),
      ),
    );
  }

  Widget _toolButton({
    required Key key,
    required String label,
    required IconData icon,
    required bool selected,
    required VoidCallback? onPressed,
  }) {
    return Material(
      key: key,
      color: selected ? Colors.white : Colors.black.withValues(alpha: 0.6),
      borderRadius: BorderRadius.circular(14),
      clipBehavior: Clip.antiAlias,
      child: InkWell(
        onTap: onPressed,
        child: SizedBox(
          width: 54,
          height: 54,
          child: Column(
            mainAxisAlignment: MainAxisAlignment.center,
            children: [
              Icon(
                icon,
                color: selected ? Colors.black : Colors.white,
                size: 22,
              ),
              const SizedBox(height: 2),
              Text(
                label,
                style: AppType.micro.copyWith(
                  color: selected ? Colors.black : Colors.white,
                ),
                textScaler: TextScaler.noScaling,
                maxLines: 1,
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _TextSamplePainter extends CustomPainter {
  const _TextSamplePainter(this.overlay, this.box);

  final TextOverlay overlay;
  final Size box;

  @override
  void paint(Canvas canvas, Size size) {
    canvas.scale(size.height / box.height);
    paintOverlayTextLayer(
      canvas: canvas,
      overlay: overlay,
      box: OverlayBox(
        width: box.width,
        height: box.height,
        fontSize: overlay.fontSize,
        offset: Offset.zero,
        rotation: 0,
      ),
      frameWidth: box.width,
      frameHeight: box.height,
    );
  }

  @override
  bool shouldRepaint(_TextSamplePainter old) =>
      old.overlay.text != overlay.text;
}

/// What the row above the filmstrip offers.
enum _Tray { text, layout, filter }

/// Packed timeline ms → source file + local seek for thumbnail grabs.
@visibleForTesting
({String path, int timeMs}) thumbnailSampleAt(
  VideoProject project,
  int timelineMs,
) {
  final segments = project.segments;
  if (segments.isEmpty) {
    return (
      path: project.primaryVideoPath,
      timeMs: timelineMs.clamp(0, 1 << 30),
    );
  }
  var cursor = 0;
  for (final segment in segments) {
    final length = segment.duration.inMilliseconds;
    if (length <= 0) continue;
    if (timelineMs < cursor + length) {
      final path = project.pathForSegment(segment) ?? project.primaryVideoPath;
      final local = segment
          .sourceAt(Duration(milliseconds: timelineMs - cursor))
          .inMilliseconds;
      final asset = project.assetById(segment.mediaId);
      final maxLocal = _maxSeekMs(segment, asset);
      return (path: path, timeMs: local.clamp(0, maxLocal));
    }
    cursor += length;
  }
  final last = segments.last;
  final path = project.pathForSegment(last) ?? project.primaryVideoPath;
  final asset = project.assetById(last.mediaId);
  return (path: path, timeMs: _maxSeekMs(last, asset));
}

int _maxSeekMs(ClipSegment segment, MediaAsset? asset) {
  final endCap = (segment.end.inMilliseconds - 1).clamp(0, 1 << 30);
  if (asset == null || asset.duration <= Duration.zero) return endCap;
  final mediaCap = (asset.duration.inMilliseconds - 1).clamp(0, 1 << 30);
  return endCap < mediaCap ? endCap : mediaCap;
}

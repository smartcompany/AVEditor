import 'dart:async';
import 'dart:typed_data';
import 'dart:ui' as ui;

import 'package:aveditor/l10n/l10n_extensions.dart';
import 'package:aveditor/models/photo_edit.dart';
import 'package:aveditor/services/analytics_service.dart';
import 'package:aveditor/services/photo_render.dart';
import 'package:aveditor/theme/app_theme.dart';
import 'package:aveditor/utils/photo_filters.dart';
import 'package:aveditor/widgets/photo_tool_ui.dart';
import 'package:flutter/material.dart';

/// Same crop ratio, filter and brightness / contrast on many photos at once;
/// each is saved as its own photo.
class BatchEditScreen extends StatefulWidget {
  const BatchEditScreen({super.key, required this.photos});

  /// Picked photos (JPEG bytes), in pick order.
  final List<Uint8List> photos;

  @override
  State<BatchEditScreen> createState() => _BatchEditScreenState();
}

class _BatchEditScreenState extends State<BatchEditScreen>
    with AnalyticsScreen, PhotoSaveFlow {
  @override
  String get analyticsScreen => 'photo_batch';

  @override
  String get photoTool => 'batch';

  /// Preview decode size: enough for the screen, light for 30 photos.
  static const _previewSide = 720;

  List<ui.Image> _previews = const [];
  bool _failed = false;
  int _current = 0;
  PhotoRatio _ratio = PhotoRatio.original;
  int _filterIndex = 0;
  double _brightness = 0;
  double _contrast = 0;

  @override
  void initState() {
    super.initState();
    unawaited(_load());
  }

  Future<void> _load() async {
    try {
      final previews = [
        for (final bytes in widget.photos)
          await PhotoRender.decode(bytes, maxSide: _previewSide),
      ];
      if (!mounted) {
        for (final p in previews) {
          p.dispose();
        }
        return;
      }
      setState(() => _previews = previews);
    } catch (_) {
      if (mounted) setState(() => _failed = true);
    }
  }

  @override
  void dispose() {
    for (final p in _previews) {
      p.dispose();
    }
    super.dispose();
  }

  List<double>? get _matrix => combineMatrices(
    kPhotoFilters[_filterIndex].matrix,
    adjustMatrix(brightness: _brightness, contrast: _contrast),
  );

  Size _sizeOf(ui.Image image) => PhotoRender.batchSize(
    Size(image.width.toDouble(), image.height.toDouble()),
    _ratio,
  );

  Future<void> _save() => saveAndShare((progress) async {
    final matrix = _matrix;
    final out = <Uint8List>[];
    final total = widget.photos.length;
    for (var i = 0; i < total; i++) {
      progress(i + 1, total);
      // Full size one at a time: thirty decoded originals would not fit.
      final image = await PhotoRender.decode(
        widget.photos[i],
        maxSide: PhotoRender.batchLongSide,
      );
      try {
        final size = _sizeOf(image);
        final picture = await PhotoRender.record(
          size,
          (canvas) =>
              PhotoRender.paintBatch(canvas, size, image, matrix: matrix),
        );
        try {
          out.add(await PhotoRender.encodeJpeg(picture));
        } finally {
          picture.dispose();
        }
      } finally {
        image.dispose();
      }
    }
    AnalyticsService.instance.log('photo_batch_settings', {
      'ratio': _ratio.name,
      'filter': kPhotoFilters[_filterIndex].id,
      'brightness': (_brightness * 100).round(),
      'contrast': (_contrast * 100).round(),
    });
    return out;
  });

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    final ready = _previews.length == widget.photos.length;
    final matrix = _matrix;
    return PhotoToolScaffold(
      title: l10n.photoToolBatch,
      saving: saving,
      savingLabel: savingLabel,
      onSave: ready ? () => unawaited(_save()) : null,
      preview: _failed
          ? Text(l10n.photoLoadFailed, style: AppType.caption)
          : !ready
          ? const CircularProgressIndicator(strokeWidth: 2.5)
          : Builder(
              builder: (context) {
                final image = _previews[_current];
                final size = _sizeOf(image);
                return AspectRatio(
                  aspectRatio: size.width / size.height,
                  child: CustomPaint(
                    key: const Key('batch-preview'),
                    size: Size.infinite,
                    painter: PhotoPreviewPainter(
                      draw: (c, s) =>
                          PhotoRender.paintBatch(c, s, image, matrix: matrix),
                      version: Object.hash(
                        _current,
                        _ratio,
                        _filterIndex,
                        _brightness,
                        _contrast,
                      ),
                    ),
                  ),
                );
              },
            ),
      controls: [
        if (ready && _previews.length > 1) _buildStrip(matrix),
        PhotoOptionRow<PhotoRatio>(
          label: l10n.photoRatio,
          values: PhotoRatio.values,
          selected: _ratio,
          labelOf: (r) =>
              r == PhotoRatio.original ? l10n.photoRatioOriginal : r.ratioLabel,
          onSelected: (r) => setState(() => _ratio = r),
        ),
        _buildFilters(l10n.photoFilter),
        PhotoSliderRow(
          label: l10n.photoBrightness,
          value: _brightness,
          min: -1,
          max: 1,
          onChanged: (v) => setState(() => _brightness = v),
        ),
        PhotoSliderRow(
          label: l10n.photoContrast,
          value: _contrast,
          min: -1,
          max: 1,
          onChanged: (v) => setState(() => _contrast = v),
        ),
      ],
    );
  }

  /// Every picked photo, with the current look; tap one to preview it big.
  Widget _buildStrip(List<double>? matrix) {
    return SizedBox(
      height: 64,
      child: ListView.separated(
        key: const Key('batch-strip'),
        scrollDirection: Axis.horizontal,
        padding: const EdgeInsets.symmetric(
          horizontal: AppSpace.l,
          vertical: AppSpace.xs,
        ),
        itemCount: _previews.length,
        separatorBuilder: (_, _) => const SizedBox(width: AppSpace.s),
        itemBuilder: (context, i) {
          final selected = i == _current;
          return GestureDetector(
            onTap: () => setState(() => _current = i),
            child: Container(
              width: 56,
              decoration: BoxDecoration(
                borderRadius: BorderRadius.circular(AppRadius.s),
                border: Border.all(
                  color: selected ? AppTheme.accent : Colors.transparent,
                  width: 2,
                ),
              ),
              clipBehavior: Clip.antiAlias,
              child: CustomPaint(
                painter: PhotoPreviewPainter(
                  draw: (c, s) => PhotoRender.paintBatch(
                    c,
                    s,
                    _previews[i],
                    matrix: matrix,
                  ),
                  version: Object.hash(
                    i,
                    _filterIndex,
                    _brightness,
                    _contrast,
                  ),
                ),
              ),
            ),
          );
        },
      ),
    );
  }

  Widget _buildFilters(String label) {
    return SizedBox(
      height: 52,
      child: Row(
        children: [
          SizedBox(
            width: 64,
            child: Padding(
              padding: const EdgeInsets.only(left: AppSpace.l),
              child: Text(label, style: AppType.caption),
            ),
          ),
          Expanded(
            child: ListView.separated(
              scrollDirection: Axis.horizontal,
              padding: const EdgeInsets.symmetric(horizontal: AppSpace.s),
              itemCount: kPhotoFilters.length,
              separatorBuilder: (_, _) => const SizedBox(width: AppSpace.m),
              itemBuilder: (context, i) {
                final selected = i == _filterIndex;
                return GestureDetector(
                  key: ValueKey('batch-filter-${kPhotoFilters[i].id}'),
                  onTap: () => setState(() => _filterIndex = i),
                  child: Center(
                    child: Container(
                      width: 32,
                      height: 32,
                      decoration: BoxDecoration(
                        color: kPhotoFilters[i].swatch,
                        shape: BoxShape.circle,
                        border: Border.all(
                          color: selected ? AppTheme.accent : Colors.black26,
                          width: selected ? 3 : 1,
                        ),
                      ),
                    ),
                  ),
                );
              },
            ),
          ),
        ],
      ),
    );
  }
}

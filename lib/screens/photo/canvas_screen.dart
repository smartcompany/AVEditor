import 'dart:async';
import 'dart:typed_data';
import 'dart:ui' as ui;

import 'package:aveditor/l10n/l10n_extensions.dart';
import 'package:aveditor/models/photo_edit.dart';
import 'package:aveditor/services/analytics_service.dart';
import 'package:aveditor/services/photo_render.dart';
import 'package:aveditor/theme/app_theme.dart';
import 'package:aveditor/widgets/photo_tool_ui.dart';
import 'package:flutter/material.dart';

/// Fits one photo into a chosen ratio; blur or a plain colour fills the rest.
class CanvasScreen extends StatefulWidget {
  const CanvasScreen({super.key, required this.photo});

  final Uint8List photo;

  @override
  State<CanvasScreen> createState() => _CanvasScreenState();
}

class _CanvasScreenState extends State<CanvasScreen>
    with AnalyticsScreen, PhotoSaveFlow {
  @override
  String get analyticsScreen => 'photo_canvas';

  @override
  String get photoTool => 'canvas';

  static const _ratios = [
    PhotoRatio.square,
    PhotoRatio.portrait45,
    PhotoRatio.story916,
    PhotoRatio.classic34,
    PhotoRatio.landscape169,
  ];

  ui.Image? _image;
  bool _failed = false;
  PhotoRatio _ratio = PhotoRatio.square;
  CanvasBackground _background = CanvasBackground.blur;
  double _scale = 1;

  @override
  void initState() {
    super.initState();
    unawaited(_load());
  }

  Future<void> _load() async {
    try {
      final image = await PhotoRender.decode(widget.photo);
      if (!mounted) {
        image.dispose();
        return;
      }
      setState(() => _image = image);
    } catch (_) {
      if (mounted) setState(() => _failed = true);
    }
  }

  @override
  void dispose() {
    _image?.dispose();
    super.dispose();
  }

  double get _aspect => _ratio.aspect ?? 1;

  void _paint(Canvas canvas, Size size, ui.Image image) {
    PhotoRender.paintCanvas(canvas, size, image, _background, scale: _scale);
  }

  Future<void> _save() => saveAndShare((_) async {
    final image = _image!;
    final size = PhotoRender.frameSize(_aspect);
    final picture = await PhotoRender.record(
      size,
      (canvas) => _paint(canvas, size, image),
    );
    try {
      return [await PhotoRender.encodeJpeg(picture)];
    } finally {
      picture.dispose();
    }
  });

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    final image = _image;
    return PhotoToolScaffold(
      title: l10n.photoToolCanvas,
      saving: saving,
      savingLabel: savingLabel,
      onSave: image == null ? null : () => unawaited(_save()),
      preview: _failed
          ? Text(l10n.photoLoadFailed, style: AppType.caption)
          : image == null
          ? const CircularProgressIndicator(strokeWidth: 2.5)
          : AspectRatio(
              aspectRatio: _aspect,
              child: CustomPaint(
                key: const Key('canvas-preview'),
                size: Size.infinite,
                painter: PhotoPreviewPainter(
                  draw: (c, s) => _paint(c, s, image),
                  version: Object.hash(_ratio, _background, _scale),
                ),
              ),
            ),
      controls: [
        PhotoOptionRow<PhotoRatio>(
          label: l10n.photoRatio,
          values: _ratios,
          selected: _ratio,
          labelOf: (r) => r.ratioLabel,
          onSelected: (r) => setState(() => _ratio = r),
        ),
        PhotoOptionRow<CanvasBackground>(
          label: l10n.photoBackground,
          values: CanvasBackground.values,
          selected: _background,
          labelOf: (b) => switch (b) {
            CanvasBackground.blur => l10n.photoBgBlur,
            CanvasBackground.white => l10n.photoBgWhite,
            CanvasBackground.black => l10n.photoBgBlack,
          },
          onSelected: (b) => setState(() => _background = b),
        ),
        PhotoSliderRow(
          label: l10n.photoSize,
          value: _scale,
          min: 0.6,
          max: 1,
          onChanged: (v) => setState(() => _scale = v),
        ),
      ],
    );
  }
}

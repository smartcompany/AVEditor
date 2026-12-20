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

/// Gap sizes as a fraction of the frame's short side.
enum CollageSpacing {
  none(0),
  thin(0.012),
  wide(0.03);

  const CollageSpacing(this.fraction);

  final double fraction;
}

/// Puts 2–9 photos into one picture.
class CollageScreen extends StatefulWidget {
  const CollageScreen({super.key, required this.photos});

  /// Picked photos (JPEG bytes), in pick order.
  final List<Uint8List> photos;

  @override
  State<CollageScreen> createState() => _CollageScreenState();
}

class _CollageScreenState extends State<CollageScreen>
    with AnalyticsScreen, PhotoSaveFlow {
  @override
  String get analyticsScreen => 'photo_collage';

  @override
  String get photoTool => 'collage';

  static const _ratios = [
    PhotoRatio.square,
    PhotoRatio.portrait45,
    PhotoRatio.story916,
    PhotoRatio.classic34,
    PhotoRatio.landscape169,
  ];

  List<ui.Image> _images = const [];
  late final List<CollageLayout> _layouts = collageLayoutsFor(
    widget.photos.length,
  );
  int _layoutIndex = 0;
  PhotoRatio _ratio = PhotoRatio.square;
  CollageSpacing _spacing = CollageSpacing.thin;
  bool _darkBackground = false;
  bool _rounded = false;

  /// Cell picked first when swapping two photos.
  int? _swapFrom;
  bool _failed = false;

  @override
  void initState() {
    super.initState();
    unawaited(_load());
  }

  Future<void> _load() async {
    try {
      final images = [
        for (final bytes in widget.photos)
          await PhotoRender.decode(bytes, maxSide: 1600),
      ];
      if (!mounted) {
        for (final i in images) {
          i.dispose();
        }
        return;
      }
      setState(() => _images = images);
    } catch (_) {
      if (mounted) setState(() => _failed = true);
    }
  }

  @override
  void dispose() {
    for (final image in _images) {
      image.dispose();
    }
    super.dispose();
  }

  CollageLayout get _layout => _layouts[_layoutIndex];

  double get _aspect => _ratio.aspect ?? 1;

  void _paint(Canvas canvas, Size size, List<ui.Image> images) {
    PhotoRender.paintCollage(
      canvas,
      size,
      images,
      _layout,
      spacing: _spacing.fraction,
      background: _darkBackground
          ? const Color(0xFF000000)
          : const Color(0xFFFFFFFF),
      cornerRadius: _rounded ? 0.02 : 0,
    );
  }

  void _onPreviewTap(Offset local, Size size) {
    final cells = PhotoRender.collageCells(
      size,
      _layout,
      spacing: _spacing.fraction,
    );
    final hit = cells.indexWhere((r) => r.contains(local));
    if (hit < 0) return;
    final from = _swapFrom;
    if (from == null) {
      setState(() => _swapFrom = hit);
      return;
    }
    setState(() {
      if (from != hit) {
        final images = List<ui.Image>.from(_images);
        final moved = images[from];
        images[from] = images[hit];
        images[hit] = moved;
        _images = images;
      }
      _swapFrom = null;
    });
  }

  Future<void> _save() => saveAndShare((_) async {
    final size = PhotoRender.frameSize(_aspect);
    final picture = await PhotoRender.record(
      size,
      (canvas) => _paint(canvas, size, _images),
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
    final ready = _images.length == widget.photos.length;
    return PhotoToolScaffold(
      title: l10n.photoToolCollage,
      saving: saving,
      savingLabel: savingLabel,
      onSave: ready ? () => unawaited(_save()) : null,
      preview: _failed
          ? Text(l10n.photoLoadFailed, style: AppType.caption)
          : !ready
          ? const CircularProgressIndicator(strokeWidth: 2.5)
          : AspectRatio(
              aspectRatio: _aspect,
              child: LayoutBuilder(
                builder: (context, box) {
                  final size = box.biggest;
                  final cells = PhotoRender.collageCells(
                    size,
                    _layout,
                    spacing: _spacing.fraction,
                  );
                  return GestureDetector(
                    key: const Key('collage-preview'),
                    onTapUp: (d) => _onPreviewTap(d.localPosition, size),
                    child: Stack(
                      children: [
                        CustomPaint(
                          size: size,
                          painter: PhotoPreviewPainter(
                            draw: (c, s) => _paint(c, s, _images),
                            version: Object.hash(
                              _layoutIndex,
                              _ratio,
                              _spacing,
                              _darkBackground,
                              _rounded,
                              Object.hashAll(_images),
                            ),
                          ),
                        ),
                        if (_swapFrom != null && _swapFrom! < cells.length)
                          Positioned.fromRect(
                            rect: cells[_swapFrom!],
                            child: IgnorePointer(
                              child: DecoratedBox(
                                decoration: BoxDecoration(
                                  border: Border.all(
                                    color: AppTheme.accent,
                                    width: 3,
                                  ),
                                ),
                              ),
                            ),
                          ),
                      ],
                    ),
                  );
                },
              ),
            ),
      controls: [
        Padding(
          padding: const EdgeInsets.only(bottom: AppSpace.s),
          child: Text(l10n.photoSwapHint, style: AppType.caption),
        ),
        if (_layouts.length > 1) _buildLayoutRow(l10n.photoLayout),
        PhotoOptionRow<PhotoRatio>(
          label: l10n.photoRatio,
          values: _ratios,
          selected: _ratio,
          labelOf: (r) => r.ratioLabel,
          onSelected: (r) => setState(() => _ratio = r),
        ),
        PhotoOptionRow<CollageSpacing>(
          label: l10n.photoSpacing,
          values: CollageSpacing.values,
          selected: _spacing,
          labelOf: (s) => switch (s) {
            CollageSpacing.none => l10n.photoSpacingNone,
            CollageSpacing.thin => l10n.photoSpacingThin,
            CollageSpacing.wide => l10n.photoSpacingWide,
          },
          onSelected: (s) => setState(() => _spacing = s),
        ),
        PhotoOptionRow<bool>(
          label: l10n.photoBackground,
          values: const [false, true],
          selected: _darkBackground,
          labelOf: (dark) => dark ? l10n.photoBgBlack : l10n.photoBgWhite,
          onSelected: (dark) => setState(() => _darkBackground = dark),
        ),
        PhotoOptionRow<bool>(
          label: l10n.photoCorners,
          values: const [false, true],
          selected: _rounded,
          labelOf: (round) =>
              round ? l10n.photoCornersRound : l10n.photoCornersSquare,
          onSelected: (round) => setState(() => _rounded = round),
        ),
      ],
    );
  }

  /// Small diagrams of each arrangement.
  Widget _buildLayoutRow(String label) {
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
              itemCount: _layouts.length,
              separatorBuilder: (_, _) => const SizedBox(width: AppSpace.m),
              itemBuilder: (context, i) {
                final selected = i == _layoutIndex;
                return GestureDetector(
                  key: ValueKey('collage-layout-$i'),
                  onTap: () => setState(() {
                    _layoutIndex = i;
                    _swapFrom = null;
                  }),
                  child: Center(
                    child: CustomPaint(
                      size: const Size(36, 36),
                      painter: _LayoutIconPainter(
                        _layouts[i],
                        color: selected ? AppTheme.accent : AppTheme.muted,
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

/// Outline of a collage arrangement for the picker.
class _LayoutIconPainter extends CustomPainter {
  _LayoutIconPainter(this.layout, {required this.color});

  final CollageLayout layout;
  final Color color;

  @override
  void paint(Canvas canvas, Size size) {
    final fill = Paint()..color = color;
    for (final cell in PhotoRender.collageCells(
      size,
      layout,
      spacing: 0.06,
    )) {
      canvas.drawRRect(
        RRect.fromRectAndRadius(cell, const Radius.circular(2)),
        fill,
      );
    }
  }

  @override
  bool shouldRepaint(_LayoutIconPainter old) =>
      old.layout != layout || old.color != color;
}

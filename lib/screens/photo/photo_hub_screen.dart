import 'dart:async';
import 'dart:io';
import 'dart:typed_data';

import 'package:aveditor/l10n/l10n_extensions.dart';
import 'package:aveditor/models/photo_edit.dart';
import 'package:aveditor/screens/photo/batch_edit_screen.dart';
import 'package:aveditor/screens/photo/canvas_screen.dart';
import 'package:aveditor/screens/gallery_picker_screen.dart';
import 'package:aveditor/screens/photo/collage_screen.dart';
import 'package:aveditor/services/analytics_service.dart';
import 'package:aveditor/services/media_concat_service.dart';
import 'package:aveditor/services/photo_tool_service.dart';
import 'package:aveditor/theme/app_theme.dart';
import 'package:aveditor/utils/error_props.dart';
import 'package:aveditor/utils/logged_snackbar.dart';
import 'package:aveditor/utils/pick_error_message.dart';
import 'package:desktop_drop/desktop_drop.dart';
import 'package:flutter/material.dart';
import 'package:path/path.dart' as p;

/// The photo tools from home: collage, canvas, batch edit. Each picks its
/// photos first, then opens the tool. On Mac a card opens the Finder panel
/// or takes image files dropped on it.
class PhotoHubScreen extends StatefulWidget {
  const PhotoHubScreen({super.key});

  @override
  State<PhotoHubScreen> createState() => _PhotoHubScreenState();
}

enum _PhotoTool { collage, canvas, batch }

class _PhotoHubScreenState extends State<PhotoHubScreen> with AnalyticsScreen {
  @override
  String get analyticsScreen => 'photo_hub';

  bool _picking = false;

  int _maxFor(_PhotoTool tool) => switch (tool) {
    _PhotoTool.collage => kCollageMaxPhotos,
    _PhotoTool.canvas => 1,
    _PhotoTool.batch => kBatchMaxPhotos,
  };

  Future<void> _open(_PhotoTool tool) async {
    if (_picking) return;
    final l10n = context.l10n;
    final analytics = AnalyticsService.instance;
    analytics.log('photo_tool_open', {'tool': tool.name});
    setState(() => _picking = true);
    List<Uint8List> photos;
    try {
      photos = await PhotoToolService.instance.pick(
        context,
        maxCount: _maxFor(tool),
        source: 'photo_${tool.name}',
      );
    } catch (e, st) {
      analytics.log('photo_pick_failed', {'tool': tool.name, ...errorProps(e)});
      if (mounted) {
        setState(() => _picking = false);
        showLoggedSnackBar(
          context,
          pickErrorMessage(l10n, e),
          error: e,
          stackTrace: st,
        );
      }
      return;
    }
    if (!mounted) return;
    setState(() => _picking = false);
    if (photos.isEmpty) {
      analytics.log('photo_pick_cancel', {'tool': tool.name});
      return;
    }
    analytics.log('photo_pick_done', {
      'tool': tool.name,
      'count': photos.length,
    });
    await _openWith(tool, photos);
  }

  /// Mac: image files dropped on a tool card (other files are ignored).
  Future<void> _onDrop(_PhotoTool tool, List<String> paths) async {
    if (_picking) return;
    final l10n = context.l10n;
    final images = paths
        .where(
          (path) => MediaConcatService.imageExtensions.contains(
            p.extension(path).toLowerCase(),
          ),
        )
        .take(_maxFor(tool))
        .toList();
    AnalyticsService.instance.log('photo_tool_drop', {
      'tool': tool.name,
      'files': paths.length,
      'images': images.length,
    });
    if (images.isEmpty) {
      showLoggedSnackBar(context, l10n.photoDropOnlyImages);
      return;
    }
    setState(() => _picking = true);
    final List<Uint8List> photos;
    try {
      photos = [for (final path in images) await File(path).readAsBytes()];
    } catch (e, st) {
      if (mounted) {
        setState(() => _picking = false);
        showLoggedSnackBar(
          context,
          l10n.photoLoadFailed,
          error: e,
          stackTrace: st,
        );
      }
      return;
    }
    if (!mounted) return;
    setState(() => _picking = false);
    await _openWith(tool, photos);
  }

  Future<void> _openWith(_PhotoTool tool, List<Uint8List> photos) async {
    final l10n = context.l10n;
    if (tool == _PhotoTool.collage && photos.length < kCollageMinPhotos) {
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text(l10n.photoCollageNeedMore(kCollageMinPhotos))),
      );
      return;
    }
    final Widget screen = switch (tool) {
      _PhotoTool.collage => CollageScreen(photos: photos),
      _PhotoTool.canvas => CanvasScreen(photo: photos.first),
      _PhotoTool.batch => BatchEditScreen(photos: photos),
    };
    await Navigator.of(
      context,
    ).push(MaterialPageRoute<void>(builder: (_) => screen));
  }

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    return Scaffold(
      appBar: AppBar(title: Text(l10n.photoEditTitle)),
      body: SafeArea(
        top: false,
        child: Stack(
          children: [
            ListView(
              padding: const EdgeInsets.all(AppSpace.page),
              children: [
                _ToolCard(
                  key: const Key('photo-tool-collage'),
                  icon: Icons.dashboard_outlined,
                  title: l10n.photoToolCollage,
                  body: l10n.photoToolCollageDesc,
                  onTap: () => unawaited(_open(_PhotoTool.collage)),
                  onDrop: (paths) =>
                      unawaited(_onDrop(_PhotoTool.collage, paths)),
                ),
                const SizedBox(height: AppSpace.m),
                _ToolCard(
                  key: const Key('photo-tool-canvas'),
                  icon: Icons.crop_portrait_rounded,
                  title: l10n.photoToolCanvas,
                  body: l10n.photoToolCanvasDesc,
                  onTap: () => unawaited(_open(_PhotoTool.canvas)),
                  onDrop: (paths) =>
                      unawaited(_onDrop(_PhotoTool.canvas, paths)),
                ),
                const SizedBox(height: AppSpace.m),
                _ToolCard(
                  key: const Key('photo-tool-batch'),
                  icon: Icons.tune_rounded,
                  title: l10n.photoToolBatch,
                  body: l10n.photoToolBatchDesc,
                  onTap: () => unawaited(_open(_PhotoTool.batch)),
                  onDrop: (paths) =>
                      unawaited(_onDrop(_PhotoTool.batch, paths)),
                ),
              ],
            ),
            if (_picking)
              const Positioned.fill(
                child: ColoredBox(
                  color: Color(0x66000000),
                  child: Center(child: CircularProgressIndicator()),
                ),
              ),
          ],
        ),
      ),
    );
  }
}

/// A photo tool. On Mac it shows "열기" (Finder panel) instead of a chevron,
/// and image files can be dropped on it.
class _ToolCard extends StatefulWidget {
  const _ToolCard({
    super.key,
    required this.icon,
    required this.title,
    required this.body,
    required this.onTap,
    required this.onDrop,
  });

  final IconData icon;
  final String title;
  final String body;
  final VoidCallback onTap;
  final void Function(List<String> paths) onDrop;

  @override
  State<_ToolCard> createState() => _ToolCardState();
}

class _ToolCardState extends State<_ToolCard> {
  bool _dragging = false;

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    final desktop = GalleryPickerScreen.usesFilePanel;
    final card = AnimatedContainer(
      duration: const Duration(milliseconds: 120),
      decoration: BoxDecoration(
        color: _dragging
            ? AppTheme.accent.withValues(alpha: 0.12)
            : AppTheme.surface,
        borderRadius: BorderRadius.circular(AppRadius.l),
        border: Border.all(
          color: _dragging ? AppTheme.accent : Colors.transparent,
          width: 2,
        ),
      ),
      child: Material(
        type: MaterialType.transparency,
        borderRadius: BorderRadius.circular(AppRadius.l),
        clipBehavior: Clip.antiAlias,
        child: InkWell(
          onTap: widget.onTap,
          child: Padding(
            padding: const EdgeInsets.all(AppSpace.l),
            child: Row(
              children: [
                Container(
                  width: 52,
                  height: 52,
                  decoration: BoxDecoration(
                    color: AppTheme.accent.withValues(alpha: 0.16),
                    borderRadius: BorderRadius.circular(AppRadius.m),
                  ),
                  child: Icon(widget.icon, color: AppTheme.accent, size: 28),
                ),
                const SizedBox(width: AppSpace.l),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(widget.title, style: AppType.headline),
                      const SizedBox(height: 2),
                      Text(widget.body, style: AppType.caption),
                      if (desktop) ...[
                        const SizedBox(height: 6),
                        Row(
                          children: [
                            const Icon(
                              Icons.file_download_outlined,
                              size: 16,
                              color: AppTheme.muted,
                            ),
                            const SizedBox(width: 4),
                            Flexible(
                              child: Text(
                                l10n.photoDropHint,
                                style: AppType.caption.copyWith(
                                  color: AppTheme.muted,
                                ),
                              ),
                            ),
                          ],
                        ),
                      ],
                    ],
                  ),
                ),
                const SizedBox(width: AppSpace.m),
                if (desktop)
                  OutlinedButton.icon(
                    onPressed: widget.onTap,
                    icon: const Icon(Icons.folder_open_rounded, size: 18),
                    label: Text(l10n.photoOpenFiles),
                  )
                else
                  const Icon(
                    Icons.chevron_right_rounded,
                    color: AppTheme.muted,
                  ),
              ],
            ),
          ),
        ),
      ),
    );
    if (!desktop) return card;
    return DropTarget(
      onDragEntered: (_) => setState(() => _dragging = true),
      onDragExited: (_) => setState(() => _dragging = false),
      onDragDone: (details) {
        setState(() => _dragging = false);
        widget.onDrop([for (final f in details.files) f.path]);
      },
      child: card,
    );
  }
}

import 'dart:io';

import 'package:aveditor/l10n/l10n_extensions.dart';
import 'package:aveditor/services/save_to_file_service.dart';
import 'package:aveditor/services/analytics_service.dart';
import 'package:aveditor/services/export_share_service.dart';
import 'package:aveditor/services/share_catalog_service.dart';
import 'package:aveditor/theme/app_theme.dart';
import 'package:aveditor/utils/error_props.dart';
import 'package:aveditor/utils/logged_snackbar.dart';
import 'package:aveditor/widgets/share_target_tile.dart';
import 'package:flutter/material.dart';

/// After a photo tool saves: the photos (already in the camera roll) and
/// the same share buttons as the video page, minus the video-only ones
/// (YouTube, TikTok): Facebook, Instagram, and 기타 (system share sheet).
class PhotoShareScreen extends StatefulWidget {
  const PhotoShareScreen({
    super.key,
    required this.paths,
    required this.tool,
    this.assetIds = const [],
    this.fromLibrary = false,
  });

  /// Home share of a photo already in the library: nothing was saved, so
  /// the "saved to album" line is hidden.
  final bool fromLibrary;

  final List<String> paths;
  final String tool;

  /// Photos ids of the saved images (iOS), for Instagram.
  final List<String> assetIds;

  @override
  State<PhotoShareScreen> createState() => _PhotoShareScreenState();
}

class _PhotoShareScreenState extends State<PhotoShareScreen>
    with AnalyticsScreen {
  @override
  String get analyticsScreen => 'photo_share';

  final _moreKey = GlobalKey();
  final _share = ExportShareService();
  int _page = 0;

  void _logTap(String target) {
    AnalyticsService.instance.log('share_target_tap', {
      'target': target,
      'photo': true,
      'tool': widget.tool,
      'count': widget.paths.length,
    });
  }

  Future<void> _onTarget(ShareTargetKind kind) async {
    _logTap(kind.name);
    final opened = switch (kind) {
      ShareTargetKind.instagram => await _share.sharePhotosToInstagram(
        widget.paths,
        assetIds: widget.assetIds,
      ),
      ShareTargetKind.facebook => await _share.sharePhotosToFacebook(
        widget.paths,
      ),
      _ => false,
    };
    AnalyticsService.instance.log('share_handoff', {
      'target': kind.name,
      'opened': opened,
      'photo': true,
    });
    if (!opened && mounted) {
      showLoggedSnackBar(context, context.l10n.shareAppMissing);
    }
  }

  Future<void> _saveToFile() async {
    _logTap('file');
    try {
      final saved = await const SaveToFileService().saveCopies(
        widget.paths,
        baseName: SaveToFileService.baseNameFor(DateTime.now()),
      );
      if (!saved || !mounted) return;
      showLoggedSnackBar(context, context.l10n.savedToFile);
    } catch (e, st) {
      if (!mounted) return;
      showLoggedSnackBar(
        context,
        context.l10n.saveToFileFailed,
        error: e,
        stackTrace: st,
      );
    }
  }

  Future<void> _shareMore() async {
    _logTap('more');
    final box = _moreKey.currentContext?.findRenderObject() as RenderBox?;
    final origin = box == null
        ? null
        : box.localToGlobal(Offset.zero) & box.size;
    try {
      await _share.sharePhotos(widget.paths, origin: origin);
    } catch (e, st) {
      AnalyticsService.instance.log('share_open_failed', {
        'tool': widget.tool,
        ...errorProps(e),
      });
      if (!mounted) return;
      showLoggedSnackBar(
        context,
        context.l10n.photoSaveFailed,
        error: e,
        stackTrace: st,
      );
    }
  }

  String _label(ShareTargetKind kind) {
    final language = Localizations.localeOf(context).languageCode;
    final fallback = shareTargetFallbackLabel(kind);
    for (final target in ShareCatalogService.current ?? const <ShareTarget>[]) {
      if (target.kind == kind) return target.labelFor(language, fallback);
    }
    return fallback;
  }

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    final count = widget.paths.length;
    return Scaffold(
      appBar: AppBar(
        // Back: the tool screen as it was. Done: home.
        title: Text(l10n.photoShareTitle),
        actions: [
          TextButton(
            key: const Key('photo-share-done'),
            onPressed: () =>
                Navigator.of(context).popUntil((route) => route.isFirst),
            child: Text(l10n.photoDone),
          ),
        ],
      ),
      body: SafeArea(
        top: false,
        child: Column(
          children: [
            Expanded(
              child: PageView.builder(
                itemCount: count,
                onPageChanged: (i) => setState(() => _page = i),
                itemBuilder: (context, i) => Padding(
                  padding: const EdgeInsets.all(AppSpace.l),
                  child: Center(
                    child: ClipRRect(
                      borderRadius: BorderRadius.circular(AppRadius.m),
                      child: Image.file(
                        File(widget.paths[i]),
                        fit: BoxFit.contain,
                      ),
                    ),
                  ),
                ),
              ),
            ),
            if (count > 1)
              Padding(
                padding: const EdgeInsets.only(bottom: AppSpace.s),
                child: Text('${_page + 1} / $count', style: AppType.caption),
              ),
            Padding(
              padding: const EdgeInsets.fromLTRB(
                AppSpace.page,
                AppSpace.s,
                AppSpace.page,
                AppSpace.l,
              ),
              child: Column(
                children: [
                  if (!widget.fromLibrary) ...[
                    Row(
                      mainAxisAlignment: MainAxisAlignment.center,
                      children: [
                        const Icon(
                          Icons.check_circle_rounded,
                          color: AppTheme.accent,
                          size: 20,
                        ),
                        const SizedBox(width: AppSpace.s),
                        Text(
                          Platform.isMacOS
                              ? l10n.photoSavedToFileTitle
                              : l10n.photoSavedTitle,
                          style: AppType.headline,
                        ),
                        const SizedBox(width: AppSpace.s),
                        Text(
                          l10n.photoSavedCount(count),
                          style: AppType.caption,
                        ),
                      ],
                    ),
                    const SizedBox(height: AppSpace.l),
                  ],
                  if (Platform.isMacOS)
                    // No Instagram / Facebook app on Mac to hand photos to.
                    ShareTargetTile(
                      key: const ValueKey('photo-share-file'),
                      label: l10n.saveToFile,
                      glyph: const Icon(
                        Icons.save_alt_rounded,
                        size: 28,
                        color: AppTheme.ink,
                      ),
                      onTap: _saveToFile,
                    )
                  else
                    Row(
                      children: [
                        for (final kind in const [
                          ShareTargetKind.facebook,
                          ShareTargetKind.instagram,
                        ]) ...[
                          if (kind != ShareTargetKind.facebook)
                            const SizedBox(width: 10),
                          Expanded(
                            child: ShareTargetTile(
                              key: ValueKey('photo-share-${kind.name}'),
                              label: _label(kind),
                              glyph: shareTargetGlyph(kind, size: 28),
                              onTap: () => _onTarget(kind),
                            ),
                          ),
                        ],
                      ],
                    ),
                  const SizedBox(height: 10),
                  ShareTargetTile(
                    key: _moreKey,
                    label: l10n.shareMore,
                    glyph: const Icon(
                      Icons.more_horiz_rounded,
                      size: 28,
                      color: AppTheme.ink,
                    ),
                    onTap: _shareMore,
                  ),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }
}

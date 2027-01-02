import 'dart:async';
import 'dart:io';

import 'package:aveditor/services/analytics_service.dart';
import 'package:aveditor/utils/error_props.dart';
import 'package:aveditor/utils/export_usage.dart';
import 'package:aveditor/widgets/icloud_download_dialog.dart';
import 'package:aveditor/l10n/app_localizations.dart';
import 'package:aveditor/l10n/l10n_extensions.dart';
import 'package:aveditor/models/video_project.dart';
import 'package:aveditor/screens/tiktok_upload_screen.dart';
import 'package:aveditor/screens/youtube_upload_screen.dart';
import 'package:aveditor/services/app_settings_service.dart';
import 'package:aveditor/services/export_save_service.dart';
import 'package:aveditor/services/export_service.dart';
import 'package:aveditor/services/export_share_service.dart';
import 'package:aveditor/services/native_video_engine.dart';
import 'package:aveditor/services/project_storage_service.dart';
import 'package:aveditor/services/retention_notification_service.dart';
import 'package:aveditor/services/save_to_file_service.dart';
import 'package:aveditor/services/review_prompt_service.dart';
import 'package:aveditor/services/share_catalog_service.dart';
import 'package:aveditor/services/video_frame_grab.dart';
import 'package:aveditor/services/video_import_service.dart';
import 'package:aveditor/services/video_probe_service.dart';
import 'package:aveditor/theme/app_theme.dart';
import 'package:aveditor/widgets/share_target_tile.dart';
import 'package:aveditor/utils/logged_snackbar.dart';
import 'package:aveditor/widgets/video_thumbnail_scrubber.dart';
import 'package:flutter/material.dart';
import 'package:path/path.dart' as p;
import 'package:video_player/video_player.dart';

/// Share destinations after encode.
///
/// When [preparedExportPath] is set (export already finished in the editor),
/// skips the encode stage and opens the share UI immediately.
///
/// [ExportShareScreen.pickFromAlbum] opens the same share UI empty so the user
/// can choose a video from Photos first (home “share my content”).
class ExportShareScreen extends StatefulWidget {
  const ExportShareScreen({
    super.key,
    required this.project,
    this.preparedExportPath,
    this.savedFilePath,
    this.fileSaveFailed = false,
  }) : pickFromAlbum = false,
       albumVideoPath = null,
       albumAssetId = null;

  /// Same destinations as post-export share; user picks the video from album.
  const ExportShareScreen.pickFromAlbum({super.key})
    : project = null,
      preparedExportPath = null,
      savedFilePath = null,
      fileSaveFailed = false,
      pickFromAlbum = true,
      albumVideoPath = null,
      albumAssetId = null;

  /// Album share with the video already chosen (home share picks first).
  /// Tapping the preview still picks another video.
  const ExportShareScreen.albumVideo({
    super.key,
    required String path,
    String? libraryAssetId,
  }) : project = null,
       preparedExportPath = null,
       savedFilePath = null,
       fileSaveFailed = false,
       pickFromAlbum = true,
       albumVideoPath = path,
       albumAssetId = libraryAssetId;

  /// Video picked before this screen opened ([ExportShareScreen.albumVideo]).
  final String? albumVideoPath;

  /// Its Photos id (iOS), for the SNS hand-offs.
  final String? albumAssetId;

  final VideoProject? project;

  /// Absolute path of a finished export. Null → encode here (legacy), unless
  /// [pickFromAlbum] is true.
  final String? preparedExportPath;

  /// Mac: where the export was saved (the place picked before exporting).
  final String? savedFilePath;

  /// Mac: the export finished but could not be written to the picked place.
  final bool fileSaveFailed;

  final bool pickFromAlbum;

  @override
  State<ExportShareScreen> createState() => _ExportShareScreenState();
}

class _ExportShareScreenState extends State<ExportShareScreen>
    with AnalyticsScreen {
  @override
  String get analyticsScreen => 'share';

  final _export = ExportService();
  final _save = ExportSaveService();
  final _settings = const AppSettingsService();
  final _catalog = ShareCatalogService();
  final _share = ExportShareService();
  final _projects = const ProjectStorageService();
  final _import = VideoImportService();
  final _probe = const VideoProbeService();

  double _progress = 0;
  var _cancelled = false;
  String? _thumbPath;
  String? _exportedPath;

  /// First frame of [_exportedPath], handed to the upload screens so they
  /// need no video player of their own (decoders are scarce on low-end
  /// Android phones).
  Future<String?>? _coverFrame;
  String? _error;
  var _savedToAlbum = false;
  var _savingToAlbum = false;

  /// Mac: the user's own copy of the video, shown with "show in Finder".
  late String? _savedFilePath = widget.savedFilePath;
  late bool _fileSaveFailed = widget.fileSaveFailed;
  var _pickingAlbum = false;

  /// iOS Photos asset id of the saved export, for handing to Instagram.
  String? _photosAssetId;
  // Server-driven; loaded in the background (never blocks the preview).
  List<ShareTarget> _targets = ShareCatalogService.current ?? const [];
  bool _catalogLoading = false;
  bool _catalogFailed = false;
  // Until the first catalog answer (list or failure) the share UI stays on a
  // spinner, so the page draws once with the grid instead of popping it in.
  bool _catalogPending = ShareCatalogService.current == null;
  VideoPlayerController? _player;

  /// A video that became ready while the app was away plays on coming back.
  late final _lifecycle = AppLifecycleListener(onResume: _maybeAutoPlay);

  /// Project for YouTube / thumbs. Album-pick fills this after a video is chosen.
  late VideoProject _project;

  /// True while a pre-exported file is loading into the share UI (no encode stage).
  late final bool _fromPrepared;
  late final bool _fromAlbumPick;
  var _preparingShareUi = false;

  @override
  void initState() {
    super.initState();
    // The editor is hidden: give its decoders to this screen's players
    // (and the upload screens pushed from here).
    unawaited(NativeVideoEngine.instance.holdPreviewDecoders(true));
    _lifecycle;
    _share.onFacebookResult = _onFacebookResult;
    _share.onTikTokResult = _onTikTokResult;
    _fromAlbumPick = widget.pickFromAlbum;
    _project =
        widget.project ??
        VideoProject(
          id: '_album_share',
          sourcePath: '',
          duration: Duration.zero,
        );
    final prepared = widget.preparedExportPath?.trim();
    _fromPrepared = prepared != null && prepared.isNotEmpty;
    _preparingShareUi = _fromPrepared;
    // Defer past initState — context.l10n / InheritedWidgets are not ready yet.
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted) return;
      if (_fromPrepared) {
        unawaited(_openPrepared(prepared!));
      } else if (_fromAlbumPick && widget.albumVideoPath != null) {
        unawaited(
          _openAlbumVideo((
            path: widget.albumVideoPath!,
            libraryAssetId: widget.albumAssetId,
          )),
        );
      } else if (_fromAlbumPick) {
        unawaited(_warmCatalog());
      } else {
        unawaited(_run());
      }
    });
  }

  /// Fetches the share list without blocking the preview. On failure the
  /// grid area shows "no connection" + retry (see [_buildCatalogOffline]).
  Future<void> _warmCatalog() async {
    if (_catalogLoading) return;
    if (ShareCatalogService.current != null) {
      setState(() {
        _targets = ShareCatalogService.current!;
        _catalogFailed = false;
        _catalogPending = false;
      });
      return;
    }
    // Retry keeps the offline row visible (its button spins) — no flicker.
    setState(() => _catalogLoading = true);
    final targets = await _catalog.load();
    if (!mounted) return;
    setState(() {
      _catalogLoading = false;
      _catalogPending = false;
      _catalogFailed = targets == null;
      if (targets != null) _targets = targets;
    });
    _maybeAutoPlay();
  }

  Future<void> _pickAlbumVideo() async {
    if (_pickingAlbum) return;
    setState(() {
      _pickingAlbum = true;
      _error = null;
    });
    try {
      final picked = await _import.pickSingleVideoFromGallery(context);
      if (!mounted) return;
      if (picked == null) {
        setState(() => _pickingAlbum = false);
        return;
      }
      await _openAlbumVideo(picked);
    } catch (error, stack) {
      debugPrint('[ExportShare] album pick failed: $error\n$stack');
      AnalyticsService.instance.log('album_pick_failed', errorProps(error));
      if (!mounted) return;
      setState(() {
        _pickingAlbum = false;
        _preparingShareUi = false;
        _error = error.toString();
      });
    }
  }

  /// Shows [picked] (a library video) in the share UI.
  Future<void> _openAlbumVideo(
    ({String path, String? libraryAssetId}) picked,
  ) async {
    try {
      final project = await _projectForOriginalVideo(picked.path);
      if (!mounted) return;
      setState(() {
        _pickingAlbum = false;
        _preparingShareUi = true;
        _exportedPath = null;
        _savedFilePath = null;
        _fileSaveFailed = false;
        _error = null;
        _project = project;
        // Same hand-off as after export: SNS targets use the Photos asset.
        _photosAssetId = picked.libraryAssetId;
      });
      await _openPrepared(picked.path);
    } catch (error, stack) {
      debugPrint('[ExportShare] album pick failed: $error\n$stack');
      AnalyticsService.instance.log('album_pick_failed', errorProps(error));
      if (!mounted) return;
      setState(() {
        _pickingAlbum = false;
        _preparingShareUi = false;
        _error = error.toString();
      });
    }
  }

  /// Album / re-share path: treat the picked file as a one-clip project so
  /// YouTube thumbnail scrubbing matches the post-export flow (original media).
  Future<VideoProject> _projectForOriginalVideo(String path) async {
    var duration = await _probe.readDuration(path) ?? Duration.zero;
    if (duration <= Duration.zero) {
      final probePlayer = VideoPlayerController.file(File(path));
      try {
        await probePlayer.initialize();
        duration = probePlayer.value.duration;
      } catch (error, stack) {
        debugPrint('[ExportShare] duration probe failed: $error\n$stack');
      } finally {
        await probePlayer.dispose();
      }
    }
    if (duration <= Duration.zero) {
      duration = const Duration(seconds: 1);
    }
    return VideoProject(
      id: '_album_share',
      sourcePath: path,
      duration: duration,
    );
  }

  Future<void> _openPrepared(String path) async {
    unawaited(_warmCatalog());
    unawaited(_loadThumb());
    try {
      if (!_fromAlbumPick) {
        unawaited(_projects.markExported(_project.id));
        unawaited(RetentionNotificationService.instance.cancelDraftAbandon());
        if (mounted) {
          final l10n = context.l10n;
          unawaited(
            RetentionNotificationService.instance.scheduleShareNudge(
              projectId: _project.id,
              title: l10n.pushShareTitle,
              body: l10n.pushShareBody,
            ),
          );
        }
      }
      final player = VideoPlayerController.file(File(path));
      await player.initialize();
      // Play once; at the end the play button returns (tap restarts).
      await player.setLooping(false);
      if (!mounted) {
        await player.dispose();
        return;
      }
      // Prefer player duration when probe was short/wrong (album share).
      final played = player.value.duration;
      if (_fromAlbumPick &&
          played > Duration.zero &&
          (_project.duration - played).abs() >
              const Duration(milliseconds: 250)) {
        _project = VideoProject(
          id: '_album_share',
          sourcePath: path,
          duration: played,
        );
      }
      final previous = _player;
      setState(() {
        _exportedPath = path;
        _coverFrame = null;
        _player = player;
        _progress = 1;
        _preparingShareUi = false;
        _error = null;
        // Already from Photos — don't claim "saved" or duplicate the asset.
        if (_fromAlbumPick) _savedToAlbum = false;
      });
      await previous?.dispose();
      _autoPlayed = false; // a newly picked album video plays once too
      _maybeAutoPlay();
      // Gallery save belongs with the share screen so the status line is true.
      if (!_fromAlbumPick) {
        unawaited(_saveToAlbumIfNeeded());
      }
    } catch (error, stack) {
      debugPrint('[ExportShare] prepared open failed: $error\n$stack');
      AnalyticsService.instance.log('share_open_failed', errorProps(error));
      if (!mounted) return;
      setState(() {
        _error = error.toString();
        _preparingShareUi = false;
      });
    }
  }

  void _onTikTokResult(String status, String? message) {
    if (!mounted) return;
    final l10n = context.l10n;
    const app = 'TikTok';
    final text = switch (status) {
      'posted' => l10n.shareAppPosted(app),
      'cancelled' => l10n.shareAppCancelled(app),
      _ => l10n.shareAppFailed(app, message ?? ''),
    };
    showLoggedSnackBar(
      context,
      text,
      error: status == 'failed' ? (message ?? status) : null,
      duration: Duration(seconds: status == 'failed' ? 8 : 3),
    );
  }

  void _onFacebookResult(String status, String? message) {
    if (!mounted) return;
    final l10n = context.l10n;
    final text = switch (status) {
      'posted' => l10n.shareFacebookPosted,
      'cancelled' => l10n.shareFacebookCancelled,
      _ => l10n.shareFacebookFailed(message ?? ''),
    };
    showLoggedSnackBar(
      context,
      text,
      error: status == 'failed' ? (message ?? status) : null,
      duration: Duration(seconds: status == 'failed' ? 8 : 3),
    );
  }

  @override
  void dispose() {
    _lifecycle.dispose();
    _player?.dispose();
    unawaited(NativeVideoEngine.instance.holdPreviewDecoders(false));
    super.dispose();
  }

  Future<String?> _exportCover() {
    final path = _exportedPath;
    if (path == null) return Future.value();
    return _coverFrame ??= () async {
      try {
        return await const VideoFrameGrab().jpegFile(
          video: path,
          maxHeight: 640,
          quality: 85,
        );
      } catch (error, stack) {
        debugPrint('[ExportShare] 커버 프레임 실패: $error\n$stack');
        return null;
      }
    }();
  }

  Future<void> _loadThumb() async {
    final source = _project.sourcePath.trim();
    if (source.isEmpty) return;
    final segments = _project.segments;
    final timeMs = segments.isEmpty
        ? 0
        : segments.first.start.inMilliseconds +
              segments.first.sourceDuration.inMilliseconds ~/ 2;
    try {
      final path = await const VideoFrameGrab().jpegFile(
        video: source,
        timeMs: timeMs,
        maxHeight: 1280,
        quality: 85,
      );
      if (!mounted || path == null) return;
      setState(() => _thumbPath = path);
    } catch (error, stack) {
      debugPrint('[ExportShare] 썸네일 실패: $error\n$stack');
    }
  }

  Future<void> _run() async {
    unawaited(_warmCatalog());
    unawaited(_loadThumb());
    try {
      final quality = await _settings.getExportQualityProfile();
      debugPrint('[ExportShare] 내보내기 시작 quality=${quality.name}');
      final started = DateTime.now();
      AnalyticsService.instance.log('export_started', {
        'quality': quality.name,
        ...await exportSourceProps(_project),
      });
      final path = await _export.exportToFile(
        _project,
        quality: quality,
        onProgress: (value) {
          final next = value.clamp(0.0, 1.0);
          if (!mounted) return;
          if ((next - _progress).abs() < 0.01 && next < 1) return;
          setState(() => _progress = next);
        },
      );
      debugPrint('[ExportShare] 내보내기 완료 path=$path');
      AnalyticsService.instance.log('export_completed', {
        'seconds': DateTime.now().difference(started).inSeconds,
      });
      unawaited(_projects.markExported(_project.id));
      unawaited(_settings.markVideoExported());
      unawaited(RetentionNotificationService.instance.cancelDraftAbandon());
      // Priority 2: nudge to share if they leave without posting.
      if (mounted) {
        final l10n = context.l10n;
        unawaited(
          RetentionNotificationService.instance.scheduleShareNudge(
            projectId: _project.id,
            title: l10n.pushShareTitle,
            body: l10n.pushShareBody,
          ),
        );
      }
      if (_cancelled || !mounted) return;
      final player = VideoPlayerController.file(File(path));
      await player.initialize();
      // Play once; at the end the play button returns (tap restarts).
      await player.setLooping(false);
      if (!mounted) {
        await player.dispose();
        return;
      }
      setState(() {
        _exportedPath = path;
        _player = player;
        _progress = 1;
      });
      _maybeAutoPlay();
      unawaited(_saveToAlbumIfNeeded());
    } catch (error, stack) {
      final cancelled =
          _cancelled ||
          error.toString().contains('export_cancelled') ||
          error.toString().contains('save_cancelled');
      if (cancelled) {
        debugPrint('[ExportShare] 내보내기 취소됨');
        return;
      }
      debugPrint('[ExportShare] 실패: $error\n$stack');
      AnalyticsService.instance.log('export_failed', {...errorProps(error)});
      if (!mounted) return;
      setState(() => _error = error.toString());
    }
  }

  /// Asks for a store rating once this page has fully closed: it must not get
  /// in the way of sharing. Only after a real export.
  Future<void> _askForReviewAfterClose() async {
    if (_fromAlbumPick || _error != null || _exportedPath == null) return;
    // Not right after the video failed to reach Photos (Mac has none).
    if (!Platform.isMacOS && !_savedToAlbum) return;
    final route = ModalRoute.of(context);
    if (route == null) return;
    await route.completed;
    await ReviewPromptService.instance.maybeAsk();
  }

  bool _autoPlayed = false;

  /// Plays once as soon as the share page is actually on screen (player
  /// ready and the spinner gone). Ends on the play button (no looping).
  /// Never while the app is away: that was sound out of nowhere.
  void _maybeAutoPlay() {
    final player = _player;
    if (_autoPlayed || !mounted || _catalogPending) return;
    final away = switch (WidgetsBinding.instance.lifecycleState) {
      null || AppLifecycleState.resumed => false,
      // A Mac window behind another one is still on screen.
      AppLifecycleState.inactive => !Platform.isMacOS,
      _ => true,
    };
    if (away) return;
    if (player == null || !player.value.isInitialized) return;
    _autoPlayed = true;
    unawaited(player.play());
  }

  Future<void> _togglePlay() async {
    final player = _player;
    if (player == null || !player.value.isInitialized) return;
    final value = player.value;
    if (value.isPlaying) {
      await player.pause();
    } else {
      final atEnd =
          value.duration > Duration.zero &&
          value.position >= value.duration - const Duration(milliseconds: 150);
      if (atEnd) await player.seekTo(Duration.zero);
      await player.play();
    }
    if (mounted) setState(() {});
  }

  Future<bool> _saveToAlbumIfNeeded() async {
    final path = _exportedPath;
    if (path == null || _savingToAlbum) return false;
    if (_savedToAlbum) return true;
    // Mac has no camera roll: nothing is saved until "Save to file" is
    // tapped, and the uploads read the exported file directly.
    if (Platform.isMacOS) return true;
    // Album-picked videos are already in Photos; the picker supplied their
    // asset id, so there is nothing to save.
    if (_fromAlbumPick) return true;
    setState(() => _savingToAlbum = true);
    try {
      final assetId = await _save.saveExportedVideo(path);
      if (!mounted) return false;
      setState(() {
        _savedToAlbum = true;
        _photosAssetId = assetId;
      });
      debugPrint('[ExportShare] 앨범 저장 완료');
      AnalyticsService.instance.log('album_saved');
      return true;
    } catch (error, stack) {
      if (error.toString().contains('save_cancelled')) {
        debugPrint('[ExportShare] 앨범 저장 취소');
        AnalyticsService.instance.log('album_save_failed', {
          'reason': 'cancelled',
        });
        return false;
      }
      debugPrint('[ExportShare] 앨범 저장 실패: $error\n$stack');
      AnalyticsService.instance.log('album_save_failed', {
        'reason': error.toString().contains('photos_permission_denied')
            ? 'permission'
            : 'error',
      });
      if (!mounted) return false;
      final message = error.toString();
      final text = message.contains('photos_permission_denied')
          ? context.l10n.permissionPhotosDenied
          : context.l10n.exportFailedWithMessage(message);
      showLoggedSnackBar(context, text, error: error, stackTrace: stack);
      return false;
    } finally {
      if (mounted) setState(() => _savingToAlbum = false);
    }
  }

  Future<void> _onTarget(ShareTarget target) async {
    final path = _exportedPath;
    if (path == null) return;
    AnalyticsService.instance.log('share_target_tap', {
      'target': target.kind.name,
    });
    unawaited(RetentionNotificationService.instance.cancelShareNudge());
    await _player?.pause();
    if (!await _saveToAlbumIfNeeded() || !mounted) return;
    // YouTube: in-app API upload (no iOS share sheet — YouTube has no
    // public scheme to open Shorts create with a local file attached).
    if (target.kind == ShareTargetKind.youtube) {
      final cover = await _exportCover();
      if (!mounted) return;
      await Navigator.of(context).push(
        MaterialPageRoute<void>(
          builder: (_) => YouTubeUploadScreen(
            project: _project,
            preparedExportPath: path,
            previewImagePath: cover,
            videoDuration: _player?.value.duration,
          ),
        ),
      );
      return;
    }
    if (target.kind == ShareTargetKind.tiktok) {
      if (!mounted) return;
      // Direct Post form; the TikTok app hand-off stays as a fallback.
      await Navigator.of(context).push(
        MaterialPageRoute<void>(
          builder: (_) => TikTokUploadScreen(
            videoPath: path,
            project: _project,
            onFinishInApp: () => _shareToTikTokApp(path),
            videoDuration: _player?.value.duration,
          ),
        ),
      );
      return;
    }
    final opened = switch (target.kind) {
      ShareTargetKind.instagram => await _share.shareToInstagram(
        path: path,
        photosAssetId: _photosAssetId,
      ),
      ShareTargetKind.tiktok => await _share.shareToTikTok(
        path,
        photosAssetId: _photosAssetId,
      ),
      ShareTargetKind.facebook => await _share.shareToFacebook(
        path,
        photosAssetId: _photosAssetId,
      ),
      ShareTargetKind.youtube => false,
    };
    AnalyticsService.instance.log('share_handoff', {
      'target': target.kind.name,
      'opened': opened,
    });
    if (!opened && mounted) {
      showLoggedSnackBar(context, context.l10n.shareAppMissing);
    }
    if (opened && Platform.isMacOS && mounted) {
      showLoggedSnackBar(context, context.l10n.shareWebDragHint);
    }
  }

  Future<void> _shareToTikTokApp(String path) async {
    final opened = await _share.shareToTikTok(
      path,
      photosAssetId: _photosAssetId,
    );
    if (!opened && mounted) {
      showLoggedSnackBar(context, context.l10n.shareAppMissing);
    }
    if (opened && Platform.isMacOS && mounted) {
      showLoggedSnackBar(context, context.l10n.shareWebDragHint);
    }
  }

  static const _macHidden = {
    ShareTargetKind.instagram,
    ShareTargetKind.facebook,
  };

  Future<void> _saveToFile() async {
    final path = _exportedPath;
    if (path == null) return;
    AnalyticsService.instance.log('share_target_tap', {'target': 'file'});
    await _player?.pause();
    try {
      final place = await const SaveToFileService().pickPlace(
        baseName: SaveToFileService.baseNameFor(DateTime.now()),
        extension: p.extension(path),
      );
      if (place == null) return;
      await File(path).copy(place);
      if (!mounted) return;
      setState(() {
        _savedFilePath = place;
        _fileSaveFailed = false;
      });
      AnalyticsService.instance.log('share_handoff', {
        'target': 'file',
        'opened': true,
      });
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
    final path = _exportedPath;
    if (path == null) return;
    AnalyticsService.instance.log('share_more_tap');
    unawaited(RetentionNotificationService.instance.cancelShareNudge());
    await _player?.pause();
    if (!await _saveToAlbumIfNeeded() || !mounted) return;
    await _share.shareFile(path);
  }

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    final ready = _exportedPath != null && _error == null;
    // Prepared exports already finished encode in the editor — never show the
    // old conversion progress flash while the share player boots.
    final showShareChrome = ready || _fromPrepared || _fromAlbumPick;
    final title = showShareChrome ? l10n.shareContentTitle : l10n.exporting;

    return PopScope(
      onPopInvokedWithResult: (didPop, _) {
        if (!didPop) return;
        unawaited(_askForReviewAfterClose());
        if (ready || _fromPrepared || _fromAlbumPick) return;
        _cancelExportWork();
      },
      child: Scaffold(
        backgroundColor: AppTheme.background,
        appBar: AppBar(
          backgroundColor: AppTheme.background,
          title: Text(title),
          actions: [
            if (ready)
              IconButton(
                onPressed: _shareMore,
                tooltip: l10n.shareMore,
                icon: const Icon(Icons.ios_share),
              ),
          ],
        ),
        // Edge-to-edge: keep the share list clear of the system nav bar.
        body: SafeArea(
          top: false,
          child: _fromAlbumPick
              ? (_preparingShareUi || _catalogPending
                    ? const Center(
                        child: SizedBox(
                          width: 28,
                          height: 28,
                          child: CircularProgressIndicator(strokeWidth: 2.5),
                        ),
                      )
                    : _buildSaved(l10n))
              : ready && !_catalogPending
              ? _buildSaved(l10n)
              : _error != null
              ? _buildError(l10n)
              // Player ready but share list still loading → keep the spinner.
              : _preparingShareUi || ready
              ? const Center(
                  child: SizedBox(
                    width: 28,
                    height: 28,
                    child: CircularProgressIndicator(strokeWidth: 2.5),
                  ),
                )
              : _buildProgress(),
        ),
      ),
    );
  }

  void _cancelExportWork() {
    if (_cancelled || _exportedPath != null) return;
    _cancelled = true;
    debugPrint('[ExportShare] 내보내기 취소');
    unawaited(NativeVideoEngine.instance.cancelExport());
  }

  Widget _buildProgress() {
    return Center(
      child: _ConversionStage(thumbPath: _thumbPath, progress: _progress),
    );
  }

  Widget _buildError(AppLocalizations l10n) {
    final message = _error ?? '';
    final text = message.contains('photos_permission_denied')
        ? l10n.permissionPhotosDenied
        : message == ICloudDownloadFailed.code
        ? l10n.icloudDownloadFailed
        : message.contains('export_file_missing') ||
              message.contains('export_file_empty')
        ? l10n.exportFailed
        : l10n.exportFailedRetry;
    return Center(
      child: SingleChildScrollView(
        padding: const EdgeInsets.all(24),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Text(text, textAlign: TextAlign.center),
            const SizedBox(height: 16),
            TextButton(
              onPressed: () => Navigator.of(context).pop(),
              child: Text(l10n.cancel),
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildSaved(AppLocalizations l10n) {
    final language = Localizations.localeOf(context).languageCode;
    final ready = _exportedPath != null && _error == null;
    final buttons = [
      for (final target in _targets)
        // Mac: no Instagram / Facebook app to hand to → "save to file".
        if (!(Platform.isMacOS && _macHidden.contains(target.kind)))
          ShareTargetTile(
            label: target.labelFor(
              language,
              shareTargetFallbackLabel(target.kind),
            ),
            subtitle: _shareSubtitle(l10n, target.kind),
            glyph: shareTargetGlyph(target.kind, size: 28),
            onTap: ready ? () => _onTarget(target) : () {},
            enabled: ready,
          ),
      if (Platform.isMacOS)
        ShareTargetTile(
          label: l10n.saveToFile,
          glyph: const Icon(
            Icons.save_alt_rounded,
            size: 28,
            color: AppTheme.ink,
          ),
          onTap: ready ? _saveToFile : () {},
          enabled: ready,
        ),
    ];

    return Padding(
      padding: const EdgeInsets.fromLTRB(
        AppSpace.page,
        AppSpace.xs,
        AppSpace.page,
        AppSpace.l,
      ),
      child: Column(
        children: [
          // Preview + scrubber: in album mode, tap either to (re)pick.
          Expanded(child: _buildPlayer(l10n)),
          const SizedBox(height: 18),
          _buildScrubberArea(l10n),
          if (_savedToAlbum) ...[
            const SizedBox(height: 12),
            _SavedToDeviceLine(label: l10n.savedToDevice),
          ],
          if (_savedFilePath case final saved?) ...[
            const SizedBox(height: 12),
            _SavedToDeviceLine(
              label: l10n.savedAsFile(p.basename(saved)),
              actionLabel: l10n.showInFinder,
              onAction: () => unawaited(_share.revealInFinder([saved])),
            ),
          ] else if (_fileSaveFailed) ...[
            const SizedBox(height: 12),
            Text(
              l10n.exportFileSaveFailed,
              textAlign: TextAlign.center,
              style: TextStyle(fontSize: 13, color: AppTheme.danger),
            ),
          ],
          if (_fromAlbumPick && _error != null) ...[
            const SizedBox(height: 12),
            Text(
              _error == ICloudDownloadFailed.code
                  ? l10n.icloudDownloadFailed
                  : l10n.exportFailedRetry,
              textAlign: TextAlign.center,
              style: TextStyle(fontSize: 13, color: AppTheme.danger),
            ),
          ],
          const SizedBox(height: 16),
          if (_targets.isEmpty && _catalogFailed) _buildCatalogOffline(l10n),
          // Equal-weight 2×2 share grid (no YouTube-primary CTA).
          for (var i = 0; i < buttons.length; i += 2) ...[
            if (i > 0) const SizedBox(height: 10),
            Row(
              children: [
                Expanded(child: buttons[i]),
                const SizedBox(width: 10),
                Expanded(
                  child: i + 1 < buttons.length
                      ? buttons[i + 1]
                      : const SizedBox.shrink(),
                ),
              ],
            ),
          ],
        ],
      ),
    );
  }

  Widget _buildScrubberArea(AppLocalizations l10n) {
    final hasVideo = _player != null && _exportedPath != null;
    if (hasVideo && !_fromAlbumPick) {
      return VideoThumbnailScrubber(
        player: _player!,
        videoPath: _exportedPath!,
      );
    }
    if (hasVideo && _fromAlbumPick) {
      // Scrub works; a thin pick strip above keeps re-select obvious.
      return Column(
        children: [
          Material(
            color: AppTheme.surfaceElevated,
            borderRadius: BorderRadius.circular(AppRadius.m),
            child: InkWell(
              onTap: _pickingAlbum ? null : _pickAlbumVideo,
              borderRadius: BorderRadius.circular(AppRadius.m),
              child: Padding(
                padding: const EdgeInsets.symmetric(
                  horizontal: 12,
                  vertical: 8,
                ),
                child: Row(
                  children: [
                    Icon(
                      Icons.photo_library_outlined,
                      size: 18,
                      color: AppTheme.ink.withValues(alpha: 0.7),
                    ),
                    const SizedBox(width: 8),
                    Expanded(
                      child: Text(
                        l10n.pickFromGallery,
                        style: TextStyle(
                          fontSize: 13,
                          fontWeight: FontWeight.w600,
                          color: AppTheme.ink.withValues(alpha: 0.85),
                        ),
                      ),
                    ),
                    Icon(
                      Icons.chevron_right,
                      size: 18,
                      color: AppTheme.ink.withValues(alpha: 0.45),
                    ),
                  ],
                ),
              ),
            ),
          ),
          const SizedBox(height: 10),
          VideoThumbnailScrubber(player: _player!, videoPath: _exportedPath!),
        ],
      );
    }
    if (!_fromAlbumPick) return const SizedBox.shrink();
    return Material(
      color: AppTheme.surfaceElevated,
      borderRadius: BorderRadius.circular(AppRadius.m),
      child: InkWell(
        onTap: _pickingAlbum ? null : _pickAlbumVideo,
        borderRadius: BorderRadius.circular(AppRadius.m),
        child: SizedBox(
          height: 56,
          child: Center(
            child: Text(
              l10n.sharePickFromAlbumHint,
              textAlign: TextAlign.center,
              style: TextStyle(
                fontSize: 13,
                color: AppTheme.ink.withValues(alpha: 0.65),
              ),
            ),
          ),
        ),
      ),
    );
  }

  Widget _buildPlayer(AppLocalizations l10n) {
    final player = _player;
    final ready = player != null && player.value.isInitialized;
    final size = ready ? player.value.size : Size.zero;
    final aspect = ready && size.width > 0 && size.height > 0
        ? size.width / size.height
        : 9 / 16;
    return Center(
      child: AspectRatio(
        aspectRatio: aspect,
        child: ClipRRect(
          borderRadius: BorderRadius.circular(AppRadius.m),
          child: ColoredBox(
            color: Colors.black,
            child: ready
                ? Stack(
                    fit: StackFit.expand,
                    children: [
                      GestureDetector(
                        behavior: HitTestBehavior.opaque,
                        onTap: _togglePlay,
                        child: VideoPlayer(player),
                      ),
                      // Rebuild on player changes so the button comes back
                      // by itself when the single play-through ends.
                      ValueListenableBuilder<VideoPlayerValue>(
                        valueListenable: player,
                        builder: (context, value, _) => value.isPlaying
                            ? const SizedBox.shrink()
                            : Center(
                                child: GestureDetector(
                                  key: const ValueKey('share-play-button'),
                                  onTap: _togglePlay,
                                  child: const DecoratedBox(
                                    decoration: BoxDecoration(
                                      shape: BoxShape.circle,
                                      color: Color(0x80000000),
                                    ),
                                    child: Padding(
                                      padding: EdgeInsets.all(AppSpace.m),
                                      child: Icon(
                                        Icons.play_arrow_rounded,
                                        size: 40,
                                        color: Colors.white,
                                      ),
                                    ),
                                  ),
                                ),
                              ),
                      ),
                    ],
                  )
                : _fromAlbumPick
                ? Material(
                    color: Colors.transparent,
                    child: InkWell(
                      onTap: _pickingAlbum ? null : _pickAlbumVideo,
                      child: Center(
                        child: _pickingAlbum
                            ? const SizedBox(
                                width: 28,
                                height: 28,
                                child: CircularProgressIndicator(
                                  strokeWidth: 2.5,
                                  color: Colors.white,
                                ),
                              )
                            : Padding(
                                padding: const EdgeInsets.all(20),
                                child: Column(
                                  mainAxisSize: MainAxisSize.min,
                                  children: [
                                    Icon(
                                      Icons.video_library_outlined,
                                      size: 44,
                                      color: Colors.white.withValues(
                                        alpha: 0.85,
                                      ),
                                    ),
                                    const SizedBox(height: 12),
                                    Text(
                                      l10n.sharePickFromAlbumHint,
                                      textAlign: TextAlign.center,
                                      style: TextStyle(
                                        fontSize: 14,
                                        height: 1.35,
                                        color: Colors.white.withValues(
                                          alpha: 0.9,
                                        ),
                                      ),
                                    ),
                                  ],
                                ),
                              ),
                      ),
                    ),
                  )
                : const Center(
                    child: CircularProgressIndicator(strokeWidth: 2),
                  ),
          ),
        ),
      ),
    );
  }

  /// Share list needs the server: say so and offer a retry, no guessed list.
  Widget _buildCatalogOffline(AppLocalizations l10n) {
    return Container(
      key: const ValueKey('share-catalog-offline'),
      padding: const EdgeInsets.fromLTRB(14, 12, 8, 12),
      decoration: BoxDecoration(
        color: AppTheme.surface,
        borderRadius: BorderRadius.circular(AppRadius.m),
      ),
      child: Row(
        children: [
          Icon(
            Icons.wifi_off_rounded,
            size: 22,
            color: AppTheme.ink.withValues(alpha: 0.7),
          ),
          const SizedBox(width: 10),
          Expanded(
            child: Text(
              l10n.shareCatalogOffline,
              style: TextStyle(
                fontSize: 13,
                height: 1.3,
                color: AppTheme.ink.withValues(alpha: 0.85),
              ),
            ),
          ),
          const SizedBox(width: 6),
          TextButton.icon(
            key: const ValueKey('share-catalog-retry'),
            onPressed: _catalogLoading ? null : () => unawaited(_warmCatalog()),
            icon: _catalogLoading
                ? const SizedBox.square(
                    dimension: 16,
                    child: CircularProgressIndicator(strokeWidth: 2),
                  )
                : const Icon(Icons.refresh_rounded, size: 18),
            label: Text(l10n.retry),
          ),
        ],
      ),
    );
  }

  String? _shareSubtitle(AppLocalizations l10n, ShareTargetKind kind) {
    return switch (kind) {
      ShareTargetKind.youtube => l10n.shareTileWithTikTok,
      ShareTargetKind.tiktok => l10n.shareTileWithYouTube,
      _ => null,
    };
  }
}

/// Compact confirmation that the export landed in Photos / gallery.
class _SavedToDeviceLine extends StatelessWidget {
  const _SavedToDeviceLine({
    required this.label,
    this.actionLabel,
    this.onAction,
  });

  final String label;
  final String? actionLabel;
  final VoidCallback? onAction;

  @override
  Widget build(BuildContext context) {
    return Row(
      mainAxisAlignment: MainAxisAlignment.center,
      children: [
        Icon(Icons.check_circle_outline, size: 16, color: AppTheme.success),
        const SizedBox(width: 6),
        Flexible(
          child: Text(
            label,
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            style: TextStyle(
              fontSize: 13,
              fontWeight: FontWeight.w500,
              color: AppTheme.muted,
              height: 1.2,
            ),
          ),
        ),
        if (actionLabel case final action?) ...[
          const SizedBox(width: 4),
          TextButton(onPressed: onAction, child: Text(action)),
        ],
      ],
    );
  }
}

/// Portrait frame that fills with the source still as export progresses.
class _ConversionStage extends StatelessWidget {
  const _ConversionStage({required this.thumbPath, required this.progress});

  final String? thumbPath;
  final double progress;

  static const _width = 196.0;
  static const _height = 348.0;

  @override
  Widget build(BuildContext context) {
    final done = progress.clamp(0.0, 1.0);
    final path = thumbPath;

    return Column(
      mainAxisSize: MainAxisSize.min,
      children: [
        ClipRRect(
          borderRadius: BorderRadius.circular(AppRadius.l),
          child: SizedBox(
            width: _width,
            height: _height,
            child: Stack(
              fit: StackFit.expand,
              children: [
                if (path == null)
                  const ColoredBox(color: AppTheme.surface)
                else
                  Image.file(File(path), fit: BoxFit.cover),
                // The part still to convert stays dimmed.
                Align(
                  alignment: Alignment.bottomCenter,
                  child: FractionallySizedBox(
                    heightFactor: 1 - done,
                    widthFactor: 1,
                    child: const ColoredBox(color: Color(0xB3000000)),
                  ),
                ),
              ],
            ),
          ),
        ),
        const SizedBox(height: AppSpace.xl),
        Text('${(done * 100).round()}%', style: AppType.title),
        const SizedBox(height: AppSpace.m),
        SizedBox(
          width: _width,
          child: LinearProgressIndicator(
            value: done,
            minHeight: 4,
            borderRadius: BorderRadius.circular(AppRadius.pill),
            backgroundColor: AppTheme.surfaceElevated,
            color: AppTheme.accent,
          ),
        ),
      ],
    );
  }
}

import 'dart:async';
import 'dart:io';
import 'dart:math' as math;

import 'package:aveditor/l10n/app_localizations.dart';
import 'package:aveditor/l10n/l10n_extensions.dart';
import 'package:aveditor/navigation/editor_route.dart';
import 'package:aveditor/screens/export_share_screen.dart';
import 'package:aveditor/screens/photo/photo_hub_screen.dart';
import 'package:aveditor/screens/photo/photo_share_screen.dart';
import 'package:aveditor/screens/notices_screen.dart';
import 'package:aveditor/screens/settings_screen.dart';
import 'package:aveditor/services/analytics_service.dart';
import 'package:aveditor/services/auto_cut/auto_cut_service.dart';
import 'package:aveditor/services/auto_cut/auto_cut_theme_service.dart';
import 'package:aveditor/screens/auto_cut_start_screen.dart';
import 'package:aveditor/utils/error_props.dart';
import 'package:aveditor/utils/pick_error_message.dart';
import 'package:aveditor/services/export_share_service.dart';
import 'package:aveditor/services/media_pick_batch.dart';
import 'package:aveditor/services/project_storage_service.dart';
import 'package:aveditor/services/retention_notification_service.dart';
import 'package:aveditor/screens/video_cut_screen.dart';
import 'package:aveditor/services/video_import_service.dart';
import 'package:aveditor/theme/app_theme.dart';
import 'package:aveditor/utils/logged_snackbar.dart';
import 'package:aveditor/utils/platform_helper.dart';
import 'package:aveditor/widgets/app_ui.dart';
import 'package:aveditor/widgets/convert_progress_view.dart';
import 'package:aveditor/widgets/gallery_purpose_note.dart';
import 'package:aveditor/widgets/home_banner.dart';
import 'package:aveditor/widgets/loading_bar.dart';
import 'package:aveditor/widgets/notification_prompt.dart';
import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
import 'package:permission_handler/permission_handler.dart'
    show openAppSettings;
import 'package:share_lib/share_lib.dart';
import 'package:intl/intl.dart';

class HomeScreen extends StatefulWidget {
  const HomeScreen({super.key});

  @override
  State<HomeScreen> createState() => _HomeScreenState();
}

class _HomeScreenState extends State<HomeScreen> with AnalyticsScreen {
  @override
  String get analyticsScreen => 'home';

  /// Store link for "앱 공유하기": `down_load_url` from `/api/settings`
  /// (loaded at app start), which sends Android to Google Play and other
  /// devices to the App Store. This is the fallback before settings load.
  static const _fallbackShareUrl = 'https://easyclip.coinpang.org/applink';

  static String get _appShareUrl {
    final url = AdService.shared.downloadUrl;
    return url != null && url.isNotEmpty ? url : _fallbackShareUrl;
  }

  final _import = VideoImportService();
  final _projectStorage = const ProjectStorageService();
  final _share = ExportShareService();
  bool _loading = false;

  /// A picker is open or still handing over its files.
  bool _picking = false;
  double? _convertProgress;
  bool _projectsLoading = true;
  String? _openingProjectId;
  List<ProjectSummary> _projects = const [];
  bool _selecting = false;
  final Set<String> _selectedIds = {};

  /// Cover thumbnail lookups, keyed by project id + first-frame time so a
  /// trimmed project gets a fresh cover and others are not re-read.
  final Map<String, Future<String?>> _covers = {};

  Future<String?> _coverFor(ProjectSummary summary) {
    final key = '${summary.id}_${summary.coverTimeMs}';
    return _covers.putIfAbsent(
      key,
      () => _projectStorage.coverThumbnail(summary).catchError((_) => null),
    );
  }

  @override
  void initState() {
    super.initState();
    _loadProjects();
  }

  Future<void> _loadProjects() async {
    setState(() => _projectsLoading = true);
    final summaries = await _projectStorage.listSummaries();
    if (!mounted) return;
    setState(() {
      _projects = summaries;
      _projectsLoading = false;
      _selectedIds.removeWhere((id) => !summaries.any((p) => p.id == id));
      if (_selecting && summaries.isEmpty) {
        _selecting = false;
        _selectedIds.clear();
      }
    });
  }

  void _toggleSelecting() {
    setState(() {
      _selecting = !_selecting;
      if (!_selecting) _selectedIds.clear();
    });
  }

  void _toggleSelected(String id) {
    setState(() {
      if (_selectedIds.contains(id)) {
        _selectedIds.remove(id);
      } else {
        _selectedIds.add(id);
      }
    });
  }

  Future<void> _openEditor(
    String projectId, {
    bool startWithCaptions = false,
    bool startWithAllInOne = false,
    AutoCutResult? autoCut,
    bool startWithAiCut = false,
    bool isNew = false,
    VoidCallback? onShown,
  }) async {
    if (!mounted || _openingProjectId != null) return;
    setState(() => _openingProjectId = projectId);
    try {
      await Navigator.of(context).push(
        editorRoute(
          projectId,
          startWithCaptions: startWithCaptions,
          startWithAllInOne: startWithAllInOne,
          autoCut: autoCut,
          startWithAiCut: startWithAiCut,
          isNew: isNew,
          onReady: () {
            onShown?.call();
            if (!mounted) return;
            if (_openingProjectId == projectId) {
              setState(() => _openingProjectId = null);
            }
          },
        ),
      );
    } finally {
      if (mounted && _openingProjectId == projectId) {
        setState(() => _openingProjectId = null);
      }
      await _loadProjects();
    }
    // Soft notification prefs: on the way back to Home, once a video has been
    // exported (on Android draft scheduling waits for this popup).
    if (!mounted) return;
    // A tapped reminder went on to another video: nobody is on Home.
    if (!(ModalRoute.of(context)?.isCurrent ?? true)) return;
    await NotificationPrompt.ensurePrompted(context);
    if (!mounted) return;
    final l10n = context.l10n;
    await RetentionNotificationService.instance.flushPendingDraftAbandon(
      title: l10n.pushDraftTitle,
      body24: l10n.pushDraftBody24,
      body72: l10n.pushDraftBody72,
    );
  }

  /// AI captions: the user's own gallery, then the editor with the AI captions
  /// sheet already open (nothing runs until they start it there).
  Future<void> _openCaptions() async {
    if (_loading) return;
    await _pickGallery(startWithCaptions: true);
  }

  /// The button shown while there are no projects yet.
  void _captionFirstVideo() {
    AnalyticsService.instance.log('home_empty_captions_tap');
    unawaited(_openCaptions());
  }

  void _openBanner(HomeBannerPage page) {
    if (_loading) return;
    AnalyticsService.instance.log('home_banner_tap', {'page': page.name});
    unawaited(switch (page) {
      HomeBannerPage.allInOne => _openAllInOne(),
      HomeBannerPage.captions => _openCaptions(),
      HomeBannerPage.autoCut => _openAutoCut(),
    });
  }

  /// AI all-in-one: the user's own files, then the editor with its options
  /// open (nothing runs until they start it there).
  Future<void> _openAllInOne() async {
    if (_loading) return;
    await _pickGallery(startWithAllInOne: true);
  }

  Future<void> _pickGallery({
    bool startWithCaptions = false,
    bool startWithAllInOne = false,
  }) async {
    await _runPickBatch(
      'gallery',
      () => _import.pickFromGallery(
        context,
        purpose: startWithCaptions
            ? GalleryPurpose.captions
            : startWithAllInOne
            ? GalleryPurpose.allInOne
            : null,
        // Progress the moment the picker closes: resolving several videos
        // takes a while and the home screen looked frozen until import began.
        onPicked: () {
          if (!mounted) return;
          setState(() {
            _loading = true;
            _convertProgress = null;
          });
        },
        onSystemPicker: _showOpeningForSystemPicker,
      ),
      startWithCaptions: startWithCaptions,
      startWithAllInOne: startWithAllInOne,
    );
  }

  /// Home share: pick one photo or video first, then the matching share
  /// page (photo page for a photo, the video share page for a video).
  Future<void> _openShareMyContent() async {
    if (!mounted || _loading) return;
    final analytics = AnalyticsService.instance;
    analytics.log('media_pick_open', {'source': 'share'});
    final ({String path, String? libraryAssetId, bool isVideo})? picked;
    try {
      picked = await _import.pickOneForShare(context);
    } catch (e, st) {
      analytics.log('media_pick_failed', {'source': 'share', ...errorProps(e)});
      if (mounted) _showPickError(e, st);
      return;
    }
    if (!mounted) return;
    if (picked == null) {
      analytics.log('media_pick_cancel', {'source': 'share'});
      return;
    }
    analytics.log('media_pick_done', {
      'source': 'share',
      'count': 1,
      'kind': picked.isVideo ? 'video' : 'image',
    });
    final Widget screen = picked.isVideo
        ? ExportShareScreen.albumVideo(
            path: picked.path,
            libraryAssetId: picked.libraryAssetId,
          )
        : PhotoShareScreen(
            paths: [picked.path],
            assetIds: [?picked.libraryAssetId],
            tool: 'library',
            fromLibrary: true,
          );
    await Navigator.of(context).push(
      MaterialPageRoute<void>(fullscreenDialog: true, builder: (_) => screen),
    );
  }

  /// Home cut: a page of its own, the video is added there. No project.
  Future<void> _openVideoCut() async {
    if (!mounted || _picking || _loading) return;
    await Navigator.of(context).push(
      MaterialPageRoute<void>(
        fullscreenDialog: true,
        builder: (_) => const VideoCutScreen(),
      ),
    );
  }

  Future<void> _openPhotoTools() async {
    if (!mounted || _loading) return;
    await Navigator.of(
      context,
    ).push(MaterialPageRoute<void>(builder: (_) => const PhotoHubScreen()));
  }

  /// Auto cut: a page with an example and its themes, the files are added
  /// there. It stays until the finished video plays, with the themes under it.
  Future<void> _openAutoCut() async {
    if (!_beginPick()) return;
    final themes = AutoCutThemeService.shared;
    await whileLoading(context, themes.ensureLoaded());
    if (!mounted || themes.themes.isEmpty) {
      _picking = false;
      if (mounted) showLoggedSnackBar(context, context.l10n.loadFailedOffline);
      return;
    }
    final navigator = Navigator.of(context);
    late final MaterialPageRoute<void> page;
    void leavePage() {
      if (page.isActive) navigator.removeRoute(page);
    }

    page = MaterialPageRoute<void>(
      fullscreenDialog: true,
      builder: (_) => AutoCutStartScreen(
        make: (start, onProgress) => _tryAutoCut(() async {
          await _makeAutoCut(start, onProgress: onProgress, onShown: leavePage);
          leavePage();
        }),
      ),
    );
    try {
      await navigator.push(page);
    } finally {
      _picking = false;
    }
  }

  /// Says so when [run] fails.
  Future<void> _tryAutoCut(Future<void> Function() run) async {
    final analytics = AnalyticsService.instance;
    try {
      await run();
    } on AutoCutNoFootage {
      analytics.log('auto_cut_failed', {'reason': 'no_footage'});
      if (mounted) {
        showLoggedSnackBar(context, context.l10n.autoCutNoFootage);
      }
    } catch (e, st) {
      analytics.log('auto_cut_failed', {...errorProps(e)});
      if (mounted) _showPickError(e, st);
    }
  }

  /// [onShown]: the finished video is on screen.
  Future<void> _makeAutoCut(
    AutoCutStart start, {
    required ValueChanged<double> onProgress,
    required VoidCallback onShown,
  }) async {
    if (!mounted) return;
    final (:batch, :themeId) = start;
    final started = DateTime.now();
    final result = await AutoCutService().create(
      batch,
      AutoCutThemeService.shared.themes,
      themeId: themeId,
      onProgress: onProgress,
    );
    AnalyticsService.instance.log('auto_cut_created', {
      'theme': result.first.themeId,
      'count': batch.items.length,
      'music': result.first.music != null,
      'make_ms': DateTime.now().difference(started).inMilliseconds,
    });
    await _openEditor(
      result.projectId,
      autoCut: result,
      isNew: true,
      startWithAiCut: themeId == AutoCut.aiId,
      onShown: onShown,
    );
  }

  Future<void> _pickFiles() async {
    await _runPick('files', _import.pickFromFiles);
  }

  Future<void> _pickCamera() async {
    await _runPick('camera', _import.pickFromCamera);
  }

  void _onConvertProgress(double value) {
    if (!mounted) return;
    final next = value.clamp(0.0, 1.0);
    final current = _convertProgress;
    if (current != null && (next - current).abs() < 0.01 && next < 1) return;
    setState(() => _convertProgress = next);
  }

  Future<void> _runPickBatch(
    String source,
    Future<MediaPickBatch> Function() pick, {
    bool startWithCaptions = false,
    bool startWithAllInOne = false,
  }) async {
    if (!_beginPick()) return;
    final analytics = AnalyticsService.instance;
    analytics.log('media_pick_open', {
      'source': source,
      if (startWithCaptions) 'from': 'captions',
      if (startWithAllInOne) 'from': 'all_in_one',
    });
    try {
      final batch = await pick();
      if (batch.isEmpty) {
        analytics.log('media_pick_cancel', {'source': source});
        return;
      }
      analytics.log('media_pick_done', {
        'source': source,
        'count': batch.items.length,
      });
      await _createProjectFromBatch(
        batch,
        startWithCaptions: startWithCaptions,
        startWithAllInOne: startWithAllInOne,
      );
    } catch (e, st) {
      analytics.log('media_pick_failed', {'source': source, ...errorProps(e)});
      if (!mounted) return;
      _showPickError(e, st);
    } finally {
      _picking = false;
      // Progress may have started in onPicked; clear it if resolving failed.
      if (mounted && _loading) {
        setState(() {
          _loading = false;
          _convertProgress = null;
        });
      }
    }
  }

  Future<void> _runPick(
    String source,
    Future<List<String>> Function() pick,
  ) async {
    if (!_beginPick()) return;
    final analytics = AnalyticsService.instance;
    analytics.log('media_pick_open', {'source': source});
    try {
      final paths = await pick();
      if (paths.isEmpty) {
        analytics.log('media_pick_cancel', {'source': source});
        return;
      }
      analytics.log('media_pick_done', {
        'source': source,
        'count': paths.length,
      });
      await _createProjectFromBatch(MediaPickBatch.paths(paths));
    } catch (e, st) {
      if (CameraAccessDenied.matches(e)) {
        _onCameraDenied(e);
        return;
      }
      analytics.log('media_pick_failed', {'source': source, ...errorProps(e)});
      if (!mounted) return;
      _showPickError(e, st);
    } finally {
      _picking = false;
    }
  }

  /// One picker at a time: a second tap while the system picker still hands
  /// over a long video cancelled the first pick (`multiple_request`).
  bool _beginPick() {
    if (_picking || _loading) return false;
    _picking = true;
    return true;
  }

  /// "Opening" from the moment the system photo picker opens: it closes
  /// before the file arrives, which takes seconds for a long video or one
  /// still in iCloud, and the home screen looked idle meanwhile.
  void _showOpeningForSystemPicker() {
    if (!mounted) return;
    setState(() {
      _loading = true;
      _convertProgress = null;
    });
  }

  /// The user's choice, not a failure: kept out of the error logs.
  void _onCameraDenied(Object error) {
    final analytics = AnalyticsService.instance;
    analytics.log('permission_denied', {
      'permission': 'camera',
      if (error is CameraAccessDenied) 'asked': error.asked,
    });
    if (!mounted) return;
    showLoggedSnackBar(
      context,
      context.l10n.cameraAccessDenied,
      duration: const Duration(seconds: 6),
      action: (
        label: context.l10n.openSettings,
        onPressed: () {
          analytics.log('permission_settings_open', {'permission': 'camera'});
          unawaited(openAppSettings());
        },
      ),
    );
  }

  /// Plain-language reason for a failed pick or import; the raw error goes to
  /// the logs and analytics only.
  void _showPickError(Object error, StackTrace stackTrace) {
    showLoggedSnackBar(
      context,
      pickErrorMessage(context.l10n, error),
      error: error,
      stackTrace: stackTrace,
    );
  }

  Future<void> _createProjectFromBatch(
    MediaPickBatch batch, {
    bool startWithCaptions = false,
    bool startWithAllInOne = false,
  }) async {
    try {
      for (final item in batch.items) {
        if (!File(item.path).existsSync()) {
          throw StateError('file not found');
        }
      }
      // Show progress only after files are chosen — not while the gallery is open.
      if (!mounted) return;
      setState(() {
        _loading = true;
        _convertProgress = null;
      });
      final importStarted = DateTime.now();
      final projectId = await _projectStorage.createFromImports(
        batch,
        onProgress: _onConvertProgress,
      );
      AnalyticsService.instance.log('project_created', {
        'count': batch.items.length,
        'import_ms': DateTime.now().difference(importStarted).inMilliseconds,
        if (startWithCaptions) 'from': 'captions',
        if (startWithAllInOne) 'from': 'all_in_one',
      });
      if (startWithAllInOne) await _fitFrameToMost(projectId);
      await _openEditor(
        projectId,
        startWithCaptions: startWithCaptions,
        startWithAllInOne: startWithAllInOne,
        isNew: true,
      );
    } catch (e, st) {
      AnalyticsService.instance.log('project_create_failed', {
        ...errorProps(e),
      });
      if (!mounted) return;
      _showPickError(e, st);
    } finally {
      if (mounted) {
        setState(() {
          _loading = false;
          _convertProgress = null;
        });
      }
    }
  }

  /// The finished video takes the shape most of its files have, not that of
  /// the first one.
  Future<void> _fitFrameToMost(String projectId) async {
    final project = await _projectStorage.load(projectId);
    if (project == null) return;
    final media = await AutoCutService.canvasMedia(project);
    if (media == null || media == project.canvasMediaId) return;
    project.canvasMediaId = media;
    await _projectStorage.save(project);
  }

  Future<bool> _confirmDelete({required int count}) async {
    final l10n = context.l10n;
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (dialogContext) {
        return AlertDialog(
          title: Text(l10n.deleteProject),
          content: Text(
            count == 1
                ? l10n.deleteProjectConfirm
                : l10n.deleteProjectsConfirm(count),
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.pop(dialogContext, false),
              child: Text(l10n.cancel),
            ),
            TextButton(
              onPressed: () => Navigator.pop(dialogContext, true),
              child: Text(l10n.deleteSelected),
            ),
          ],
        );
      },
    );
    return confirmed == true;
  }

  Future<void> _deleteProject(ProjectSummary project) async {
    final ok = await _confirmDelete(count: 1);
    if (!mounted || !ok) return;
    await _projectStorage.delete(project.id);
    await _loadProjects();
  }

  Future<void> _deleteSelected() async {
    if (_selectedIds.isEmpty) return;
    final ids = List<String>.from(_selectedIds);
    final ok = await _confirmDelete(count: ids.length);
    if (!mounted || !ok) return;
    for (final id in ids) {
      await _projectStorage.delete(id);
    }
    if (!mounted) return;
    setState(() {
      _selecting = false;
      _selectedIds.clear();
    });
    await _loadProjects();
  }

  String _projectTitle(ProjectSummary summary) {
    final name = summary.name?.trim();
    if (name != null && name.isNotEmpty) return name;
    return _updatedLabel(summary);
  }

  /// Last edit time under a named project; unnamed ones show it as the title.
  String? _projectSubtitle(ProjectSummary summary) {
    final name = summary.name?.trim();
    if (name == null || name.isEmpty) return null;
    return _updatedLabel(summary);
  }

  String _updatedLabel(ProjectSummary summary) => DateFormat.yMMMd(
    Localizations.localeOf(context).toString(),
  ).add_jm().format(summary.updatedAt.toLocal());

  Future<void> _shareApp() async {
    final text = context.l10n.shareAppMessage(_appShareUrl);
    AnalyticsService.instance.log('share_app');
    await _share.shareText(text);
  }

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    return Scaffold(
      body: SafeArea(
        top: false,
        child: Column(
          children: [
            Expanded(
              child: NotificationListener<OverscrollIndicatorNotification>(
                onNotification: _keepStill,
                child: CustomScrollView(
                  physics: PlatformHelper.supportsGallery
                      ? const _HomeScrollPhysics(_bannerScroll)
                      : null,
                  slivers: [
                    _buildAppBar(l10n),
                    // Only the banner hides; the projects scroll below these.
                    PinnedHeaderSliver(
                      child: ColoredBox(
                        color: Theme.of(context).scaffoldBackgroundColor,
                        child: Column(
                          children: [
                            Padding(
                              padding: const EdgeInsets.symmetric(
                                horizontal: AppSpace.page,
                              ),
                              child: _buildStart(l10n),
                            ),
                            if (_projects.isNotEmpty)
                              Padding(
                                padding: const EdgeInsets.fromLTRB(
                                  AppSpace.page,
                                  AppSpace.l,
                                  AppSpace.s,
                                  AppSpace.xs,
                                ),
                                child: _buildProjectsHeader(l10n),
                              ),
                          ],
                        ),
                      ),
                    ),
                    _buildProjects(l10n),
                    if (PlatformHelper.supportsGallery) _buildBannerRoom(),
                  ],
                ),
              ),
            ),
            if (_selecting && _projects.isNotEmpty) _buildDeleteBar(l10n),
          ],
        ),
      ),
    );
  }

  static const _toolbarHeight = 56.0;

  /// How far Home scrolls until the banner is out of sight.
  static const _bannerScroll = HomeBanner.height - _toolbarHeight;

  /// Android stretches the whole page at its end, pinned buttons included.
  bool _keepStill(OverscrollIndicatorNotification edge) {
    if (edge.depth == 0 && !edge.leading) edge.disallowIndicator();
    return false;
  }

  /// Empty space under few or no projects, just enough for the banner to
  /// scroll all the way out of sight.
  Widget _buildBannerRoom() {
    return SliverLayoutBuilder(
      builder: (context, constraints) {
        final needed = constraints.viewportMainAxisExtent + _bannerScroll;
        return SliverToBoxAdapter(
          child: SizedBox(
            height: math.max(0, needed - constraints.precedingScrollExtent),
          ),
        );
      },
    );
  }

  /// The title and its buttons stay; the banner behind them fades.
  Widget _buildAppBar(AppLocalizations l10n) {
    return SliverAppBar(
      pinned: true,
      centerTitle: false,
      titleSpacing: AppSpace.page,
      toolbarHeight: _toolbarHeight,
      expandedHeight: PlatformHelper.supportsGallery ? HomeBanner.height : null,
      title: Text(
        l10n.appTitle,
        style: AppType.largeTitle.copyWith(fontSize: 24),
      ),
      actions: [
        IconButton(
          key: const Key('home-share-app'),
          onPressed: _loading ? null : _shareApp,
          icon: const Icon(Icons.ios_share_rounded),
          tooltip: l10n.share,
        ),
        NoticesButton(
          onPressed: _loading
              ? null
              : () => unawaited(
                  NoticesScreen.open(Navigator.of(context), from: 'home'),
                ),
        ),
        IconButton(
          onPressed: _loading
              ? null
              : () async {
                  await Navigator.of(context).push(
                    MaterialPageRoute<void>(
                      builder: (_) => const SettingsScreen(),
                    ),
                  );
                },
          icon: const Icon(Icons.settings_outlined),
          tooltip: l10n.settingsTitle,
        ),
        const SizedBox(width: AppSpace.s),
      ],
      flexibleSpace: PlatformHelper.supportsGallery
          ? _FadingBanner(child: HomeBanner(onOpen: _openBanner))
          : null,
    );
  }

  /// Import progress, or the ways to begin: two big ones, quiet extras.
  Widget _buildStart(AppLocalizations l10n) {
    if (_loading) {
      return Padding(
        padding: const EdgeInsets.symmetric(vertical: AppSpace.m),
        child: ConvertProgressView(
          label: _convertProgress == null
              ? l10n.openingVideo
              : l10n.convertingVideo,
          progress: _convertProgress,
        ),
      );
    }
    final tools = [
      if (PlatformHelper.supportsFilePicker)
        _StartTool(
          icon: Icons.folder_open_rounded,
          label: l10n.homeToolFiles,
          tooltip: l10n.pickFromFiles,
          onPressed: _pickFiles,
        ),
      if (PlatformHelper.supportsGallery) ...[
        _StartTool(
          key: const Key('home-auto-cut'),
          icon: Icons.auto_awesome_rounded,
          label: l10n.autoCut,
          tooltip: l10n.autoCutHint,
          onPressed: _openAutoCut,
        ),
        _StartTool(
          key: const Key('home-captions'),
          icon: Icons.subtitles_outlined,
          label: l10n.homeToolCaptions,
          tooltip: l10n.autoCaptionsTitle,
          onPressed: _openCaptions,
        ),
      ],
      if (PlatformHelper.supportsCamera)
        _StartTool(
          icon: Icons.videocam_outlined,
          label: l10n.homeToolRecord,
          tooltip: l10n.recordVideo,
          onPressed: _pickCamera,
        ),
      if (PlatformHelper.supportsGallery) ...[
        _StartTool(
          icon: Icons.photo_filter_outlined,
          label: l10n.homeToolPhoto,
          tooltip: l10n.photoEditTitle,
          onPressed: _openPhotoTools,
        ),
        _StartTool(
          key: const Key('home-cut-video'),
          icon: Icons.content_cut_rounded,
          label: l10n.homeCutVideo,
          tooltip: l10n.homeCutVideoHint,
          onPressed: _openVideoCut,
        ),
        _StartTool(
          icon: Icons.send_rounded,
          label: l10n.homeToolShare,
          tooltip: l10n.shareMyContent,
          onPressed: _openShareMyContent,
        ),
      ],
    ];
    // Up to five names fit side by side on a phone; more go on two rows.
    final perRow = tools.length > 5 ? (tools.length + 1) ~/ 2 : 5;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        if (PlatformHelper.supportsGallery)
          Row(
            spacing: AppSpace.m,
            children: [
              Expanded(
                child: _StartButton(
                  key: const Key('home-new-video'),
                  icon: const Icon(
                    Icons.add_rounded,
                    size: 30,
                    color: Colors.white,
                  ),
                  title: l10n.homeNewVideo,
                  tooltip: l10n.pickFromGallery,
                  color: AppTheme.accent,
                  onPressed: _pickGallery,
                ),
              ),
              Expanded(
                child: _StartButton(
                  key: const Key('home-all-in-one'),
                  icon: ShaderMask(
                    blendMode: BlendMode.srcIn,
                    shaderCallback: AppTheme.magic.createShader,
                    child: const Icon(
                      Icons.movie_filter_rounded,
                      size: 30,
                      color: Colors.white,
                    ),
                  ),
                  title: l10n.allInOne,
                  tooltip: l10n.allInOneHint,
                  color: AppTheme.surfaceElevated,
                  onPressed: _openAllInOne,
                ),
              ),
            ],
          ),
        const SizedBox(height: AppSpace.m),
        for (var i = 0; i < tools.length; i += perRow)
          Row(
            children: [
              for (final tool in tools.skip(i).take(perRow))
                Expanded(child: tool),
            ],
          ),
      ],
    );
  }

  Widget _buildProjectsHeader(AppLocalizations l10n) {
    return SizedBox(
      height: 44,
      child: Row(
        children: [
          Expanded(child: Text(l10n.projectsSection, style: AppType.title)),
          if (!_projectsLoading)
            TextButton(
              onPressed: _loading ? null : _toggleSelecting,
              style: TextButton.styleFrom(foregroundColor: AppTheme.muted),
              child: Text(_selecting ? l10n.projectsDone : l10n.projectsEdit),
            ),
        ],
      ),
    );
  }

  Widget _buildProjects(AppLocalizations l10n) {
    if (_projectsLoading) {
      // The app has just started: Home comes without a spinner.
      if (_projects.isEmpty) {
        return const SliverToBoxAdapter(child: SizedBox.shrink());
      }
      return const SliverFillRemaining(
        hasScrollBody: false,
        child: Center(child: CircularProgressIndicator(strokeWidth: 2.5)),
      );
    }
    if (_projects.isEmpty) {
      if (!PlatformHelper.supportsGallery) {
        return const SliverToBoxAdapter(child: SizedBox.shrink());
      }
      return SliverToBoxAdapter(
        child: Padding(
          padding: const EdgeInsets.fromLTRB(
            AppSpace.page,
            AppSpace.xl,
            AppSpace.page,
            AppSpace.xxl,
          ),
          child: Column(
            children: [
              Text(
                l10n.homeEmptyCaptionsHint,
                textAlign: TextAlign.center,
                style: AppType.caption.copyWith(fontSize: 14),
              ),
              const SizedBox(height: AppSpace.m),
              FilledButton.tonalIcon(
                key: const Key('home-empty-captions'),
                onPressed: _loading ? null : _captionFirstVideo,
                icon: const Icon(Icons.subtitles_outlined),
                label: Text(l10n.homeEmptyCaptions),
              ),
            ],
          ),
        ),
      );
    }
    return SliverPadding(
      padding: const EdgeInsets.only(bottom: AppSpace.xl),
      sliver: SliverList.builder(
        itemCount: _projects.length,
        itemBuilder: (context, i) => _buildProjectRow(l10n, _projects[i]),
      ),
    );
  }

  Widget _buildProjectRow(AppLocalizations l10n, ProjectSummary project) {
    final idle = !_loading && _openingProjectId == null;
    return _SwipeToDelete(
      key: ValueKey(project.id),
      enabled: !_selecting && idle,
      deleteLabel: l10n.deleteSelected,
      onDelete: () => _deleteProject(project),
      child: _ProjectTile(
        cover: _coverFor(project),
        title: _projectTitle(project),
        subtitle: _projectSubtitle(project),
        opening: _openingProjectId == project.id,
        enabled: idle,
        selecting: _selecting,
        selected: _selectedIds.contains(project.id),
        onOpen: () {
          if (_selecting) {
            _toggleSelected(project.id);
            return;
          }
          AnalyticsService.instance.log('project_opened', {
            'projects': _projects.length,
          });
          _openEditor(project.id);
        },
        onToggleSelect: () => _toggleSelected(project.id),
      ),
    );
  }

  Widget _buildDeleteBar(AppLocalizations l10n) {
    return Padding(
      padding: const EdgeInsets.fromLTRB(
        AppSpace.page,
        AppSpace.s,
        AppSpace.page,
        AppSpace.l,
      ),
      child: SizedBox(
        width: double.infinity,
        child: FilledButton(
          onPressed: _selectedIds.isEmpty || _loading ? null : _deleteSelected,
          style: FilledButton.styleFrom(backgroundColor: AppTheme.danger),
          child: Text(
            _selectedIds.isEmpty
                ? l10n.deleteSelected
                : '${l10n.deleteSelected} (${_selectedIds.length})',
          ),
        ),
      ),
    );
  }
}

/// Keeps the banner in its place while Home scrolls up over it, and fades it
/// out on the way; back in when Home comes down again.
class _FadingBanner extends StatelessWidget {
  const _FadingBanner({required this.child});

  final Widget child;

  /// Gone by the time this much of its room is left.
  static const _goneAt = 0.35;

  @override
  Widget build(BuildContext context) {
    final bar = context
        .dependOnInheritedWidgetOfExactType<FlexibleSpaceBarSettings>()!;
    final room =
        (bar.currentExtent - bar.minExtent) / (bar.maxExtent - bar.minExtent);
    final opacity = ((room - _goneAt) / (1 - _goneAt)).clamp(0.0, 1.0);
    return ClipRect(
      child: OverflowBox(
        alignment: Alignment.topCenter,
        minHeight: bar.maxExtent,
        maxHeight: bar.maxExtent,
        child: IgnorePointer(
          ignoring: opacity == 0,
          // Nobody sees it move: rests until it is back.
          child: TickerMode(
            enabled: opacity > 0,
            child: Opacity(opacity: opacity, child: child),
          ),
        ),
      ),
    );
  }
}

/// A light flick hides the banner or brings it back; it never stays half
/// hidden. With few projects Home ends where the banner is gone: no pulling
/// further and springing back.
class _HomeScrollPhysics extends ScrollPhysics {
  const _HomeScrollPhysics(this.bannerScroll, {super.parent});

  final double bannerScroll;

  static const _stiffness = 200.0;

  @override
  SpringDescription get spring =>
      SpringDescription.withDampingRatio(mass: 0.5, stiffness: _stiffness);

  bool _endsWithBanner(ScrollMetrics position) =>
      // Half a pixel for rounding.
      position.maxScrollExtent <= bannerScroll + 0.5;

  @override
  Simulation? createBallisticSimulation(
    ScrollMetrics position,
    double velocity,
  ) {
    final at = position.pixels;
    final free = super.createBallisticSimulation(position, velocity);
    if (at <= 0 || at >= bannerScroll) return free;
    final hide = switch (velocity) {
      > 0 => true,
      < 0 => false,
      // Let go without a flick: on the way the finger went.
      _ => switch (position is ScrollPosition
          ? position.userScrollDirection
          : ScrollDirection.idle) {
        ScrollDirection.reverse => true,
        ScrollDirection.forward => false,
        ScrollDirection.idle => at >= bannerScroll / 2,
      },
    };
    // A strong flick runs on into the projects.
    if (hide && free != null && !_endsWithBanner(position)) {
      if (free.x(_longest) > bannerScroll) return free;
    }
    final target = hide ? bannerScroll : 0.0;
    // Any faster and it would shoot past the target.
    final fastest = (target - at).abs() * math.sqrt(_stiffness / spring.mass);
    return ScrollSpringSimulation(
      spring,
      at,
      target,
      velocity.clamp(-fastest, fastest),
      tolerance: toleranceFor(position),
    );
  }

  /// Seconds after which any flick has come to rest.
  static const _longest = 10.0;

  @override
  _HomeScrollPhysics applyTo(ScrollPhysics? ancestor) =>
      _HomeScrollPhysics(bannerScroll, parent: buildParent(ancestor));

  @override
  double applyBoundaryConditions(ScrollMetrics position, double value) {
    final end = position.maxScrollExtent;
    if (value > end && _endsWithBanner(position)) {
      return value - math.max(end, position.pixels);
    }
    return super.applyBoundaryConditions(position, value);
  }
}

/// Swipe left to reveal a delete action (iOS-style).
class _SwipeToDelete extends StatefulWidget {
  const _SwipeToDelete({
    super.key,
    required this.child,
    required this.onDelete,
    required this.deleteLabel,
    this.enabled = true,
  });

  final Widget child;
  final VoidCallback onDelete;
  final String deleteLabel;
  final bool enabled;

  @override
  State<_SwipeToDelete> createState() => _SwipeToDeleteState();
}

class _SwipeToDeleteState extends State<_SwipeToDelete>
    with SingleTickerProviderStateMixin {
  static const _actionWidth = 88.0;
  late final AnimationController _controller;
  double _dragExtent = 0;

  @override
  void initState() {
    super.initState();
    _controller =
        AnimationController(
          vsync: this,
          duration: const Duration(milliseconds: 200),
          upperBound: _actionWidth,
        )..addListener(() {
          setState(() => _dragExtent = _controller.value);
        });
  }

  @override
  void didUpdateWidget(covariant _SwipeToDelete oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (!widget.enabled && _dragExtent != 0) {
      _controller.animateTo(0);
    }
  }

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  void _onDragUpdate(DragUpdateDetails details) {
    if (!widget.enabled) return;
    final next = (_dragExtent - details.delta.dx).clamp(0.0, _actionWidth);
    _controller.value = next;
  }

  void _onDragEnd(DragEndDetails details) {
    if (!widget.enabled) return;
    final velocity = details.primaryVelocity ?? 0;
    final open =
        velocity < -300 || (velocity <= 300 && _dragExtent > _actionWidth / 2);
    _controller.animateTo(open ? _actionWidth : 0);
  }

  @override
  Widget build(BuildContext context) {
    final openFraction = _actionWidth == 0
        ? 0.0
        : (_dragExtent / _actionWidth).clamp(0.0, 1.0);

    return ClipRect(
      child: Stack(
        children: [
          Positioned.fill(
            child: Align(
              alignment: Alignment.centerRight,
              child: SizedBox(
                width: math.max(_dragExtent, 0.001),
                child: Material(
                  color: AppTheme.danger,
                  child: InkWell(
                    onTap: openFraction > 0.85
                        ? () {
                            _controller.animateTo(0);
                            widget.onDelete();
                          }
                        : null,
                    child: Opacity(
                      opacity: openFraction,
                      child: Center(
                        child: Column(
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            const Icon(
                              Icons.delete_outline,
                              color: Colors.white,
                              size: 22,
                            ),
                            const SizedBox(height: 2),
                            Text(
                              widget.deleteLabel,
                              style: TextStyle(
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
                ),
              ),
            ),
          ),
          GestureDetector(
            onHorizontalDragUpdate: widget.enabled ? _onDragUpdate : null,
            onHorizontalDragEnd: widget.enabled ? _onDragEnd : null,
            child: Transform.translate(
              offset: Offset(-_dragExtent, 0),
              child: widget.child,
            ),
          ),
        ],
      ),
    );
  }
}

class _ProjectTile extends StatelessWidget {
  const _ProjectTile({
    required this.cover,
    required this.title,
    required this.enabled,
    required this.onOpen,
    required this.selecting,
    required this.selected,
    required this.onToggleSelect,
    this.subtitle,
    this.opening = false,
  });

  /// Path of the cover JPEG (first frame), or null when none could be made.
  final Future<String?> cover;
  final String title;
  final String? subtitle;
  final bool opening;
  final bool enabled;
  final bool selecting;
  final bool selected;
  final VoidCallback onOpen;
  final VoidCallback onToggleSelect;

  Widget _trailing() {
    if (opening) {
      return const SizedBox.square(
        dimension: 20,
        child: CircularProgressIndicator(strokeWidth: 2),
      );
    }
    if (!selecting) return AppRow.chevron;
    return Checkbox(
      value: selected,
      onChanged: enabled ? (_) => onToggleSelect() : null,
    );
  }

  @override
  Widget build(BuildContext context) {
    return Material(
      // Opaque: the delete action sits behind the row while swiping.
      color: AppTheme.background,
      child: InkWell(
        onTap: enabled ? onOpen : null,
        child: Padding(
          padding: const EdgeInsets.symmetric(
            horizontal: AppSpace.page,
            vertical: AppSpace.s,
          ),
          child: Row(
            children: [
              _ProjectCover(cover: cover),
              const SizedBox(width: 14),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      title,
                      maxLines: 2,
                      overflow: TextOverflow.ellipsis,
                      style: AppType.headline,
                    ),
                    if (subtitle != null) ...[
                      const SizedBox(height: 3),
                      Text(subtitle!, style: AppType.caption),
                    ],
                  ],
                ),
              ),
              const SizedBox(width: AppSpace.s),
              _trailing(),
            ],
          ),
        ),
      ),
    );
  }
}

/// One of the two main ways to begin.
class _StartButton extends StatelessWidget {
  const _StartButton({
    super.key,
    required this.icon,
    required this.title,
    required this.tooltip,
    required this.color,
    required this.onPressed,
  });

  final Widget icon;
  final String title;
  final String tooltip;
  final Color color;
  final VoidCallback onPressed;

  @override
  Widget build(BuildContext context) {
    final radius = BorderRadius.circular(AppRadius.l);
    return Tooltip(
      message: tooltip,
      child: Material(
        color: color,
        borderRadius: radius,
        child: InkWell(
          onTap: onPressed,
          borderRadius: radius,
          child: Padding(
            padding: const EdgeInsets.symmetric(
              horizontal: AppSpace.m,
              vertical: AppSpace.l,
            ),
            child: Column(
              children: [
                icon,
                const SizedBox(height: AppSpace.s),
                OneLineText(
                  title,
                  style: AppType.headline.copyWith(
                    fontWeight: FontWeight.w700,
                    color: Colors.white,
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

/// A quiet extra: icon and name, no box around them.
class _StartTool extends StatelessWidget {
  const _StartTool({
    super.key,
    required this.icon,
    required this.label,
    required this.tooltip,
    required this.onPressed,
  });

  final IconData icon;
  final String label;
  final String tooltip;
  final VoidCallback onPressed;

  @override
  Widget build(BuildContext context) {
    return Tooltip(
      message: tooltip,
      child: InkWell(
        onTap: onPressed,
        borderRadius: BorderRadius.circular(AppRadius.l),
        child: Padding(
          padding: const EdgeInsets.symmetric(
            horizontal: AppSpace.xs,
            vertical: AppSpace.m,
          ),
          child: Column(
            children: [
              Icon(icon, size: 24, color: AppTheme.ink),
              const SizedBox(height: AppSpace.s),
              OneLineText(
                label,
                style: AppType.caption.copyWith(
                  color: AppTheme.ink,
                  fontWeight: FontWeight.w500,
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

/// Cover from the project's first frame; the movie icon while loading or
/// when no frame could be read.
class _ProjectCover extends StatelessWidget {
  const _ProjectCover({required this.cover});

  final Future<String?> cover;

  static const _width = 64.0;
  static const _height = 80.0;

  @override
  Widget build(BuildContext context) {
    const placeholder = ColoredBox(
      color: AppTheme.surfaceElevated,
      child: Center(child: Icon(Icons.movie_outlined, color: AppTheme.muted)),
    );
    return ClipRRect(
      borderRadius: BorderRadius.circular(AppRadius.s),
      child: SizedBox(
        width: _width,
        height: _height,
        child: FutureBuilder<String?>(
          future: cover,
          builder: (context, snapshot) {
            final path = snapshot.data;
            if (path == null) return placeholder;
            return Image.file(
              File(path),
              fit: BoxFit.cover,
              gaplessPlayback: true,
              errorBuilder: (_, _, _) => placeholder,
            );
          },
        ),
      ),
    );
  }
}

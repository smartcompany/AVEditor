import 'dart:async';
import 'dart:io';
import 'dart:math' as math;

import 'package:aveditor/l10n/app_localizations.dart';
import 'package:aveditor/l10n/l10n_extensions.dart';
import 'package:aveditor/models/showcase_clip.dart';
import 'package:aveditor/navigation/editor_route.dart';
import 'package:aveditor/screens/export_share_screen.dart';
import 'package:aveditor/screens/photo/photo_hub_screen.dart';
import 'package:aveditor/screens/photo/photo_share_screen.dart';
import 'package:aveditor/screens/notices_screen.dart';
import 'package:aveditor/screens/settings_screen.dart';
import 'package:aveditor/services/analytics_service.dart';
import 'package:aveditor/services/auto_cut/auto_cut_service.dart';
import 'package:aveditor/services/auto_cut/auto_cut_theme_service.dart';
import 'package:aveditor/screens/all_in_one_screen.dart';
import 'package:aveditor/screens/auto_cut_start_screen.dart';
import 'package:aveditor/utils/error_props.dart';
import 'package:aveditor/utils/pick_error_message.dart';
import 'package:aveditor/services/credit_service.dart';
import 'package:aveditor/services/experiment_service.dart';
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
import 'package:aveditor/widgets/home_showcase.dart';
import 'package:aveditor/widgets/notification_preference_sheet.dart';
import 'package:flutter/material.dart';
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
    AutoCutThemeService.shared.addListener(_onToolsChanged);
    CreditService.instance.addListener(_onToolsChanged);
    _loadProjects();
  }

  @override
  void dispose() {
    AutoCutThemeService.shared.removeListener(_onToolsChanged);
    CreditService.instance.removeListener(_onToolsChanged);
    super.dispose();
  }

  /// The server's themes and prices decide which tools there are.
  void _onToolsChanged() {
    setState(() {});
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
    bool startEmpty = false,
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
          startEmpty: startEmpty,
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
    // Soft notification prefs: after first return from the editor to Home
    // (never before the soft popup — draft scheduling waits for this).
    if (!mounted) return;
    // A tapped reminder went on to another video: nobody is on Home.
    if (!(ModalRoute.of(context)?.isCurrent ?? true)) return;
    await NotificationPreferenceSheet.ensurePrompted(context);
    if (!mounted) return;
    final l10n = context.l10n;
    await RetentionNotificationService.instance.flushPendingDraftAbandon(
      title: l10n.pushDraftTitle,
      body24: l10n.pushDraftBody24,
      body72: l10n.pushDraftBody72,
    );
  }

  bool _showcaseLogged = false;

  List<ShowcaseCue> _showcaseCues(AppLocalizations l10n) => ShowcaseClip.cues([
    l10n.showcaseCaption1,
    l10n.showcaseCaption2,
    l10n.showcaseCaption3,
  ]);

  void _logShowcaseOnce() {
    if (_showcaseLogged) return;
    _showcaseLogged = true;
    AnalyticsService.instance.log('showcase_view');
  }

  /// "Caption my video": the user's own gallery, then the editor with the AI
  /// captions sheet already open (nothing runs until they start it there).
  Future<void> _captionMyVideo() async {
    if (_loading) return;
    AnalyticsService.instance.log('showcase_caption_tap');
    await _pickGallery(startWithCaptions: true);
  }

  /// Home new video: the gallery first, or an empty project where the video
  /// is added, as the A/B test says.
  Future<void> _openNewVideo() async {
    if (!mounted || _picking || _loading || _openingProjectId != null) return;
    if (ExperimentService.shared.enter(ExperimentService.newVideoIntro) !=
        ExperimentService.empty) {
      await _pickGallery();
      return;
    }
    _picking = true;
    final String projectId;
    try {
      projectId = await _projectStorage.createBlank();
    } catch (e, st) {
      AnalyticsService.instance.log('project_create_failed', errorProps(e));
      if (mounted) _showPickError(e, st);
      return;
    } finally {
      _picking = false;
    }
    await _openEditor(projectId, startEmpty: true, isNew: true);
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
      if (startWithCaptions) 'from': 'showcase',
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
        if (startWithCaptions) 'from': 'showcase',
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
    final showProjectsHeader = _projectsLoading || _projects.isNotEmpty;

    return Scaffold(
      appBar: AppBar(
        centerTitle: false,
        titleSpacing: AppSpace.page,
        toolbarHeight: 64,
        title: Text(l10n.appTitle, style: AppType.largeTitle),
        actions: [
          IconButton(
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
      ),
      body: SafeArea(
        child: Column(
          children: [
            Expanded(
              child: CustomScrollView(
                slivers: [
                  SliverPadding(
                    padding: const EdgeInsets.fromLTRB(
                      AppSpace.page,
                      AppSpace.s,
                      AppSpace.page,
                      0,
                    ),
                    sliver: SliverToBoxAdapter(child: _buildStart(l10n)),
                  ),
                  if (showProjectsHeader)
                    SliverPadding(
                      padding: const EdgeInsets.fromLTRB(
                        AppSpace.page,
                        AppSpace.xxl,
                        AppSpace.s,
                        AppSpace.xs,
                      ),
                      sliver: SliverToBoxAdapter(
                        child: _buildProjectsHeader(l10n),
                      ),
                    ),
                  _buildProjects(l10n),
                ],
              ),
            ),
            if (_selecting && _projects.isNotEmpty) _buildDeleteBar(l10n),
          ],
        ),
      ),
    );
  }

  /// Import progress, or the ways to begin: one main action, quiet extras.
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
    final magicTools = [
      if (PlatformHelper.supportsGallery &&
          AutoCutThemeService.shared.themes.isNotEmpty)
        _MagicTool(
          icon: Icons.auto_awesome_rounded,
          label: l10n.autoCut,
          tooltip: l10n.autoCutHint,
          onPressed: _openAutoCut,
        ),
      if (PlatformHelper.supportsGallery && allInOneAvailable)
        _MagicTool(
          icon: Icons.movie_filter_rounded,
          label: l10n.allInOne,
          tooltip: l10n.allInOneHint,
          onPressed: _openAllInOne,
        ),
    ];
    final tools = [
      if (PlatformHelper.supportsFilePicker)
        _StartTool(
          icon: Icons.folder_open_rounded,
          label: l10n.homeToolFiles,
          tooltip: l10n.pickFromFiles,
          onPressed: _pickFiles,
        ),
      if (PlatformHelper.supportsCamera)
        _StartTool(
          icon: Icons.videocam_outlined,
          label: l10n.homeToolRecord,
          tooltip: l10n.recordVideo,
          onPressed: _pickCamera,
        ),
      if (PlatformHelper.supportsGallery)
        _StartTool(
          icon: Icons.photo_filter_outlined,
          label: l10n.homeToolPhoto,
          tooltip: l10n.photoEditTitle,
          onPressed: _openPhotoTools,
        ),
      if (PlatformHelper.supportsGallery)
        _StartTool(
          icon: Icons.send_rounded,
          label: l10n.homeToolShare,
          tooltip: l10n.shareMyContent,
          onPressed: _openShareMyContent,
        ),
    ];
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        if (PlatformHelper.supportsGallery)
          IntrinsicHeight(
            child: Row(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Expanded(
                  child: _StartButton(
                    key: const Key('home-new-video'),
                    icon: Icons.add_rounded,
                    title: l10n.homeNewVideo,
                    hint: l10n.homeNewVideoHint,
                    tooltip: l10n.pickFromGallery,
                    color: AppTheme.accent,
                    onPressed: _openNewVideo,
                  ),
                ),
                const SizedBox(width: AppSpace.m),
                Expanded(
                  child: _StartButton(
                    key: const Key('home-cut-video'),
                    icon: Icons.content_cut_rounded,
                    title: l10n.homeCutVideo,
                    hint: l10n.homeCutVideoHint,
                    tooltip: l10n.homeCutVideoHint,
                    color: AppTheme.surfaceElevated,
                    onPressed: _openVideoCut,
                  ),
                ),
              ],
            ),
          ),
        if (magicTools.isNotEmpty) ...[
          const SizedBox(height: AppSpace.m),
          Row(
            spacing: AppSpace.m,
            children: [for (final tool in magicTools) Expanded(child: tool)],
          ),
        ],
        if (tools.isNotEmpty) ...[
          const SizedBox(height: AppSpace.m),
          Row(children: [for (final tool in tools) Expanded(child: tool)]),
        ],
      ],
    );
  }

  Widget _buildProjectsHeader(AppLocalizations l10n) {
    return SizedBox(
      height: 44,
      child: Row(
        children: [
          Expanded(child: Text(l10n.projectsSection, style: AppType.title)),
          if (!_projectsLoading && _projects.isNotEmpty)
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
      return const SliverFillRemaining(
        hasScrollBody: false,
        child: Center(child: CircularProgressIndicator(strokeWidth: 2.5)),
      );
    }
    if (_projects.isEmpty) {
      if (_loading) return const SliverToBoxAdapter(child: SizedBox.shrink());
      // First run: show what the app makes instead of an empty list.
      if (PlatformHelper.supportsGallery) {
        _logShowcaseOnce();
        return SliverPadding(
          padding: const EdgeInsets.fromLTRB(
            AppSpace.page,
            AppSpace.xxl,
            AppSpace.page,
            AppSpace.xl,
          ),
          sliver: SliverToBoxAdapter(
            child: HomeShowcase(
              title: l10n.homeShowcaseTitle,
              body: l10n.homeShowcaseBody,
              buttonLabel: l10n.homeShowcaseCaptionMine,
              badge: l10n.homeShowcaseBadge,
              cues: _showcaseCues(l10n),
              onCaptionMine: () => unawaited(_captionMyVideo()),
            ),
          ),
        );
      }
      return SliverFillRemaining(
        hasScrollBody: false,
        child: _EmptyProjects(
          title: l10n.homeEmptyTitle,
          body: l10n.homeEmptyBody,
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

/// One of the two ways to begin: edit into a new video, or cut one.
class _StartButton extends StatelessWidget {
  const _StartButton({
    super.key,
    required this.icon,
    required this.title,
    required this.hint,
    required this.tooltip,
    required this.color,
    required this.onPressed,
  });

  final IconData icon;
  final String title;
  final String hint;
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
            padding: const EdgeInsets.all(AppSpace.l),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Icon(icon, size: 28, color: Colors.white),
                const SizedBox(height: AppSpace.m),
                OneLineText(
                  title,
                  alignment: Alignment.centerLeft,
                  style: AppType.title.copyWith(
                    fontSize: 18,
                    color: Colors.white,
                  ),
                ),
                const SizedBox(height: 3),
                OneLineText(
                  hint,
                  alignment: Alignment.centerLeft,
                  style: AppType.caption.copyWith(
                    color: Colors.white.withValues(alpha: 0.88),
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

/// A way to let the app make the video: half as wide as the row, tinted with
/// [AppTheme.magic].
class _MagicTool extends StatelessWidget {
  const _MagicTool({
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
    final radius = BorderRadius.circular(AppRadius.l);
    return Tooltip(
      message: tooltip,
      child: Material(
        color: AppTheme.surface,
        borderRadius: radius,
        child: InkWell(
          onTap: onPressed,
          borderRadius: radius,
          child: Ink(
            decoration: BoxDecoration(
              gradient: AppTheme.magic.withOpacity(0.24),
              borderRadius: radius,
            ),
            padding: const EdgeInsets.all(AppSpace.l),
            child: Row(
              children: [
                ShaderMask(
                  blendMode: BlendMode.srcIn,
                  shaderCallback: AppTheme.magic.createShader,
                  child: Icon(icon, size: 24, color: AppTheme.ink),
                ),
                const SizedBox(width: AppSpace.m),
                Expanded(
                  child: OneLineText(
                    label,
                    alignment: Alignment.centerLeft,
                    style: AppType.body.copyWith(
                      color: AppTheme.ink,
                      fontWeight: FontWeight.w600,
                    ),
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

class _EmptyProjects extends StatelessWidget {
  const _EmptyProjects({required this.title, required this.body});

  final String title;
  final String body;

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.all(AppSpace.xxl),
      child: Column(
        mainAxisAlignment: MainAxisAlignment.center,
        children: [
          Icon(
            Icons.movie_creation_outlined,
            size: 40,
            color: AppTheme.muted.withValues(alpha: 0.6),
          ),
          const SizedBox(height: AppSpace.l),
          Text(title, textAlign: TextAlign.center, style: AppType.headline),
          const SizedBox(height: AppSpace.xs),
          Text(body, textAlign: TextAlign.center, style: AppType.caption),
        ],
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

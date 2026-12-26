import 'dart:async';
import 'dart:io';

import 'package:aveditor/models/export_quality_profile.dart';
import 'package:aveditor/services/analytics_service.dart';
import 'package:aveditor/services/auto_cut/auto_cut_service.dart';
import 'package:aveditor/services/auto_cut/auto_cut_theme_service.dart';
import 'package:aveditor/services/auto_cut/recent_clips.dart';
import 'package:aveditor/services/background_task_service.dart';
import 'package:aveditor/services/export_service.dart';
import 'package:aveditor/services/media_pick_batch.dart';
import 'package:aveditor/services/native_video_engine.dart';
import 'package:aveditor/services/project_storage_service.dart';
import 'package:aveditor/utils/error_props.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/widgets.dart';
import 'package:path/path.dart' as p;
import 'package:path_provider/path_provider.dart';
import 'package:photo_manager/photo_manager.dart';
import 'package:shared_preferences/shared_preferences.dart';

/// A finished cut of the user's latest videos, made before they asked.
class SuggestedCut {
  const SuggestedCut({required this.result, required this.previewPath});

  /// Its project is not among the user's until [AutoCutSuggestionService.take].
  final AutoCutResult result;

  /// The cut as a small video file, for the card on Home.
  final String previewPath;
}

/// Makes an auto cut of the user's latest videos for Home, so people who open
/// the gallery and close it again still see what comes out of their own clips.
///
/// iPhone only (Android gives the app no library access), and only with full
/// access already given: it never brings up a system question. Everything is
/// made on the phone. The same videos are offered once.
class AutoCutSuggestionService extends ChangeNotifier {
  AutoCutSuggestionService._();

  static final AutoCutSuggestionService shared = AutoCutSuggestionService._();

  static const _afterKey = 'auto_cut_suggest_after';
  static const _offKey = 'auto_cut_suggest_off';

  /// Latest library videos looked at to find a few good ones.
  static const _lookAt = 40;

  SuggestedCut? _ready;
  bool _making = false;

  /// Goes up to call off the cut being made.
  int _run = 0;
  bool _busy = false;

  /// Asked for again while a called-off cut was still winding down.
  bool _again = false;
  bool _exporting = false;
  bool _shownLogged = false;

  SuggestedCut? get ready => _ready;

  /// Enough videos were found and their cut is on the way.
  bool get making => _making;

  /// Starts a cut when there is something new to show. Cheap otherwise.
  Future<void> refresh() async {
    if (kIsWeb || !Platform.isIOS) return;
    if (_busy) {
      _again = !_making;
      return;
    }
    if (_ready != null) return;
    if (AutoCutThemeService.shared.themes.isEmpty) return;
    if (BackgroundTaskService.instance.isBusy) return;
    _busy = true;
    final run = ++_run;
    try {
      await _make(run);
    } catch (error, stack) {
      // Called off, or iOS stopped the encoder of an app that was left.
      final left =
          WidgetsBinding.instance.lifecycleState != AppLifecycleState.resumed;
      if (run != _run || left) return;
      debugPrint('[AutoCutSuggestion] failed: $error\n$stack');
      AnalyticsService.instance.log(
        'auto_cut_suggest_failed',
        errorProps(error),
      );
      // The same videos would fail again on every visit to Home.
      await skipCurrentClips();
    } finally {
      _busy = false;
      _setMaking(false);
      if (_again) {
        _again = false;
        unawaited(refresh());
      }
    }
  }

  void _setMaking(bool value) {
    if (_making == value) return;
    _making = value;
    notifyListeners();
  }

  Future<void> _make(int run) async {
    final prefs = await SharedPreferences.getInstance();
    if (prefs.getBool(_offKey) ?? false) return;
    final batch = await _recentClips(prefs);
    if (batch == null || run != _run) return;

    _setMaking(true);
    final started = DateTime.now();
    final root = await _root();
    if (await root.exists()) await root.delete(recursive: true);
    final storage = ProjectStorageService(rootOverride: root);
    final result = await AutoCutService(
      storage: storage,
    ).create(batch, AutoCutThemeService.shared.themes);
    if (run != _run) return;

    final project = await storage.load(result.projectId);
    if (project == null) throw StateError('project_not_found');
    // One export at a time: the user may have started one meanwhile.
    if (run != _run || BackgroundTaskService.instance.isBusy) return;
    _exporting = true;
    final String exported;
    try {
      exported = await const ExportService().exportToFile(
        project,
        quality: ExportQualityProfile.smaller,
      );
    } finally {
      _exporting = false;
    }
    if (run != _run) {
      await File(exported).delete();
      return;
    }
    final preview = await File(exported).rename(p.join(root.path, 'cut.mp4'));
    _shownLogged = false;
    _ready = SuggestedCut(result: result, previewPath: preview.path);
    _making = false;
    notifyListeners();
    AnalyticsService.instance.log('auto_cut_suggest_made', {
      'theme': result.first.themeId,
      'count': batch.items.length,
      'music': result.first.music != null,
      'make_ms': DateTime.now().difference(started).inMilliseconds,
    });
  }

  /// Null without full access or enough new videos on the phone itself.
  Future<MediaPickBatch?> _recentClips(SharedPreferences prefs) async {
    final access = await PhotoManager.getPermissionState(
      requestOption: const PermissionRequestOption(
        iosAccessLevel: IosAccessLevel.readWrite,
      ),
    );
    // With limited access iOS may ask to choose more photos.
    if (access != PermissionState.authorized) {
      debugPrint('[AutoCutSuggestion] library access: ${access.name}');
      return null;
    }
    final albums = await PhotoManager.getAssetPathList(
      type: RequestType.video,
      onlyAll: true,
      filterOption: FilterOptionGroup(
        orders: [const OrderOption(type: OrderOptionType.createDate)],
      ),
    );
    if (albums.isEmpty) return null;
    final afterMs = prefs.getInt(_afterKey);
    final after = afterMs == null
        ? null
        : DateTime.fromMillisecondsSinceEpoch(afterMs);
    final assets = <AssetEntity>[];
    final clips = <LibraryClip>[];
    for (final asset in await albums.first.getAssetListPaged(
      page: 0,
      size: _lookAt,
    )) {
      // Newest first: from here on all are old.
      if (after != null && !asset.createDateTime.isAfter(after)) break;
      if (!await asset.isLocallyAvailable()) continue;
      assets.add(asset);
      clips.add(LibraryClip.of(asset, fileName: await asset.titleAsync));
    }
    final picked = pickRecentClips(clips);
    debugPrint(
      '[AutoCutSuggestion] ${picked.length} of ${clips.length} local videos',
    );
    final items = <MediaPickItem>[];
    for (final index in picked) {
      final file = await assets[index].file;
      if (file == null || !await file.exists()) continue;
      items.add(
        MediaPickItem(
          path: file.path,
          libraryAssetId: assets[index].id,
          duration: clips[index].length,
          copyIntoProject: false,
        ),
      );
    }
    return items.length < kSuggestMinClips ? null : MediaPickBatch(items: items);
  }

  /// Caches: iOS may clear it, and it is not part of the user's backup.
  static Future<Directory> _root() async => Directory(
    p.join((await getApplicationCacheDirectory()).path, 'auto_cut_suggestion'),
  );

  /// The user starts something of their own: the phone is theirs. A cut that
  /// is already done stays.
  void stop() {
    if (!_busy) return;
    _run++;
    _again = false;
    _setMaking(false);
    if (_exporting) unawaited(NativeVideoEngine.instance.cancelExport());
  }

  /// Only videos taken from now on are worth suggesting: these were shown, or
  /// the user picked their own.
  Future<void> skipCurrentClips() async {
    final prefs = await SharedPreferences.getInstance();
    await prefs.setInt(_afterKey, DateTime.now().millisecondsSinceEpoch);
  }

  /// The finished cut is on screen.
  void shown() {
    if (_shownLogged) return;
    _shownLogged = true;
    AnalyticsService.instance.log('auto_cut_suggest_shown');
    unawaited(skipCurrentClips());
  }

  /// Moves the cut to the user's projects ([into]) to open it there.
  Future<AutoCutResult?> take(ProjectStorageService into) async {
    final cut = _ready;
    if (cut == null) return null;
    AnalyticsService.instance.log('auto_cut_suggest_open', {
      'theme': cut.result.first.themeId,
    });
    _ready = null;
    notifyListeners();
    await into.adopt(
      cut.result.projectId,
      from: ProjectStorageService(rootOverride: await _root()),
    );
    return cut.result;
  }

  /// Closed by the user: they do not want these, now or later.
  Future<void> hide() async {
    AnalyticsService.instance.log('auto_cut_suggest_hide');
    _ready = null;
    notifyListeners();
    final prefs = await SharedPreferences.getInstance();
    await prefs.setBool(_offKey, true);
    final root = await _root();
    if (await root.exists()) await root.delete(recursive: true);
  }
}

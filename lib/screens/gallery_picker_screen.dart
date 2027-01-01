import 'dart:async';
import 'dart:io';

import 'package:aveditor/l10n/app_localizations.dart';
import 'package:aveditor/l10n/l10n_extensions.dart';
import 'package:aveditor/models/background_template.dart';
import 'package:aveditor/models/media_asset.dart';
import 'package:aveditor/services/background_catalog_service.dart';
import 'package:aveditor/services/media_concat_service.dart';
import 'package:aveditor/services/media_pick_batch.dart';
import 'package:aveditor/theme/app_theme.dart';
import 'package:aveditor/utils/duration_format.dart';
import 'package:aveditor/utils/gallery_albums.dart';
import 'package:aveditor/widgets/gallery_filter_tabs.dart';
import 'package:aveditor/widgets/gallery_purpose_note.dart';
import 'package:aveditor/widgets/video_trim_bar.dart';
import 'package:flutter/foundation.dart';
import 'package:aveditor/services/analytics_service.dart';
import 'package:flutter/material.dart';
import 'package:file_selector/file_selector.dart';
import 'package:flutter/services.dart';
import 'package:image_picker/image_picker.dart';
import 'package:photo_manager/photo_manager.dart';
import 'package:video_player/video_player.dart';

/// Result of [GalleryPickerScreen.open] — library assets and/or backgrounds.
@immutable
class GalleryPickerResult {
  const GalleryPickerResult({
    this.assets = const [],
    this.files = const [],
    this.backgroundItems = const [],
    this.imageHoldDuration,
    this.trims = const {},
  });

  final List<AssetEntity> assets;

  /// Start/end picked in the preview's trim bar, by [AssetEntity.id]. Assets
  /// without an entry are used whole.
  final Map<String, GalleryTrim> trims;

  /// Android: files from the system photo picker, in selection order. The app
  /// holds no photo/video read permission there, so they are copied in.
  final List<XFile> files;

  /// Local file paths for selected background templates (ready to import).
  /// Picked backgrounds, ready to import (motion loops carry their trim).
  final List<MediaPickItem> backgroundItems;

  /// Hold length for stills in [backgroundItems] (typically 5s).
  final Duration? imageHoldDuration;

  bool get isEmpty =>
      assets.isEmpty && files.isEmpty && backgroundItems.isEmpty;
}

/// A range of a library video chosen in the preview.
@immutable
class GalleryTrim {
  const GalleryTrim({required this.start, required this.end});

  final Duration start;
  final Duration end;

  Duration get length => end - start;
}

/// What the preview hands back to the grid.
class _PreviewResult {
  const _PreviewResult({required this.trim});

  /// Null when the whole clip is kept.
  final GalleryTrim? trim;
}

/// What the picker is for.
enum GalleryPickerMode {
  /// Editor import from the photo library: photos + videos, multi-select.
  editorImport,

  /// Server-driven background stills only (timeline + → 배경).
  backgrounds,

  /// Share flow: exactly one library video, so the Photos id travels with it.
  singleVideo,

  /// Photo tools (collage, canvas, batch edit): photos only, up to
  /// [GalleryPickerScreen.maxCount].
  photos,

  /// Home share: one photo or video, as it is (no trim).
  shareOne,
}

/// Custom multi-select gallery: tap a tile to pick it; the corner button or a
/// long press opens the preview (play, trim). On top: a menu of albums and tabs
/// of media kinds.
/// [GalleryPickerMode.backgrounds] shows the server-driven background
/// stills instead — the two are separate screens, never tabs of one.
class GalleryPickerScreen extends StatefulWidget {
  const GalleryPickerScreen({
    super.key,
    required this.mode,
    this.frameAspect,
    this.maxCount,
    this.purpose,
  });

  final GalleryPickerMode mode;

  /// Shows what the AI will do with the pick above the grid; null: no line.
  final GalleryPurpose? purpose;

  /// Most items that can be picked; null: no limit. 1 replaces the pick.
  final int? maxCount;

  /// Project frame width / height: motion backgrounds download the variant
  /// that fills it. Null: the portrait default.
  final double? frameAspect;

  /// Android lists no library itself (no READ_MEDIA_* permission, Play photo
  /// policy): the gallery tab hands off to the system photo picker.
  static bool get usesSystemPicker => Platform.isAndroid;

  /// Mac: media lives in Finder folders more than in Photos, so the library
  /// modes open the system file panel. Backgrounds keep the in-app grid.
  static bool get usesFilePanel => Platform.isMacOS;

  /// Opens the picker and returns a [GalleryPickerResult], or null if cancelled.
  static Future<GalleryPickerResult?> open(
    BuildContext context, {
    required GalleryPickerMode mode,
    double? frameAspect,
    int? maxCount,
    GalleryPurpose? purpose,

    /// Runs as the system photo picker opens instead of the grid (see
    /// [VideoImportService.pickFromGallery]).
    VoidCallback? onSystemPicker,
  }) async {
    if (defaultTargetPlatform == TargetPlatform.iOS &&
        mode != GalleryPickerMode.backgrounds) {
      // No photo access works like iOS private access: the system picker
      // needs none, so it opens straight away instead of an empty grid.
      final permission = await PhotoManager.requestPermissionExtend(
        requestOption: const PermissionRequestOption(
          iosAccessLevel: IosAccessLevel.readWrite,
        ),
      );
      if (!permission.hasAccess) {
        onSystemPicker?.call();
        return _openWithoutAccess(mode, maxCount, permission);
      }
      if (!context.mounted) return null;
    } else if (usesFilePanel && mode != GalleryPickerMode.backgrounds) {
      return _openFilePanel(mode, maxCount);
    }
    return Navigator.of(context).push<GalleryPickerResult>(
      MaterialPageRoute<GalleryPickerResult>(
        fullscreenDialog: true,
        builder: (_) => GalleryPickerScreen(
          mode: mode,
          frameAspect: frameAspect,
          maxCount: maxCount,
          purpose: purpose,
        ),
      ),
    );
  }

  static Future<GalleryPickerResult?> _openWithoutAccess(
    GalleryPickerMode mode,
    int? maxCount,
    PermissionState permission,
  ) async {
    AnalyticsService.instance.log('gallery_access', {
      'mode': mode.name,
      'access': permission.name,
      'count': -1,
    });
    final files = await _pickWithSystemPicker(mode, maxCount);
    AnalyticsService.instance.log('gallery_denied_picker', {
      'mode': mode.name,
      'access': permission.name,
      'count': files.length,
    });
    return files.isEmpty ? null : GalleryPickerResult(files: files);
  }

  /// The system photo picker (Android always, iOS without photo access):
  /// picked files in selection order, empty when cancelled.
  static Future<List<XFile>> _pickWithSystemPicker(
    GalleryPickerMode mode,
    int? maxCount,
  ) async {
    final picker = ImagePicker();
    switch (mode) {
      case GalleryPickerMode.singleVideo:
        return [?await picker.pickVideo(source: ImageSource.gallery)];
      case GalleryPickerMode.shareOne:
        return [?await picker.pickMedia()];
      case GalleryPickerMode.photos:
        return maxCount == 1
            ? [?await picker.pickImage(source: ImageSource.gallery)]
            : await picker.pickMultiImage(limit: maxCount);
      case GalleryPickerMode.editorImport:
      case GalleryPickerMode.backgrounds:
        return maxCount == 1
            ? [?await picker.pickMedia()]
            : await picker.pickMultipleMedia(limit: maxCount);
    }
  }

  static Future<GalleryPickerResult?> _openFilePanel(
    GalleryPickerMode mode,
    int? maxCount,
  ) async {
    final videos = [
      for (final e in MediaConcatService.videoExtensions)
        e.replaceFirst('.', ''),
    ];
    final images = [
      for (final e in MediaConcatService.imageExtensions)
        e.replaceFirst('.', ''),
    ];
    final extensions = switch (mode) {
      GalleryPickerMode.singleVideo => videos,
      GalleryPickerMode.photos => images,
      _ => [...videos, ...images],
    };
    final group = XTypeGroup(label: 'media', extensions: extensions);
    final single =
        maxCount == 1 ||
        mode == GalleryPickerMode.singleVideo ||
        mode == GalleryPickerMode.shareOne;
    final List<XFile> files;
    if (single) {
      final file = await openFile(acceptedTypeGroups: [group]);
      files = file == null ? const [] : [file];
    } else {
      files = await openFiles(acceptedTypeGroups: [group]);
    }
    if (files.isEmpty) return null;
    final limit = maxCount;
    return GalleryPickerResult(
      files: limit != null && files.length > limit
          ? files.sublist(0, limit)
          : files,
    );
  }

  @override
  State<GalleryPickerScreen> createState() => _GalleryPickerScreenState();
}

class _GalleryPickerScreenState extends State<GalleryPickerScreen>
    with AnalyticsScreen {
  @override
  String get analyticsScreen => 'gallery';

  static const _pageSize = 80;
  static const _thumbSize = ThumbnailSize.square(300);

  final List<AssetEntity> _assets = [];
  final List<AssetEntity> _selected = [];
  final Map<String, GalleryTrim> _trims = {};
  final Map<String, Uint8List?> _thumbCache = {};
  final List<BackgroundTemplate> _selectedBackgrounds = [];

  AssetPathEntity? _album;
  List<AssetPathEntity> _albums = const [];

  /// Media kinds this screen can pick, in tab order. The first one is open at
  /// the start: with videos allowed, people see their latest videos first.
  late final List<GalleryKind> _kinds = _singleVideo
      ? const [GalleryKind.video]
      : _photosOnly
      ? const [GalleryKind.photo, GalleryKind.live]
      : GalleryKind.values;
  late GalleryKind _kind = _kinds.first;

  /// Grows with every album / kind change, so a slower earlier load cannot
  /// put its items into the new tab.
  int _loadId = 0;
  PermissionState _permission = PermissionState.notDetermined;
  bool _loading = true;
  bool _loadingMore = false;
  bool _hasMore = true;
  int _page = 0;
  String? _error;
  bool _confirmingBackgrounds = false;

  final _bgService = BackgroundCatalogService.instance;

  bool get _singleVideo => widget.mode == GalleryPickerMode.singleVideo;

  bool get _photosOnly => widget.mode == GalleryPickerMode.photos;

  /// One pick at a time: a new pick replaces the previous one.
  bool get _shareOne => widget.mode == GalleryPickerMode.shareOne;

  bool get _singlePick => _singleVideo || _shareOne || widget.maxCount == 1;

  bool get _backgroundsOnly => widget.mode == GalleryPickerMode.backgrounds;

  bool get usesSystemPicker => GalleryPickerScreen.usesSystemPicker;

  bool _openingSystemPicker = false;

  /// Items the library holds for this screen (all of them, or only the ones
  /// shared under limited access); null until access is known.
  int? _libraryCount;

  /// Set when the screen closes with a pick, so [dispose] logs only closes
  /// without one.
  bool _picked = false;
  final DateTime _openedAt = DateTime.now();

  /// Taps that picked / unpicked a tile and previews opened, so the logs
  /// show whether people browse, look closer or choose before leaving.
  int _selectTaps = 0;
  int _unselectTaps = 0;
  int _previews = 0;

  RequestType get _requestType => _singleVideo
      ? RequestType.video
      : _photosOnly
      ? RequestType.image
      : RequestType.common;

  @override
  void initState() {
    super.initState();
    if (_backgroundsOnly) {
      // No photo library here — no permission prompt either.
    } else if (usesSystemPicker) {
      WidgetsBinding.instance.addPostFrameCallback(
        (_) => unawaited(_openSystemPicker()),
      );
    } else {
      unawaited(_bootstrap());
    }
    unawaited(_bgService.ensureInitialized());
    _bgService.addListener(_onBgCatalog);
  }

  @override
  void dispose() {
    _bgService.removeListener(_onBgCatalog);
    _logClosedWithoutPick();
    super.dispose();
  }

  /// Why people leave the library without a pick: no access, nothing shared,
  /// or a real cancel after looking.
  void _logClosedWithoutPick() {
    if (_picked || _backgroundsOnly || usesSystemPicker) return;
    AnalyticsService.instance.log('gallery_closed', {
      'mode': widget.mode.name,
      'access': _permission.name,
      'count': _libraryCount ?? -1,
      'kind': _kind.name,
      'shown': _assets.length,
      'selected': _selected.length,
      'secs': DateTime.now().difference(_openedAt).inSeconds,
      ..._interactionProps,
    });
  }

  Map<String, Object> get _interactionProps => {
    'select_taps': _selectTaps,
    'unselect_taps': _unselectTaps,
    'previews': _previews,
  };

  void _onBgCatalog() {
    if (mounted) setState(() {});
  }

  PermissionRequestOption get _permissionOption => PermissionRequestOption(
    iosAccessLevel: IosAccessLevel.readWrite,
    androidPermission: AndroidPermission(
      type: _requestType,
      mediaLocation: false,
    ),
  );

  Future<void> _bootstrap() async {
    setState(() {
      _loading = true;
      _error = null;
    });

    final permission = await PhotoManager.requestPermissionExtend(
      requestOption: _permissionOption,
    );
    if (!mounted) return;

    if (!permission.hasAccess) {
      _logAccess(permission, count: null);
      setState(() {
        _permission = permission;
        _loading = false;
        _error = context.l10n.permissionPhotosDenied;
      });
      return;
    }

    final albums = await PhotoManager.getAssetPathList(
      type: _requestType,
      onlyAll: false,
      hasAll: true,
    );
    if (!mounted) return;

    final album = albums.isEmpty
        ? null
        : albums.firstWhere((a) => a.isAll, orElse: () => albums.first);
    final count = album == null ? 0 : await album.assetCountAsync;
    if (!mounted) return;
    _libraryCount = count;
    _logAccess(permission, count: count);

    setState(() {
      _permission = permission;
      _albums = [?album];
      _album = album;
    });
    unawaited(_loadOtherAlbums(albums));
    await _reloadAssets();
  }

  /// The other albums join the menu once it is known they hold something; the
  /// first grid does not wait for that.
  Future<void> _loadOtherAlbums(List<AssetPathEntity> albums) async {
    final others = [
      for (final album in albums)
        if (album.id != _album?.id && !album.repeatsKindTab) album,
    ];
    final counts = await Future.wait([
      for (final album in others)
        album.assetCountAsync.catchError((Object _) => 0),
    ]);
    if (!mounted) return;
    setState(() {
      _albums = [
        ..._albums.take(1),
        for (final (i, album) in others.indexed)
          if (counts[i] > 0) album,
      ];
    });
  }

  void _selectAlbum(AssetPathEntity album) {
    if (album.id == _album?.id) return;
    setState(() => _album = album);
    _onFilterChanged();
  }

  void _selectKind(GalleryKind kind) {
    if (kind == _kind) return;
    setState(() => _kind = kind);
    _onFilterChanged();
  }

  void _onFilterChanged() {
    AnalyticsService.instance.log('gallery_filter', {
      'kind': _kind.name,
      'album': _album?.logName ?? 'none',
    });
    unawaited(_reloadAssets());
  }

  void _logAccess(PermissionState permission, {required int? count}) {
    AnalyticsService.instance.log('gallery_access', {
      'mode': widget.mode.name,
      'access': permission.name,
      'count': count ?? -1,
    });
  }

  Future<void> _reloadAssets() async {
    final loadId = ++_loadId;
    final album = _album?.ofKind(_kind);
    if (album == null) {
      setState(() {
        _assets.clear();
        _loading = false;
        _hasMore = false;
      });
      return;
    }

    setState(() {
      _loading = true;
      _error = null;
      _page = 0;
      _hasMore = true;
      _loadingMore = false;
      _assets.clear();
    });

    try {
      final page = await album.getAssetListPaged(page: 0, size: _pageSize);
      if (!mounted || loadId != _loadId) return;
      setState(() {
        _assets.addAll(page);
        _page = 1;
        _hasMore = page.length >= _pageSize;
        _loading = false;
      });
      unawaited(_prefetchThumbs(page));
    } catch (e) {
      if (!mounted || loadId != _loadId) return;
      setState(() {
        _loading = false;
        _error = e.toString();
      });
    }
  }

  Future<void> _loadMore() async {
    final loadId = _loadId;
    final album = _album?.ofKind(_kind);
    if (album == null || _loading || _loadingMore || !_hasMore) return;
    setState(() => _loadingMore = true);
    try {
      final page = await album.getAssetListPaged(page: _page, size: _pageSize);
      if (!mounted || loadId != _loadId) return;
      setState(() {
        _assets.addAll(page);
        _page += 1;
        _hasMore = page.length >= _pageSize;
        _loadingMore = false;
      });
      unawaited(_prefetchThumbs(page));
    } catch (_) {
      if (!mounted || loadId != _loadId) return;
      setState(() => _loadingMore = false);
    }
  }

  Future<void> _prefetchThumbs(List<AssetEntity> assets) async {
    var dirty = false;
    for (final asset in assets) {
      if (_thumbCache.containsKey(asset.id)) continue;
      // iCloud / CloudPhotoLibrary can throw (e.g. domain error 1006).
      // Cache null so the cell falls back without crashing the picker.
      Uint8List? bytes;
      try {
        bytes = await asset.thumbnailDataWithSize(_thumbSize);
      } on PlatformException {
        bytes = null;
      } catch (_) {
        bytes = null;
      }
      if (!mounted) return;
      _thumbCache[asset.id] = bytes;
      dirty = true;
    }
    if (dirty && mounted) setState(() {});
  }

  Future<Uint8List?> _thumbFor(AssetEntity asset) async {
    final cached = _thumbCache[asset.id];
    if (cached != null || _thumbCache.containsKey(asset.id)) return cached;
    Uint8List? bytes;
    try {
      bytes = await asset.thumbnailDataWithSize(_thumbSize);
    } on PlatformException {
      bytes = null;
    } catch (_) {
      bytes = null;
    }
    _thumbCache[asset.id] = bytes;
    return bytes;
  }

  int? _selectionIndex(AssetEntity asset) {
    final index = _selected.indexWhere((e) => e.id == asset.id);
    return index < 0 ? null : index + 1;
  }

  void _toggleSelect(AssetEntity asset) {
    final index = _selected.indexWhere((e) => e.id == asset.id);
    final selecting = index < 0;
    final max = widget.maxCount;
    if (selecting && !_singlePick && max != null && _selected.length >= max) {
      ScaffoldMessenger.of(context)
        ..hideCurrentSnackBar()
        ..showSnackBar(
          SnackBar(content: Text(context.l10n.galleryMaxReached(max))),
        );
      return;
    }
    if (selecting) {
      _selectTaps++;
    } else {
      _unselectTaps++;
    }
    AnalyticsService.instance.log('gallery_select', {
      'on': selecting,
      'kind': asset.type == AssetType.video ? 'video' : 'image',
      'count': _selected.length + (selecting ? 1 : -1),
    });
    setState(() {
      if (!selecting) {
        _selected.removeAt(index);
        return;
      }
      // Single pick: a new pick replaces the previous one.
      if (_singlePick) _selected.clear();
      _selected.add(asset);
    });
  }

  Future<void> _openPreview(AssetEntity asset, {required String via}) async {
    _previews++;
    AnalyticsService.instance.log('gallery_preview', {
      'via': via,
      'kind': asset.type == AssetType.video ? 'video' : 'image',
    });
    final result = await Navigator.of(context).push<_PreviewResult>(
      MaterialPageRoute(
        builder: (_) => _MediaPreviewScreen(
          asset: asset,
          initialTrim: _trims[asset.id],
          canTrim: !_singleVideo && !_photosOnly && !_shareOne,
        ),
      ),
    );
    if (!mounted || result == null) return;
    final before = _trims[asset.id];
    final trim = result.trim;
    setState(() {
      if (trim == null) {
        _trims.remove(asset.id);
      } else {
        _trims[asset.id] = trim;
      }
    });
    // Trimming a clip means using it: pick it if it is not picked yet.
    final changed = before?.start != trim?.start || before?.end != trim?.end;
    if (trim != null && changed && _selectionIndex(asset) == null) {
      _toggleSelect(asset);
    }
  }

  Future<void> _openSystemPicker() async {
    if (_openingSystemPicker) return;
    setState(() => _openingSystemPicker = true);
    try {
      final files = await GalleryPickerScreen._pickWithSystemPicker(
        widget.mode,
        widget.maxCount,
      );
      if (!usesSystemPicker) {
        // iOS without photo access: the system picker needs none.
        AnalyticsService.instance.log('gallery_denied_picker', {
          'mode': widget.mode.name,
          'access': _permission.name,
          'count': files.length,
        });
      }
      if (!mounted || files.isEmpty) return;
      _picked = true;
      Navigator.of(context).pop(GalleryPickerResult(files: files));
    } finally {
      if (mounted) setState(() => _openingSystemPicker = false);
    }
  }

  void _confirmGallery() {
    if (_selected.isEmpty) return;
    _picked = true;
    AnalyticsService.instance.log('gallery_confirm', {
      'mode': widget.mode.name,
      'selected': _selected.length,
      'secs': DateTime.now().difference(_openedAt).inSeconds,
      ..._interactionProps,
    });
    Navigator.of(context).pop(
      GalleryPickerResult(
        assets: List<AssetEntity>.from(_selected),
        trims: {
          for (final asset in _selected)
            if (_trims[asset.id] != null) asset.id: _trims[asset.id]!,
        },
      ),
    );
  }

  Future<void> _confirmBackgrounds() async {
    if (_selectedBackgrounds.isEmpty || _confirmingBackgrounds) return;
    setState(() => _confirmingBackgrounds = true);
    try {
      final picked = <MediaPickItem>[];
      var hold = kDefaultBackgroundHoldDuration;
      for (final item in _selectedBackgrounds) {
        final path = await _bgService.materializeFile(
          item,
          frameAspect: widget.frameAspect,
        );
        if (item.animated) {
          // Seamless loop: the catalog length is the whole loop (10 s), so
          // adding it again right after joins without a jump.
          picked.add(
            MediaPickItem(
              path: path,
              trimStart: Duration.zero,
              trimEnd: item.defaultDuration,
            ),
          );
        } else {
          picked.add(MediaPickItem(path: path));
          hold = item.defaultDuration;
        }
      }
      if (!mounted) return;
      _picked = true;
      Navigator.of(context).pop(
        GalleryPickerResult(backgroundItems: picked, imageHoldDuration: hold),
      );
    } catch (e) {
      if (!mounted) return;
      setState(() => _confirmingBackgrounds = false);
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(context.l10n.galleryBackgroundsLoadFailed('$e')),
        ),
      );
    }
  }

  void _toggleBackground(BackgroundTemplate item) {
    setState(() {
      final i = _selectedBackgrounds.indexWhere((e) => e.id == item.id);
      if (i >= 0) {
        _selectedBackgrounds.removeAt(i);
      } else {
        _selectedBackgrounds.add(item);
      }
    });
  }

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    final onBackgrounds = _backgroundsOnly;
    final purpose = widget.purpose;
    return Scaffold(
      backgroundColor: AppTheme.background,
      appBar: AppBar(
        backgroundColor: AppTheme.background,
        automaticallyImplyLeading: false,
        leading: const SizedBox.shrink(),
        leadingWidth: 0,
        titleSpacing: onBackgrounds || usesSystemPicker ? 12 : 0,
        centerTitle: onBackgrounds || usesSystemPicker,
        title: onBackgrounds || usesSystemPicker
            ? _screenTitle(
                onBackgrounds
                    ? l10n.galleryTabBackgrounds
                    : l10n.galleryPickerTitle,
              )
            : GalleryAlbumMenu(
                albums: _albums,
                selectedId: _album?.id,
                onSelect: _selectAlbum,
              ),
        actions: [
          if (!onBackgrounds && !usesSystemPicker && _permission.isLimited)
            // Limited access: adds items the app may see ("Manage" read as
            // settings, so people missed it on an empty grid).
            TextButton.icon(
              onPressed: () async {
                await PhotoManager.presentLimited(type: _requestType);
                await _bootstrap();
              },
              icon: const Icon(Icons.add, size: 18),
              label: Text(l10n.galleryManageAccess),
            ),
          TextButton(
            onPressed: () => Navigator.of(context).pop(),
            child: Text(l10n.cancel),
          ),
        ],
        bottom: onBackgrounds || _album == null || _kinds.length < 2
            ? null
            : GalleryKindTabs(
                kinds: _kinds,
                selected: _kind,
                onSelect: _selectKind,
              ),
      ),
      body: Column(
        children: [
          if (purpose != null && _album != null)
            GalleryPurposeNote(purpose: purpose),
          Expanded(
            child: onBackgrounds ? _buildBackgroundsBody() : _buildBody(),
          ),
          if (onBackgrounds)
            _SelectionBar(
              count: _selectedBackgrounds.length,
              hint: l10n.galleryBackgroundsHint,
              onConfirm: _selectedBackgrounds.isEmpty || _confirmingBackgrounds
                  ? null
                  : () => unawaited(_confirmBackgrounds()),
              busy: _confirmingBackgrounds,
            )
          else if (!usesSystemPicker) ...[
            if (_selected.isNotEmpty && !_singlePick)
              _SelectedTray(
                assets: _selected,
                thumbFor: _thumbFor,
                onRemove: _toggleSelect,
                removeLabel: l10n.gallerySelectToggle,
              ),
            _SelectionBar(
              count: _selected.length,
              hint: l10n.galleryPickerHint,
              onConfirm: _selected.isEmpty ? null : _confirmGallery,
            ),
          ],
        ],
      ),
    );
  }

  Widget _screenTitle(String text) {
    return Text(
      text,
      style: TextStyle(color: AppTheme.ink, fontWeight: FontWeight.w600),
    );
  }

  Widget _buildBackgroundsBody() {
    if (_bgService.failed) {
      return Center(
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: 32),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              const Icon(Icons.wifi_off, size: 40, color: AppTheme.muted),
              const SizedBox(height: 12),
              Text(
                context.l10n.backgroundsOffline,
                key: const Key('backgrounds-offline'),
                textAlign: TextAlign.center,
                style: TextStyle(color: AppTheme.muted, fontSize: 15),
              ),
              const SizedBox(height: 12),
              TextButton(
                onPressed: () => unawaited(_bgService.refresh()),
                child: Text(context.l10n.retry),
              ),
            ],
          ),
        ),
      );
    }
    if (!_bgService.isReady) {
      return const Center(child: CircularProgressIndicator());
    }
    final items = _bgService.catalog.items;
    if (items.isEmpty) {
      return Center(
        child: Text(
          context.l10n.galleryBackgroundsEmpty,
          style: TextStyle(color: AppTheme.muted, fontSize: 15),
        ),
      );
    }
    return GridView.builder(
      padding: const EdgeInsets.fromLTRB(12, 4, 12, 12),
      gridDelegate: const SliverGridDelegateWithFixedCrossAxisCount(
        crossAxisCount: 3,
        mainAxisSpacing: 10,
        crossAxisSpacing: 10,
        childAspectRatio: 0.62,
      ),
      itemCount: items.length,
      itemBuilder: (context, index) {
        final item = items[index];
        final selectedIndex = _selectedBackgrounds.indexWhere(
          (e) => e.id == item.id,
        );
        final selected = selectedIndex >= 0;
        final src = _bgService.catalog.resolveUrl(item.previewOrImage);
        return GestureDetector(
          onTap: () => _toggleBackground(item),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Expanded(
                child: Stack(
                  fit: StackFit.expand,
                  children: [
                    ClipRRect(
                      borderRadius: BorderRadius.circular(10),
                      child: Image.network(
                        src,
                        fit: BoxFit.cover,
                        errorBuilder: (_, _, _) =>
                            Container(color: Colors.black),
                      ),
                    ),
                    if (item.animated)
                      Positioned(
                        left: 6,
                        bottom: 6,
                        child: Container(
                          key: ValueKey('bg-motion-${item.id}'),
                          padding: const EdgeInsets.all(3),
                          decoration: BoxDecoration(
                            color: Colors.black.withValues(alpha: 0.45),
                            shape: BoxShape.circle,
                          ),
                          child: const Icon(
                            Icons.motion_photos_on_rounded,
                            size: 14,
                            color: Colors.white,
                          ),
                        ),
                      ),
                    if (selected)
                      Positioned(
                        top: 8,
                        right: 8,
                        child: Container(
                          width: 24,
                          height: 24,
                          alignment: Alignment.center,
                          decoration: const BoxDecoration(
                            color: AppTheme.accent,
                            shape: BoxShape.circle,
                          ),
                          child: Text(
                            '${selectedIndex + 1}',
                            style: TextStyle(
                              color: Colors.white,
                              fontWeight: FontWeight.w700,
                              fontSize: 12,
                            ),
                          ),
                        ),
                      ),
                  ],
                ),
              ),
              const SizedBox(height: 6),
              Text(
                item.title,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                textAlign: TextAlign.center,
                style: TextStyle(
                  color: AppTheme.ink,
                  fontSize: 12,
                  fontWeight: FontWeight.w500,
                ),
              ),
            ],
          ),
        );
      },
    );
  }

  Widget _buildSystemPickerBody(AppLocalizations l10n) {
    return Center(
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 32),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            const Icon(
              Icons.photo_library_outlined,
              size: 48,
              color: AppTheme.muted,
            ),
            const SizedBox(height: 16),
            Text(
              l10n.gallerySystemPickerHint,
              textAlign: TextAlign.center,
              style: TextStyle(color: AppTheme.muted, fontSize: 15),
            ),
            const SizedBox(height: 20),
            FilledButton.icon(
              onPressed: _openingSystemPicker
                  ? null
                  : () => unawaited(_openSystemPicker()),
              icon: const Icon(Icons.add_photo_alternate_outlined),
              label: Text(l10n.gallerySystemPickerOpen),
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildBody() {
    final l10n = context.l10n;
    if (usesSystemPicker) return _buildSystemPickerBody(l10n);
    if (_loading && _assets.isEmpty) {
      return const Center(child: CircularProgressIndicator());
    }
    if (_error != null && _assets.isEmpty) {
      return _PermissionOrError(
        message: _error!,
        onOpenSettings: () => PhotoManager.openSetting(),
        onRetry: _bootstrap,
        onPickWithoutAccess: _permission.hasAccess || _openingSystemPicker
            ? null
            : () => unawaited(_openSystemPicker()),
      );
    }
    if (_assets.isEmpty) {
      return Center(
        child: Text(
          _kind.emptyText(l10n),
          style: TextStyle(color: AppTheme.muted, fontSize: 15),
        ),
      );
    }

    return NotificationListener<ScrollNotification>(
      onNotification: (notification) {
        if (notification.metrics.pixels >
            notification.metrics.maxScrollExtent - 600) {
          unawaited(_loadMore());
        }
        return false;
      },
      child: GridView.builder(
        // Each tab starts at the top.
        key: ValueKey((_album?.id, _kind)),
        padding: const EdgeInsets.fromLTRB(2, 2, 2, 8),
        gridDelegate: const SliverGridDelegateWithFixedCrossAxisCount(
          crossAxisCount: 3,
          mainAxisSpacing: 2,
          crossAxisSpacing: 2,
        ),
        itemCount: _assets.length + (_loadingMore ? 1 : 0),
        itemBuilder: (context, index) {
          if (index >= _assets.length) {
            return const Center(
              child: Padding(
                padding: EdgeInsets.all(16),
                child: CircularProgressIndicator(strokeWidth: 2),
              ),
            );
          }
          final asset = _assets[index];
          return _GalleryTile(
            asset: asset,
            selected: _selectionIndex(asset) != null,
            trim: _trims[asset.id],
            thumbFuture: _thumbFor(asset),
            previewKey: ValueKey('gallery-preview-$index'),
            onPreview: () => unawaited(_openPreview(asset, via: 'button')),
            onLongPressPreview: () =>
                unawaited(_openPreview(asset, via: 'long_press')),
            onToggleSelect: () => _toggleSelect(asset),
          );
        },
      ),
    );
  }
}

class _GalleryTile extends StatelessWidget {
  const _GalleryTile({
    required this.asset,
    required this.selected,
    required this.thumbFuture,
    required this.onPreview,
    required this.onLongPressPreview,
    required this.onToggleSelect,
    this.previewKey,
    this.trim,
  });

  final AssetEntity asset;
  final bool selected;
  final GalleryTrim? trim;
  final Future<Uint8List?> thumbFuture;

  /// Corner button.
  final VoidCallback onPreview;
  final VoidCallback onLongPressPreview;
  final VoidCallback onToggleSelect;
  final Key? previewKey;

  @override
  Widget build(BuildContext context) {
    final isVideo = asset.type == AssetType.video;

    return Stack(
      fit: StackFit.expand,
      children: [
        Material(
          color: AppTheme.surface,
          child: InkWell(
            // Tap picks (people read a tap on a photo as "choose this");
            // look closer with a long press or the corner button.
            onTap: onToggleSelect,
            onLongPress: onLongPressPreview,
            child: FutureBuilder<Uint8List?>(
              future: thumbFuture,
              builder: (context, snapshot) {
                final bytes = snapshot.data;
                if (bytes != null) {
                  return Image.memory(
                    bytes,
                    fit: BoxFit.cover,
                    gaplessPlayback: true,
                  );
                }
                if (snapshot.connectionState != ConnectionState.done) {
                  return const ColoredBox(
                    color: AppTheme.surfaceElevated,
                    child: Center(
                      child: SizedBox(
                        width: 18,
                        height: 18,
                        child: CircularProgressIndicator(strokeWidth: 2),
                      ),
                    ),
                  );
                }
                // iCloud / missing thumb — keep the cell tappable.
                return ColoredBox(
                  color: AppTheme.surfaceElevated,
                  child: Center(
                    child: Icon(
                      isVideo ? Icons.videocam_outlined : Icons.image_outlined,
                      color: AppTheme.muted,
                      size: 28,
                    ),
                  ),
                );
              },
            ),
          ),
        ),
        if (isVideo)
          Positioned(
            left: 6,
            bottom: 6,
            child: DecoratedBox(
              decoration: BoxDecoration(
                color: Colors.black.withValues(alpha: 0.55),
                borderRadius: BorderRadius.circular(4),
              ),
              child: Padding(
                padding: const EdgeInsets.symmetric(horizontal: 5, vertical: 2),
                child: Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Icon(
                      trim == null
                          ? Icons.play_arrow_rounded
                          : Icons.content_cut_rounded,
                      size: 14,
                      color: Colors.white,
                    ),
                    const SizedBox(width: 2),
                    Text(
                      formatDuration(
                        trim?.length ?? Duration(seconds: asset.duration),
                      ),
                      style: TextStyle(
                        color: Colors.white,
                        fontSize: 11,
                        fontWeight: FontWeight.w600,
                      ),
                    ),
                  ],
                ),
              ),
            ),
          ),
        // Whole cell shows it is picked, not just the small badge.
        if (selected)
          IgnorePointer(
            child: DecoratedBox(
              decoration: BoxDecoration(
                color: Colors.black.withValues(alpha: 0.25),
                border: Border.all(color: AppTheme.accent, width: 3),
              ),
            ),
          ),
        Positioned(
          right: 0,
          bottom: 0,
          child: _SelectBadge(
            selected: selected,
            onTap: onToggleSelect,
            hitSize: 44,
            semanticLabel: context.l10n.gallerySelectToggle,
          ),
        ),
        Positioned(
          top: 0,
          right: 0,
          child: _PreviewButton(
            key: previewKey,
            onTap: onPreview,
            semanticLabel: context.l10n.galleryPreviewOpen,
          ),
        ),
      ],
    );
  }
}

/// Corner button that opens the full-screen preview (and trim for videos).
class _PreviewButton extends StatelessWidget {
  const _PreviewButton({
    super.key,
    required this.onTap,
    required this.semanticLabel,
  });

  final VoidCallback onTap;
  final String semanticLabel;

  @override
  Widget build(BuildContext context) {
    return Semantics(
      button: true,
      label: semanticLabel,
      child: GestureDetector(
        behavior: HitTestBehavior.opaque,
        onTap: onTap,
        child: SizedBox(
          width: 44,
          height: 44,
          child: Align(
            alignment: Alignment.topRight,
            child: Padding(
              padding: const EdgeInsets.all(5),
              child: Container(
                width: 24,
                height: 24,
                decoration: BoxDecoration(
                  shape: BoxShape.circle,
                  color: Colors.black.withValues(alpha: 0.45),
                ),
                child: const Icon(
                  Icons.open_in_full_rounded,
                  size: 14,
                  color: Colors.white,
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}

/// Check in the bottom-right corner of a picked tile, as in the iOS Photos
/// app. The pick order shows in the tray below the grid.
class _SelectBadge extends StatelessWidget {
  const _SelectBadge({
    required this.selected,
    required this.onTap,
    required this.semanticLabel,
    this.hitSize = 48,
  });

  final bool selected;
  final VoidCallback onTap;
  final String semanticLabel;

  /// Square tap target anchored at the cell's bottom-right corner; the
  /// check sits in its corner once picked.
  final double hitSize;

  @override
  Widget build(BuildContext context) {
    return Semantics(
      button: true,
      label: semanticLabel,
      child: GestureDetector(
        behavior: HitTestBehavior.opaque,
        onTap: onTap,
        child: SizedBox(
          width: hitSize,
          height: hitSize,
          // Nothing drawn until picked: empty circles only covered the pictures.
          child: selected
              ? Align(
                  alignment: Alignment.bottomRight,
                  child: Container(
                    width: 22,
                    height: 22,
                    margin: const EdgeInsets.all(6),
                    decoration: const BoxDecoration(
                      shape: BoxShape.circle,
                      color: AppTheme.accent,
                    ),
                    child: const Icon(
                      Icons.check_rounded,
                      size: 16,
                      color: Colors.white,
                    ),
                  ),
                )
              : null,
        ),
      ),
    );
  }
}

/// Row of what is picked, in order, above the add button: shows the pick
/// landed even after the tile scrolls away. Tap a thumbnail to drop it.
class _SelectedTray extends StatelessWidget {
  const _SelectedTray({
    required this.assets,
    required this.thumbFor,
    required this.onRemove,
    required this.removeLabel,
  });

  final List<AssetEntity> assets;
  final Future<Uint8List?> Function(AssetEntity) thumbFor;
  final void Function(AssetEntity) onRemove;
  final String removeLabel;

  static const _size = 52.0;

  @override
  Widget build(BuildContext context) {
    return ColoredBox(
      color: AppTheme.background,
      child: SizedBox(
        height: _size + 16,
        child: ListView.separated(
          key: const Key('gallery-selected-tray'),
          scrollDirection: Axis.horizontal,
          padding: const EdgeInsets.fromLTRB(12, 8, 12, 8),
          itemCount: assets.length,
          separatorBuilder: (_, _) => const SizedBox(width: 8),
          itemBuilder: (context, index) {
            final asset = assets[index];
            return Semantics(
              button: true,
              label: removeLabel,
              child: GestureDetector(
                key: ValueKey('gallery-tray-${asset.id}'),
                onTap: () => onRemove(asset),
                child: SizedBox(
                  width: _size,
                  height: _size,
                  child: Stack(
                    fit: StackFit.expand,
                    children: [
                      ClipRRect(
                        borderRadius: BorderRadius.circular(6),
                        child: FutureBuilder<Uint8List?>(
                          future: thumbFor(asset),
                          builder: (context, snapshot) {
                            final bytes = snapshot.data;
                            if (bytes == null) {
                              return const ColoredBox(
                                color: AppTheme.surfaceElevated,
                              );
                            }
                            return Image.memory(
                              bytes,
                              fit: BoxFit.cover,
                              gaplessPlayback: true,
                            );
                          },
                        ),
                      ),
                      Positioned(
                        left: 3,
                        top: 3,
                        child: Container(
                          width: 18,
                          height: 18,
                          alignment: Alignment.center,
                          decoration: const BoxDecoration(
                            color: AppTheme.accent,
                            shape: BoxShape.circle,
                          ),
                          child: Text(
                            '${index + 1}',
                            style: const TextStyle(
                              color: Colors.white,
                              fontSize: 11,
                              fontWeight: FontWeight.w700,
                            ),
                          ),
                        ),
                      ),
                      Positioned(
                        right: 2,
                        top: 2,
                        child: Container(
                          width: 16,
                          height: 16,
                          decoration: BoxDecoration(
                            color: Colors.black.withValues(alpha: 0.6),
                            shape: BoxShape.circle,
                          ),
                          child: const Icon(
                            Icons.close_rounded,
                            size: 12,
                            color: Colors.white,
                          ),
                        ),
                      ),
                    ],
                  ),
                ),
              ),
            );
          },
        ),
      ),
    );
  }
}

class _SelectionBar extends StatelessWidget {
  const _SelectionBar({
    required this.count,
    required this.hint,
    required this.onConfirm,
    this.busy = false,
  });

  final int count;

  /// Shown while nothing is picked.
  final String hint;
  final VoidCallback? onConfirm;
  final bool busy;

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    return SafeArea(
      top: false,
      child: ColoredBox(
        color: AppTheme.background,
        child: Padding(
          padding: const EdgeInsets.fromLTRB(16, 12, 16, 12),
          child: Row(
            children: [
              Expanded(
                child: Text(
                  count == 0 ? hint : l10n.gallerySelectedCount(count),
                  style: TextStyle(color: AppTheme.muted, fontSize: 14),
                ),
              ),
              FilledButton(
                onPressed: busy ? null : onConfirm,
                style: FilledButton.styleFrom(
                  minimumSize: const Size(0, 46),
                  padding: const EdgeInsets.symmetric(
                    horizontal: AppSpace.page,
                  ),
                ),
                child: busy
                    ? const SizedBox(
                        width: 18,
                        height: 18,
                        child: CircularProgressIndicator(strokeWidth: 2),
                      )
                    : Text(
                        count == 0
                            ? l10n.galleryAddSelected
                            : l10n.galleryAddSelectedCount(count),
                        style: TextStyle(fontWeight: FontWeight.w600),
                      ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _PermissionOrError extends StatelessWidget {
  const _PermissionOrError({
    required this.message,
    required this.onOpenSettings,
    required this.onRetry,
    this.onPickWithoutAccess,
  });

  final String message;
  final VoidCallback onOpenSettings;
  final VoidCallback onRetry;

  /// Photo access denied: the system photo picker still works without it
  /// (only the chosen items reach the app). Null hides the button.
  final VoidCallback? onPickWithoutAccess;

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    return Center(
      child: Padding(
        padding: const EdgeInsets.all(24),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Text(
              message,
              textAlign: TextAlign.center,
              style: TextStyle(color: AppTheme.ink, fontSize: 15),
            ),
            if (onPickWithoutAccess case final onPick?) ...[
              const SizedBox(height: 20),
              FilledButton.icon(
                key: const ValueKey('gallery-pick-without-access'),
                onPressed: onPick,
                icon: const Icon(Icons.add_photo_alternate_outlined),
                label: Text(l10n.galleryPickWithoutAccess),
              ),
              const SizedBox(height: 8),
              Text(
                l10n.galleryPickWithoutAccessHint,
                textAlign: TextAlign.center,
                style: TextStyle(color: AppTheme.muted, fontSize: 13),
              ),
            ],
            const SizedBox(height: 16),
            Row(
              mainAxisAlignment: MainAxisAlignment.center,
              children: [
                OutlinedButton(
                  onPressed: onOpenSettings,
                  child: Text(l10n.openSettings),
                ),
                const SizedBox(width: 12),
                FilledButton(
                  onPressed: onRetry,
                  child: Text(l10n.galleryRetry),
                ),
              ],
            ),
          ],
        ),
      ),
    );
  }
}

/// Full-screen look at one library item. Videos play on open and loop over
/// the kept range; the trim bar under them sets that range. Opened from a
/// tile's corner button or a long press; picking happens on the grid (tap),
/// so this screen has no select / back buttons.
class _MediaPreviewScreen extends StatefulWidget {
  const _MediaPreviewScreen({
    required this.asset,
    required this.initialTrim,
    required this.canTrim,
  });

  final AssetEntity asset;
  final GalleryTrim? initialTrim;

  /// False in the share flow: the whole library video is shared.
  final bool canTrim;

  @override
  State<_MediaPreviewScreen> createState() => _MediaPreviewScreenState();
}

class _MediaPreviewScreenState extends State<_MediaPreviewScreen> {
  /// Within this of either end counts as the whole clip (no trim).
  static const _edgeSlack = Duration(milliseconds: 50);

  VideoPlayerController? _controller;
  String? _videoPath;
  Uint8List? _imageBytes;
  bool _loading = true;
  String? _error;
  bool _playing = false;
  bool _trimming = false;
  Duration _start = Duration.zero;
  Duration _end = Duration.zero;

  @override
  void initState() {
    super.initState();
    unawaited(_load());
  }

  void _onVideoTick() {
    final controller = _controller;
    if (controller == null || !mounted) return;
    final value = controller.value;
    // Loop over the kept range (setLooping only knows the whole file).
    if (!_trimming &&
        value.isPlaying &&
        _end > Duration.zero &&
        value.position >= _end) {
      unawaited(controller.seekTo(_start));
    }
    if (value.isPlaying != _playing) {
      setState(() => _playing = value.isPlaying);
    }
  }

  @override
  void dispose() {
    final controller = _controller;
    if (controller != null) {
      controller.removeListener(_onVideoTick);
      unawaited(controller.dispose());
    }
    super.dispose();
  }

  Future<void> _load() async {
    setState(() {
      _loading = true;
      _error = null;
    });
    try {
      if (widget.asset.type == AssetType.video) {
        final file = await widget.asset.file;
        if (!mounted) return;
        if (file == null || !await file.exists()) {
          setState(() {
            _loading = false;
            _error = context.l10n.videoLoadError;
          });
          return;
        }
        final controller = VideoPlayerController.file(File(file.path));
        await controller.initialize();
        if (!mounted) {
          await controller.dispose();
          return;
        }
        final duration = controller.value.duration;
        final initial = widget.initialTrim;
        if (initial != null) {
          final r = VideoTrimBar.clampRange(
            initial.start,
            initial.end,
            duration,
            movedStart: false,
          );
          _start = r.start;
          _end = r.end;
        } else {
          _start = Duration.zero;
          _end = duration;
        }
        await controller.setLooping(true);
        if (_start > Duration.zero) await controller.seekTo(_start);
        controller.addListener(_onVideoTick);
        setState(() {
          _controller = controller;
          _videoPath = file.path;
          _loading = false;
        });
        unawaited(controller.play());
      } else {
        final bytes =
            await widget.asset.originBytes ??
            await widget.asset.thumbnailDataWithSize(
              const ThumbnailSize(1600, 1600),
            );
        if (!mounted) return;
        if (bytes == null) {
          setState(() {
            _loading = false;
            _error = context.l10n.videoLoadError;
          });
          return;
        }
        setState(() {
          _imageBytes = bytes;
          _loading = false;
        });
      }
    } catch (e) {
      if (!mounted) return;
      setState(() {
        _loading = false;
        _error = e.toString();
      });
    }
  }

  void _togglePlay() {
    final controller = _controller;
    if (controller == null || !controller.value.isInitialized) return;
    if (controller.value.isPlaying) {
      unawaited(controller.pause());
    } else {
      final pos = controller.value.position;
      if (pos < _start || pos >= _end - const Duration(milliseconds: 30)) {
        unawaited(controller.seekTo(_start));
      }
      unawaited(controller.play());
    }
    setState(() {});
  }

  GalleryTrim? get _trim {
    final duration = _controller?.value.duration ?? Duration.zero;
    if (duration <= Duration.zero) return widget.initialTrim;
    final whole = _start <= _edgeSlack && _end >= duration - _edgeSlack;
    return whole ? null : GalleryTrim(start: _start, end: _end);
  }

  void _pop() => Navigator.of(context).pop(_PreviewResult(trim: _trim));

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    final isVideo = widget.asset.type == AssetType.video;
    final controller = _controller;
    final videoPath = _videoPath;

    return PopScope(
      canPop: false,
      onPopInvokedWithResult: (didPop, _) {
        if (!didPop) _pop();
      },
      child: Scaffold(
        backgroundColor: Colors.black,
        appBar: AppBar(
          backgroundColor: Colors.black,
          foregroundColor: Colors.white,
          leading: IconButton(icon: const Icon(Icons.close), onPressed: _pop),
          title: Text(
            isVideo ? l10n.galleryVideoPreview : l10n.galleryPhotoPreview,
          ),
        ),
        body: Column(
          children: [
            Expanded(
              child: _loading
                  ? const Center(child: CircularProgressIndicator())
                  : _error != null
                  ? Center(
                      child: Padding(
                        padding: const EdgeInsets.all(24),
                        child: Text(
                          _error!,
                          textAlign: TextAlign.center,
                          style: const TextStyle(color: Colors.white70),
                        ),
                      ),
                    )
                  : isVideo && controller != null
                  ? GestureDetector(
                      onTap: _togglePlay,
                      behavior: HitTestBehavior.opaque,
                      child: Stack(
                        alignment: Alignment.center,
                        children: [
                          Center(
                            child: AspectRatio(
                              aspectRatio: controller.value.aspectRatio == 0
                                  ? 9 / 16
                                  : controller.value.aspectRatio,
                              child: VideoPlayer(controller),
                            ),
                          ),
                          if (!_playing)
                            Container(
                              width: 64,
                              height: 64,
                              decoration: BoxDecoration(
                                color: Colors.black.withValues(alpha: 0.45),
                                shape: BoxShape.circle,
                              ),
                              child: const Icon(
                                Icons.play_arrow_rounded,
                                color: Colors.white,
                                size: 40,
                              ),
                            ),
                        ],
                      ),
                    )
                  : InteractiveViewer(
                      minScale: 1,
                      maxScale: 4,
                      child: Center(
                        child: _imageBytes == null
                            ? const SizedBox.shrink()
                            : Image.memory(_imageBytes!, fit: BoxFit.contain),
                      ),
                    ),
            ),
            if (isVideo && controller != null && videoPath != null)
              SafeArea(
                top: false,
                child: Padding(
                  padding: const EdgeInsets.fromLTRB(12, 12, 12, 16),
                  child: widget.canTrim
                      ? Column(
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            VideoTrimBar(
                              player: controller,
                              videoPath: videoPath,
                              start: _start,
                              end: _end,
                              onChanged: (start, end) => setState(() {
                                _start = start;
                                _end = end;
                              }),
                              onHandleDragStart: () {
                                _trimming = true;
                                unawaited(controller.pause());
                              },
                              onHandleDragEnd: ({required startHandle}) {
                                _trimming = false;
                                unawaited(
                                  controller
                                      .seekTo(_start)
                                      .then((_) => controller.play()),
                                );
                              },
                            ),
                            const SizedBox(height: 8),
                            Text(
                              formatDuration(_end - _start),
                              style: TextStyle(
                                color: Colors.white70,
                                fontSize: 13,
                                fontWeight: FontWeight.w600,
                              ),
                            ),
                          ],
                        )
                      : VideoProgressIndicator(
                          controller,
                          allowScrubbing: true,
                          colors: const VideoProgressColors(
                            playedColor: AppTheme.accent,
                            bufferedColor: Colors.white24,
                            backgroundColor: Colors.white12,
                          ),
                        ),
                ),
              ),
          ],
        ),
      ),
    );
  }
}

import 'dart:io';

import 'package:aveditor/l10n/l10n_extensions.dart';
import 'package:aveditor/screens/gallery_picker_screen.dart';
import 'package:aveditor/theme/app_theme.dart';
import 'package:aveditor/services/media_concat_service.dart';
import 'package:aveditor/services/media_pick_batch.dart';
import 'package:aveditor/utils/av_editor_log.dart';
import 'package:aveditor/widgets/icloud_download_dialog.dart';
import 'package:aveditor/widgets/gallery_purpose_note.dart';
import 'package:file_selector/file_selector.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:image_picker/image_picker.dart';
import 'package:path/path.dart' as p;
import 'package:path_provider/path_provider.dart';
import 'package:permission_handler/permission_handler.dart';
import 'package:photo_manager/photo_manager.dart';

/// Picks videos and images from gallery, camera, or filesystem.
class VideoImportService {
  VideoImportService({ImagePicker? picker}) : _picker = picker ?? ImagePicker();

  final ImagePicker _picker;

  static const _fileExtensions = [
    ...MediaConcatService.videoExtensions,
    ...MediaConcatService.imageExtensions,
  ];

  /// Adds media to a project. Empty [MediaPickBatch.items] when cancelled.
  ///
  /// The photo library and the background stills are separate screens:
  /// - [askSource] false (home screen "갤러리에서 선택"): library only.
  /// - [askSource] true (timeline +): a sheet asks 갤러리 or 배경 first, then
  ///   opens just that one. Same on iOS and Android.
  ///
  /// [purpose]: what the AI will do with the pick, told above the grid.
  ///
  /// Gallery library picks are **referenced** (no temp/Documents byte copy).
  /// Background templates and camera/file picks still materialize copies.
  Future<MediaPickBatch> pickFromGallery(
    BuildContext context, {
    bool askSource = false,
    double? frameAspect,
    GalleryPurpose? purpose,
    VoidCallback? onPicked,
    VoidCallback? onSystemPicker,
  }) async {
    if (!askSource) {
      return _pickFromLibrary(
        context,
        purpose: purpose,
        onPicked: onPicked,
        onSystemPicker: onSystemPicker,
      );
    }
    final source = await showAddMediaSourceSheet(context);
    if (source == null || !context.mounted) {
      return const MediaPickBatch(items: []);
    }
    return switch (source) {
      AddMediaSource.gallery => _pickFromLibrary(
        context,
        purpose: purpose,
        onPicked: onPicked,
        onSystemPicker: onSystemPicker,
      ),
      AddMediaSource.backgrounds => _pickBackgrounds(context, frameAspect),
    };
  }

  /// Photo library only. Android: the system photo picker directly (no
  /// READ_MEDIA_* permission, Play photo policy). iOS: the custom grid.
  ///
  /// [onPicked] runs as soon as the picker closes with a selection, before
  /// the files are resolved (that can take seconds for several videos), so
  /// the caller can show progress right away instead of a frozen screen.
  /// [onSystemPicker] runs as the system photo picker opens: it closes before
  /// handing the file over, which takes seconds for a long video or one still
  /// in iCloud, with no sign of it on screen.
  Future<MediaPickBatch> _pickFromLibrary(
    BuildContext context, {
    GalleryPurpose? purpose,
    VoidCallback? onPicked,
    VoidCallback? onSystemPicker,
  }) async {
    if (GalleryPickerScreen.usesSystemPicker) {
      onSystemPicker?.call();
      final files = await _picker.pickMultipleMedia();
      if (files.isEmpty) return const MediaPickBatch(items: []);
      onPicked?.call();
      return MediaPickBatch.paths(await _pickerFilePaths(files));
    }
    final result = await GalleryPickerScreen.open(
      context,
      mode: GalleryPickerMode.editorImport,
      purpose: purpose,
      onSystemPicker: onSystemPicker,
    );
    if (result == null || result.isEmpty) {
      return const MediaPickBatch(items: []);
    }
    if (!context.mounted) return const MediaPickBatch(items: []);
    if (!await _downloadFromICloud(context, result.assets, 'library')) {
      return const MediaPickBatch(items: []);
    }
    onPicked?.call();
    if (result.files.isNotEmpty) {
      return MediaPickBatch.paths(await _pickerFilePaths(result.files));
    }
    final items = <MediaPickItem>[];
    for (final asset in result.assets) {
      items.add(await _galleryReference(asset, trim: result.trims[asset.id]));
    }
    return MediaPickBatch(items: items);
  }

  /// False when the person cancels the download; throws
  /// [ICloudDownloadFailed] when an item can't be fetched (e.g. offline).
  Future<bool> _downloadFromICloud(
    BuildContext context,
    List<AssetEntity> assets,
    String source,
  ) async {
    final result = await ICloudDownloadDialog.ensureLocal(
      context,
      assets,
      source: source,
    );
    switch (result) {
      case ICloudDownloadResult.ready:
        return true;
      case ICloudDownloadResult.cancelled:
        return false;
      case ICloudDownloadResult.failed:
        throw const ICloudDownloadFailed();
    }
  }

  /// Background stills only (timeline + → 배경).
  Future<MediaPickBatch> _pickBackgrounds(
    BuildContext context,
    double? frameAspect,
  ) async {
    final result = await GalleryPickerScreen.open(
      context,
      mode: GalleryPickerMode.backgrounds,
      frameAspect: frameAspect,
    );
    if (result == null || result.backgroundItems.isEmpty) {
      return const MediaPickBatch(items: []);
    }
    return MediaPickBatch(
      items: result.backgroundItems,
      imageHoldDuration: result.imageHoldDuration,
    );
  }

  /// Resolve a Photos asset to a session-playable path without copying into
  /// app Documents. Prefers the local playable file over a full original export.
  Future<MediaPickItem> _galleryReference(
    AssetEntity asset, {
    GalleryTrim? trim,
  }) async {
    final resolved = await _resolveGalleryFile(asset);
    if (resolved == null) {
      avEditorLog('gallery asset unresolved id=${asset.id}');
      throw StateError('empty_video');
    }
    final (:file, :rendered) = resolved;

    Duration? duration;
    if (asset.type == AssetType.video) {
      // videoDuration keeps milliseconds; duration is whole seconds.
      final precise = asset.videoDuration;
      if (precise > Duration.zero) {
        duration = precise;
      } else if (asset.duration > 0) {
        duration = Duration(seconds: asset.duration);
      }
    }

    avEditorLog(
      'gallery reference id=${asset.id} bytes=${await File(file.path).length()} '
      'durationMs=${duration?.inMilliseconds ?? -1} rendered=$rendered '
      'path=${file.path}',
    );
    if (rendered) {
      // Temp JPEG render (no exportable file): the library id can't reopen
      // it, so copy the bytes into the project like other imports.
      return MediaPickItem(path: file.path, duration: duration);
    }
    return MediaPickItem(
      path: file.path,
      libraryAssetId: asset.id,
      duration: duration,
      copyIntoProject: false,
      trimStart: trim?.start,
      trimEnd: trim?.end,
    );
  }

  /// File for a picked library asset, trying in order:
  /// 1. the current rendition (local playable file; fast, CapCut-style —
  ///    avoids a slow full original export),
  /// 2. the original (can throw for iCloud-optimized or some simulator
  ///    photos — "Failed to export asset … [photo]"),
  /// 3. for photos, a full-size JPEG render through the image manager, which
  ///    works when no file export is possible.
  /// Null only when all of these fail.
  @visibleForTesting
  Future<XFile?> resolveGalleryAsset(AssetEntity asset) async =>
      (await _resolveGalleryFile(asset))?.file;

  Future<({XFile file, bool rendered})?> _resolveGalleryFile(
    AssetEntity asset,
  ) async {
    for (final load in <Future<File?> Function()>[
      () => asset.file,
      () => asset.originFile,
    ]) {
      try {
        final file = await load();
        if (file != null && await file.exists() && await file.length() > 0) {
          return (
            file: XFile(
              file.path,
              mimeType: asset.mimeType,
              name: asset.title ?? p.basename(file.path),
            ),
            rendered: false,
          );
        }
      } catch (error) {
        avEditorLog('gallery asset export failed id=${asset.id}: $error');
      }
    }
    if (asset.type != AssetType.image) return null;
    try {
      final bytes = await asset.thumbnailDataWithSize(
        _renderSize(asset.orientatedWidth, asset.orientatedHeight),
        format: ThumbnailFormat.jpeg,
        quality: 92,
      );
      if (bytes == null || bytes.isEmpty) return null;
      final dir = await getTemporaryDirectory();
      _materializeSeq += 1;
      final path = p.join(
        dir.path,
        'gallery_render_${DateTime.now().millisecondsSinceEpoch}_$_materializeSeq.jpg',
      );
      await File(path).writeAsBytes(bytes, flush: true);
      avEditorLog(
        'gallery photo rendered id=${asset.id} bytes=${bytes.length}',
      );
      return (
        file: XFile(path, mimeType: 'image/jpeg', name: p.basename(path)),
        rendered: true,
      );
    } catch (error) {
      avEditorLog('gallery photo render failed id=${asset.id}: $error');
      return null;
    }
  }

  /// Full size, capped so huge panoramas don't exhaust memory.
  static ThumbnailSize _renderSize(int width, int height) {
    const maxSide = 4096;
    if (width <= 0 || height <= 0) return const ThumbnailSize(2048, 2048);
    final longest = width > height ? width : height;
    if (longest <= maxSide) return ThumbnailSize(width, height);
    final scale = maxSide / longest;
    return ThumbnailSize((width * scale).round(), (height * scale).round());
  }

  /// One library video for the share flow ("Share my content"). Keeps the
  /// Photos / MediaStore id so Instagram / Facebook get the asset exactly like
  /// after an export. Null when the user cancels.
  Future<({String path, String? libraryAssetId})?> pickSingleVideoFromGallery(
    BuildContext context,
  ) async {
    if (GalleryPickerScreen.usesSystemPicker) {
      // Android: system picker, no library id (no READ_MEDIA_* permission).
      final file = await _picker.pickVideo(source: ImageSource.gallery);
      if (file == null) return null;
      return (
        path: (await _pickerFilePaths([file])).single,
        libraryAssetId: null,
      );
    }
    final result = await GalleryPickerScreen.open(
      context,
      mode: GalleryPickerMode.singleVideo,
    );
    if (result != null && result.files.isNotEmpty) {
      // Mac Finder panel: plain files, no library id.
      return (
        path: (await _pickerFilePaths(result.files)).single,
        libraryAssetId: null,
      );
    }
    final asset = result?.assets.firstOrNull;
    if (asset == null || !context.mounted) return null;
    if (!await _downloadFromICloud(context, [asset], 'share')) return null;
    final resolved = await _resolveGalleryFile(asset);
    if (resolved == null) {
      avEditorLog('share pick unresolved id=${asset.id}');
      throw StateError('empty_video');
    }
    return (path: resolved.file.path, libraryAssetId: asset.id);
  }

  /// Home share: one photo or video from the library. Photos come back as
  /// an upright JPEG copy; videos as the original file. [libraryAssetId] is
  /// the Photos id (iOS) so Instagram / Facebook can open that exact item.
  /// Null when the picker is closed.
  Future<({String path, String? libraryAssetId, bool isVideo})?>
  pickOneForShare(BuildContext context) async {
    final result = await GalleryPickerScreen.open(
      context,
      mode: GalleryPickerMode.shareOne,
    );
    if (result == null || result.isEmpty || !context.mounted) return null;
    if (result.files.isNotEmpty) {
      // Android system picker / Mac Finder panel: no library id.
      final path = (await _pickerFilePaths(result.files)).single;
      return (
        path: path,
        libraryAssetId: null,
        isVideo: !MediaConcatService.isImagePath(path),
      );
    }
    final asset = result.assets.first;
    if (!await _downloadFromICloud(context, [asset], 'share')) return null;
    if (asset.type == AssetType.image) {
      final bytes = await asset.thumbnailDataWithSize(
        const ThumbnailSize(4096, 4096),
        format: ThumbnailFormat.jpeg,
        quality: 95,
      );
      if (bytes == null) throw StateError('photo_read_failed');
      final dir = await getTemporaryDirectory();
      final file = File(
        p.join(
          dir.path,
          'easyclip_share_${DateTime.now().millisecondsSinceEpoch}.jpg',
        ),
      );
      await file.writeAsBytes(bytes, flush: true);
      return (path: file.path, libraryAssetId: asset.id, isVideo: false);
    }
    final resolved = await _resolveGalleryFile(asset);
    if (resolved == null) {
      avEditorLog('share pick unresolved id=${asset.id}');
      throw StateError('empty_video');
    }
    return (path: resolved.file.path, libraryAssetId: asset.id, isVideo: true);
  }

  /// Camera still returns a single video path list.
  Future<List<String>> pickFromCamera() async {
    if (Platform.isMacOS) {
      return const [];
    }

    await _requestCameraPermission();
    final file = await _picker.pickVideo(
      source: ImageSource.camera,
      maxDuration: const Duration(minutes: 10),
    );
    if (file == null) return const [];
    return [await materializeImport(file)];
  }

  Future<List<String>> pickFromFiles() async {
    final extensions = [
      for (final ext in _fileExtensions) ext.replaceFirst('.', ''),
    ];
    final group = XTypeGroup(label: 'media', extensions: extensions);
    final files = await openFiles(acceptedTypeGroups: [group]);
    if (files.isEmpty) return const [];
    return _materializeAll(files);
  }

  /// System picker results are already app-cache files; content URIs or empty
  /// paths are copied out first.
  Future<List<String>> _pickerFilePaths(List<XFile> files) async {
    final paths = <String>[];
    for (final file in files) {
      final local = File(file.path);
      if (file.path.isNotEmpty &&
          await local.exists() &&
          await local.length() > 0) {
        paths.add(file.path);
      } else {
        paths.add(await materializeImport(file));
      }
    }
    return paths;
  }

  Future<List<String>> _materializeAll(List<XFile> files) async {
    final paths = <String>[];
    for (final file in files) {
      paths.add(await materializeImport(file));
    }
    return paths;
  }

  static var _materializeSeq = 0;

  /// Copies the picker result into an app-owned temp file.
  ///
  /// Camera / file-picker / share paths can be ephemeral (content URIs).
  /// Gallery library picks skip this and use [MediaPickItem.copyIntoProject]
  /// false instead.
  Future<String> materializeImport(XFile file) async {
    final dir = await getTemporaryDirectory();
    final ext = _extensionFor(file);
    _materializeSeq += 1;
    final destPath = p.join(
      dir.path,
      'import_${DateTime.now().millisecondsSinceEpoch}_$_materializeSeq$ext',
    );
    final dest = File(destPath);

    try {
      await file.saveTo(destPath);
    } catch (error) {
      avEditorLog('import saveTo failed: $error');
      final bytes = await file.readAsBytes();
      if (bytes.isEmpty) {
        throw StateError('empty_video');
      }
      await dest.writeAsBytes(bytes, flush: true);
    }

    if (!await dest.exists() || await dest.length() == 0) {
      final rawPath = file.path;
      if (rawPath.isNotEmpty) {
        final raw = File(rawPath);
        if (await raw.exists() && await raw.length() > 0) {
          await raw.copy(destPath);
        }
      }
    }

    final length = await dest.exists() ? await dest.length() : 0;
    if (length <= 0) {
      avEditorLog('import materialized empty path=$destPath src=${file.path}');
      throw StateError('empty_video');
    }
    avEditorLog('import materialized bytes=$length path=$destPath');
    return destPath;
  }

  String _extensionFor(XFile file) {
    final fromName = p.extension(file.name).trim();
    if (fromName.isNotEmpty) return fromName.toLowerCase();
    final fromPath = p.extension(file.path).trim();
    if (fromPath.isNotEmpty) return fromPath.toLowerCase();
    final mime = file.mimeType?.toLowerCase() ?? '';
    if (mime.startsWith('image/')) {
      if (mime.contains('png')) return '.png';
      if (mime.contains('webp')) return '.webp';
      if (mime.contains('heic') || mime.contains('heif')) return '.heic';
      return '.jpg';
    }
    if (mime.contains('quicktime') || mime.contains('mov')) return '.mov';
    if (mime.contains('webm')) return '.webm';
    if (mime.contains('matroska') || mime.contains('mkv')) return '.mkv';
    return '.mp4';
  }

  /// Throws [CameraAccessDenied] when the camera is refused, so the caller
  /// can point to Settings instead of showing a raw plugin error.
  Future<void> _requestCameraPermission() async {
    if (!Platform.isIOS && !Platform.isAndroid) return;
    // Not refused before: the system asks now.
    final asked = !await Permission.camera.isPermanentlyDenied;
    final status = await Permission.camera.request();
    if (status.isGranted || status.isLimited) return;
    throw CameraAccessDenied(asked: asked);
  }
}

/// Camera use was refused (now or earlier); only Settings can turn it on.
class CameraAccessDenied implements Exception {
  const CameraAccessDenied({required this.asked});

  /// Refused just now; false when an earlier refusal still holds.
  final bool asked;

  /// image_picker reports a refusal it detected itself with this code.
  static const pickerCode = 'camera_access_denied';

  /// Whether [error] means the camera was refused.
  static bool matches(Object error) =>
      error is CameraAccessDenied ||
      (error is PlatformException && error.code == pickerCode);

  @override
  String toString() => pickerCode;
}

/// Where the timeline + sheet sends the user.
enum AddMediaSource { gallery, backgrounds }

/// Bottom sheet: gallery (system photo picker) or background stills.
Future<AddMediaSource?> showAddMediaSourceSheet(BuildContext context) {
  final l10n = context.l10n;
  Widget option({
    required IconData icon,
    required String title,
    required String hint,
    required AddMediaSource value,
  }) {
    return Builder(
      builder: (sheetContext) => ListTile(
        leading: CircleAvatar(
          backgroundColor: AppTheme.accent.withValues(alpha: 0.18),
          child: Icon(icon, color: AppTheme.accent),
        ),
        title: Text(title, style: const TextStyle(fontWeight: FontWeight.w700)),
        subtitle: Text(hint),
        onTap: () => Navigator.of(sheetContext).pop(value),
      ),
    );
  }

  return showModalBottomSheet<AddMediaSource>(
    context: context,
    showDragHandle: true,
    builder: (_) => SafeArea(
      child: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Padding(
            padding: const EdgeInsets.fromLTRB(20, 0, 20, 8),
            child: Text(
              l10n.addMediaSourceTitle,
              style: const TextStyle(fontSize: 18, fontWeight: FontWeight.w700),
            ),
          ),
          option(
            icon: Icons.photo_library_outlined,
            title: l10n.addMediaSourceGallery,
            hint: l10n.addMediaSourceGalleryHint,
            value: AddMediaSource.gallery,
          ),
          option(
            icon: Icons.wallpaper_outlined,
            title: l10n.addMediaSourceBackgrounds,
            hint: l10n.addMediaSourceBackgroundsHint,
            value: AddMediaSource.backgrounds,
          ),
          const SizedBox(height: 12),
        ],
      ),
    ),
  );
}

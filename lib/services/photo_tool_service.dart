import 'dart:io';

import 'package:aveditor/screens/gallery_picker_screen.dart';
import 'package:aveditor/services/save_to_file_service.dart';
import 'package:aveditor/widgets/icloud_download_dialog.dart';
import 'package:flutter/services.dart';
import 'package:flutter/widgets.dart';
import 'package:gal/gal.dart';
import 'package:path/path.dart' as p;
import 'package:path_provider/path_provider.dart';
import 'package:photo_manager/photo_manager.dart';

/// Picking photos for the photo tools, and saving / sharing what they make.
class PhotoToolService {
  PhotoToolService._();

  static final instance = PhotoToolService._();

  /// Long side of picked photos (enough for 1920 output and batch saves).
  static const _pickSide = 2400;

  /// Photos chosen in the library (in pick order) as JPEG bytes, upright.
  /// Empty when the picker is closed without a pick.
  Future<List<Uint8List>> pick(
    BuildContext context, {
    required int maxCount,
    required String source,
  }) async {
    final result = await GalleryPickerScreen.open(
      context,
      mode: GalleryPickerMode.photos,
      maxCount: maxCount,
    );
    if (result == null || result.isEmpty) return const [];
    if (result.files.isNotEmpty) {
      return [for (final f in result.files) await f.readAsBytes()];
    }
    if (!context.mounted) return const [];
    final local = await ICloudDownloadDialog.ensureLocal(
      context,
      result.assets,
      source: source,
    );
    if (local == ICloudDownloadResult.cancelled) return const [];
    if (local == ICloudDownloadResult.failed)
      throw const ICloudDownloadFailed();
    final out = <Uint8List>[];
    for (final asset in result.assets) {
      // A sized JPEG comes back upright (EXIF applied), HEIC included.
      final bytes = await asset.thumbnailDataWithSize(
        const ThumbnailSize(_pickSide, _pickSide),
        format: ThumbnailFormat.jpeg,
        quality: 95,
      );
      if (bytes == null) throw StateError('photo_read_failed');
      out.add(bytes);
    }
    return out;
  }

  static const _channel = MethodChannel('aveditor/media_share');

  /// Saves [jpegs] to the camera roll (Mac: a file or folder picked in
  /// Finder). Returns their temp files (for sharing) and, on iOS, their
  /// Photos ids (Instagram opens those). Null when the Mac panel is cancelled.
  Future<PhotoSaveResult?> save(
    List<Uint8List> jpegs, {
    required String tool,
  }) async {
    final dir = await getTemporaryDirectory();
    final stamp = DateTime.now().millisecondsSinceEpoch;
    final paths = <String>[];
    for (var i = 0; i < jpegs.length; i++) {
      final file = File(p.join(dir.path, 'easyclip_${tool}_${stamp}_$i.jpg'));
      await file.writeAsBytes(jpegs[i], flush: true);
      paths.add(file.path);
    }
    if (Platform.isMacOS) {
      final saved = await const SaveToFileService().saveCopies(
        paths,
        baseName: SaveToFileService.baseNameFor(DateTime.now()),
      );
      return saved ? PhotoSaveResult(paths: paths) : null;
    }
    if (Platform.isIOS) {
      try {
        final ids = await _channel.invokeListMethod<String>('savePhotos', {
          'paths': paths,
        });
        return PhotoSaveResult(paths: paths, assetIds: ids ?? const []);
      } on PlatformException catch (e) {
        if (e.code == 'photos_permission_denied') {
          throw StateError('photos_permission_denied');
        }
        throw StateError('gallery_save_failed:${e.code}');
      }
    }
    if (!await Gal.hasAccess()) {
      if (!await Gal.requestAccess()) {
        throw StateError('photos_permission_denied');
      }
    }
    for (final path in paths) {
      try {
        await Gal.putImage(path);
      } on GalException catch (e) {
        if (e.type == GalExceptionType.accessDenied) {
          throw StateError('photos_permission_denied');
        }
        throw StateError('gallery_save_failed:${e.type.code}');
      }
    }
    return PhotoSaveResult(paths: paths);
  }
}

/// Saved photo-tool output: temp files in order, plus Photos ids on iOS.
class PhotoSaveResult {
  const PhotoSaveResult({required this.paths, this.assetIds = const []});

  final List<String> paths;
  final List<String> assetIds;
}

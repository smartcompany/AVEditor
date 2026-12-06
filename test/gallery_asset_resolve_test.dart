import 'dart:io';

import 'package:aveditor/services/video_import_service.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:photo_manager/photo_manager.dart';

/// Photo whose original can't be exported (CloudPhotoLibraryErrorDomain 1006),
/// like the failing gallery pick seen on device.
class _PhotoWithoutOriginal extends AssetEntity {
  _PhotoWithoutOriginal(this.rendition)
    : super(id: 'photo-1', typeInt: 1, width: 100, height: 200);

  final File? rendition;

  @override
  Future<File?> get originFile => Future.error(
    PlatformException(
      code: 'CloudPhotoLibraryErrorDomain (1006)',
      message: 'Failed to export asset photo-1 after trying resources: [photo]',
    ),
  );

  @override
  Future<File?> get file async => rendition;
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  test('falls back to the current rendition when the original export throws',
      () async {
    final dir = await Directory.systemTemp.createTemp('gallery_resolve');
    addTearDown(() => dir.delete(recursive: true));
    final jpg = File('${dir.path}/IMG_0001.jpg')..writeAsBytesSync([1, 2, 3]);

    final resolved = await VideoImportService().resolveGalleryAsset(
      _PhotoWithoutOriginal(jpg),
    );

    expect(resolved, isNotNull);
    expect(resolved!.path, jpg.path);
  });
}

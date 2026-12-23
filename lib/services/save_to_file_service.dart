import 'dart:io';

import 'package:file_selector/file_selector.dart';
import 'package:path/path.dart' as p;

/// Mac "save to file": copies finished videos / photos to a place the user
/// picks in Finder (stands in for the Instagram / Facebook hand-off, which
/// has no Mac app).
class SaveToFileService {
  const SaveToFileService();

  /// "EasyCut_20261222_2310" — the suggested name for a saved copy.
  static String baseNameFor(DateTime time) {
    String two(int v) => v.toString().padLeft(2, '0');
    return 'EasyCut_${time.year}${two(time.month)}${two(time.day)}_'
        '${two(time.hour)}${two(time.minute)}';
  }

  /// One file: Finder save panel. Several: pick a folder. False when the
  /// panel is cancelled.
  Future<bool> saveCopies(
    List<String> paths, {
    required String baseName,
  }) async {
    if (paths.isEmpty) return false;
    if (paths.length == 1) {
      final source = paths.single;
      final location = await getSaveLocation(
        suggestedName: '$baseName${p.extension(source)}',
      );
      if (location == null) return false;
      await File(source).copy(location.path);
      return true;
    }
    final folder = await getDirectoryPath();
    if (folder == null) return false;
    for (var i = 0; i < paths.length; i++) {
      final source = paths[i];
      final target = _freePath(
        folder,
        '${baseName}_${i + 1}',
        p.extension(source),
      );
      await File(source).copy(target);
    }
    return true;
  }

  /// [name][ext] in [folder], with " (2)", " (3)"… when it already exists.
  String _freePath(String folder, String name, String ext) {
    var candidate = p.join(folder, '$name$ext');
    var n = 2;
    while (File(candidate).existsSync()) {
      candidate = p.join(folder, '$name ($n)$ext');
      n++;
    }
    return candidate;
  }
}

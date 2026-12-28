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

  /// Finder save panel for one file: name and folder, starting at [baseName].
  /// Null when cancelled. Writing there is allowed until the app quits.
  Future<String?> pickPlace({
    required String baseName,
    required String extension,
  }) async {
    final location = await getSaveLocation(
      suggestedName: '$baseName$extension',
      // Keeps the extension when the user retypes the name.
      acceptedTypeGroups: [
        XTypeGroup(extensions: [extension.replaceFirst('.', '')]),
      ],
    );
    return location?.path;
  }

  /// Finder folder panel, for several files. Null when cancelled.
  Future<String?> pickFolder() => getDirectoryPath();

  /// Copies [path] into [folder] under its own name, next to what is there.
  Future<void> copyInto(String folder, String path) => File(path).copy(
    _freePath(folder, p.basenameWithoutExtension(path), p.extension(path)),
  );

  /// One file: Finder save panel. Several: pick a folder. False when the
  /// panel is cancelled.
  Future<bool> saveCopies(
    List<String> paths, {
    required String baseName,
  }) async {
    if (paths.isEmpty) return false;
    if (paths.length == 1) {
      final source = paths.single;
      final place = await pickPlace(
        baseName: baseName,
        extension: p.extension(source),
      );
      if (place == null) return false;
      await File(source).copy(place);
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

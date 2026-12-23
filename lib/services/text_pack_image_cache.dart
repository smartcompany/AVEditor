import 'dart:io';
import 'dart:ui' as ui;

import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';
import 'package:http/http.dart' as http;
import 'package:path/path.dart' as p;
import 'package:path_provider/path_provider.dart';

/// Decoded pack images (paper masks, grain) shared by preview + export paint.
class TextPackImageCache extends ChangeNotifier {
  TextPackImageCache._();
  static final TextPackImageCache instance = TextPackImageCache._();

  final Map<String, ui.Image> _images = {};
  final Map<String, Future<ui.Image?>> _inflight = {};

  /// Catalog base URL; text FX picture paths are relative to it.
  String remoteBaseUrl = '';

  ui.Image? operator [](String key) => _images[key];

  /// Cache key (absolute URL) for a text FX picture path.
  String fxKey(String url) {
    if (url.startsWith('http://') || url.startsWith('https://')) return url;
    final base = remoteBaseUrl.endsWith('/') ? remoteBaseUrl : '$remoteBaseUrl/';
    final path = url.startsWith('/') ? url.substring(1) : url;
    return '$base$path';
  }

  /// Decoded text FX picture, or null until it has loaded.
  ui.Image? fx(String url) => _images[fxKey(url)];

  bool contains(String key) => _images.containsKey(key);

  /// Warm bundled / remote underlays referenced by the catalog.
  Future<void> warmKeys(Iterable<String> keys) async {
    await Future.wait(keys.map(ensure));
  }

  Future<ui.Image?> ensure(String key) {
    if (key.isEmpty) return Future.value(null);
    final hit = _images[key];
    if (hit != null) return Future.value(hit);
    return _inflight.putIfAbsent(key, () => _load(key));
  }

  Future<ui.Image?> _load(String key) async {
    try {
      late final Uint8List bytes;
      if (key.startsWith('http://') || key.startsWith('https://')) {
        final cached = await _diskFile(key);
        if (cached != null && await cached.exists()) {
          bytes = await cached.readAsBytes();
        } else {
          final res = await http.get(Uri.parse(key));
          if (res.statusCode < 200 || res.statusCode >= 300) return null;
          bytes = res.bodyBytes;
          // Kept on disk so exports work offline later.
          await cached?.parent.create(recursive: true);
          await cached?.writeAsBytes(bytes, flush: true);
        }
      } else if (key.startsWith('assets/')) {
        final data = await rootBundle.load(key);
        bytes = data.buffer.asUint8List();
      } else {
        // Relative pack path → bundled asset under text_packs/.
        final asset = key.startsWith('text_packs/')
            ? 'assets/$key'
            : 'assets/text_packs/$key';
        final data = await rootBundle.load(asset);
        bytes = data.buffer.asUint8List();
      }
      if (bytes.isEmpty) return null;
      final codec = await ui.instantiateImageCodec(bytes);
      final frame = await codec.getNextFrame();
      _images[key] = frame.image;
      notifyListeners();
      return frame.image;
    } catch (_) {
      return null;
    } finally {
      _inflight.remove(key);
    }
  }

  /// Disk copy of a remote picture (null where there is no app storage,
  /// e.g. widget tests).
  Future<File?> _diskFile(String url) async {
    try {
      final dir = await getApplicationSupportDirectory();
      return File(p.join(dir.path, 'text_pack_images', '${_fnv(url)}.img'));
    } catch (_) {
      return null;
    }
  }

  static String _fnv(String s) {
    var h = 0x811c9dc5;
    for (final c in s.codeUnits) {
      h ^= c;
      h = (h * 0x01000193) & 0xFFFFFFFF;
    }
    return h.toRadixString(16).padLeft(8, '0');
  }
}

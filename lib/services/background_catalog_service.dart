import 'dart:convert';
import 'dart:io';

import 'package:aveditor/models/background_template.dart';
import 'package:aveditor/services/text_template_pack_service.dart';
import 'package:flutter/foundation.dart';
import 'package:http/http.dart' as http;
import 'package:path/path.dart' as p;
import 'package:path_provider/path_provider.dart';

/// Loads still-background templates from the server for the backgrounds
/// screen. No bundled fallback: offline shows a retry instead (same rule as
/// the share list and ad settings).
class BackgroundCatalogService extends ChangeNotifier {
  BackgroundCatalogService({http.Client? httpClient})
    : _http = httpClient ?? http.Client();

  static final BackgroundCatalogService instance = BackgroundCatalogService();

  final http.Client _http;

  BackgroundCatalog _catalog = BackgroundCatalog.empty;
  var _ready = false;
  var _failed = false;
  String? _lastError;
  Future<void>? _inFlight;

  BackgroundCatalog get catalog => _catalog;

  /// The server list has loaded.
  bool get isReady => _ready;

  /// The last load failed (offline / server error) and nothing is loaded.
  bool get failed => _failed && !_ready;

  String? get lastError => _lastError;

  /// Loads once; after a failure the next call tries again.
  Future<void> ensureInitialized() async {
    if (_ready) return;
    await refresh();
  }

  Future<void> refresh() => _inFlight ??= _load().whenComplete(() {
    _inFlight = null;
  });

  Future<void> _load() async {
    _lastError = null;
    _failed = false;
    notifyListeners();
    final base = TextTemplatePackService.instance.remoteBaseUrl.trim().isEmpty
        ? TextTemplatePackService.defaultRemoteBaseUrl
        : TextTemplatePackService.instance.remoteBaseUrl.trim();
    try {
      _catalog = await _fetchRemote(base);
      _ready = true;
    } catch (error) {
      _lastError = error.toString();
      _failed = true;
      debugPrint('[Backgrounds] 목록 로드 실패: $error');
    }
    notifyListeners();
  }

  /// Local file for [item], downloaded from the server (cached in temp).
  Future<String> materializeFile(BackgroundTemplate item) async {
    final url = _catalog.resolveUrl(item.imageUrl);
    if (url.isEmpty || !url.startsWith('http')) {
      throw StateError('background_missing:${item.id}');
    }
    final dir = await getTemporaryDirectory();
    final ext = p.extension(Uri.parse(url).path);
    final out = File(
      p.join(dir.path, 'bg_${item.id}${ext.isEmpty ? '.png' : ext}'),
    );
    if (await out.exists() && await out.length() > 0) return out.path;
    final res = await _http.get(Uri.parse(url));
    if (res.statusCode < 200 || res.statusCode >= 300) {
      throw StateError('background_download:${res.statusCode}');
    }
    await out.writeAsBytes(res.bodyBytes, flush: true);
    return out.path;
  }

  Future<BackgroundCatalog> _fetchRemote(String baseUrl) async {
    final base = baseUrl.endsWith('/') ? baseUrl : '$baseUrl/';
    final uri = Uri.parse('${base}backgrounds/catalog.json');
    final res = await _http.get(uri).timeout(const Duration(seconds: 12));
    if (res.statusCode < 200 || res.statusCode >= 300) {
      throw StateError('background_catalog_http:${res.statusCode}');
    }
    final catalog = BackgroundCatalog.fromJson(
      jsonDecode(utf8.decode(res.bodyBytes)) as Map<String, dynamic>,
    );
    if (catalog.baseUrl.isEmpty) {
      return BackgroundCatalog(
        version: catalog.version,
        baseUrl: base,
        items: catalog.items,
      );
    }
    return catalog;
  }
}

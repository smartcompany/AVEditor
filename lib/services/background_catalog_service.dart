import 'dart:convert';
import 'dart:io';
import 'dart:math' as math;

import 'package:aveditor/models/background_template.dart';
import 'package:aveditor/services/text_template_pack_service.dart';
import 'package:ffmpeg_kit_flutter_new_min_gpl/ffmpeg_kit.dart';
import 'package:ffmpeg_kit_flutter_new_min_gpl/return_code.dart';
import 'package:flutter/foundation.dart';
import 'package:http/http.dart' as http;
import 'package:path/path.dart' as p;
import 'package:path_provider/path_provider.dart';

/// Loads background templates (stills and motion loops) from the server for the backgrounds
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

  /// Side of the square masters on the server.
  static const masterSize = 1920;

  /// Output size for a project frame [aspect] (width / height): the largest
  /// centered crop of the square master, scaled so the short side is at most
  /// 1080 (1080x1920, 1080x1080, 1920x1080, 1080x1350 …). Even dimensions.
  @visibleForTesting
  static ({int width, int height}) cropSizeFor(double aspect) {
    var a = aspect.isFinite && aspect > 0 ? aspect : 9 / 16;
    // A frame measured off a clip (1.78 for 16:9 …) snaps to the standard
    // shape, so 16:9 is 1920x1080 and not 1920x1078.
    for (final std in const [9 / 16, 3 / 4, 4 / 5, 1.0, 4 / 3, 16 / 9]) {
      if ((a / std - 1).abs() < 0.01) a = std;
    }
    final w = a < 1 ? masterSize * a : masterSize.toDouble();
    final h = a < 1 ? masterSize.toDouble() : masterSize / a;
    final f = math.min(1.0, 1080 / math.min(w, h));
    int even(double v) => math.max(2, (v * f / 2).round() * 2);
    return (width: even(w), height: even(h));
  }

  /// Local file for [item] that fills a project frame [frameAspect] wide
  /// (null: 9:16). Downloads the square master once, then center-crops it
  /// with ffmpeg; both are cached in temp. [length] of a motion one is enough
  /// when it will not be shown longer: a slow phone takes a while for it all.
  Future<String> materializeFile(
    BackgroundTemplate item, {
    double? frameAspect,
    Duration? length,
  }) async {
    final url = _catalog.resolveUrl(item.imageUrl);
    if (url.isEmpty || !url.startsWith('http')) {
      throw StateError('background_missing:${item.id}');
    }
    final dir = await getTemporaryDirectory();
    final rawExt = p.extension(Uri.parse(url).path).toLowerCase();
    final isVideo = item.animated || rawExt == '.mp4' || rawExt == '.mov';
    final ext = rawExt.isEmpty ? (isVideo ? '.mp4' : '.jpg') : rawExt;
    final size = cropSizeFor(frameAspect ?? 9 / 16);
    final out = File(
      p.join(
        dir.path,
        'bg_${item.id}_v${_catalog.version}_${size.width}x${size.height}'
        '${isVideo && length != null ? '_${length.inMilliseconds}' : ''}'
        '${isVideo ? '.mp4' : '.jpg'}',
      ),
    );
    if (await out.exists() && await out.length() > 0) return out.path;

    final master = File(
      p.join(dir.path, 'bg_src_${item.id}_v${_catalog.version}$ext'),
    );
    if (!await master.exists() || await master.length() == 0) {
      final res = await _http.get(Uri.parse(url));
      if (res.statusCode < 200 || res.statusCode >= 300) {
        throw StateError('background_download:${res.statusCode}');
      }
      await master.writeAsBytes(res.bodyBytes, flush: true);
    }

    final w = size.width, h = size.height;
    // Largest centered crop of the master's real size at w:h, then scale.
    final crop = w <= h
        ? "crop='trunc(ih*$w/$h/2)*2':ih"
        : "crop=iw:'trunc(iw*$h/$w/2)*2'";
    final filter = '$crop,scale=$w:$h:flags=lanczos,setsar=1';
    final tmp = '${out.path}.part${isVideo ? '.mp4' : '.jpg'}';
    final args = <String>[
      '-y',
      if (isVideo && length != null) ...[
        '-t',
        '${length.inMilliseconds / 1000}',
      ],
      '-i',
      master.path,
      '-vf',
      filter,
      if (isVideo) ...[
        '-an',
        '-c:v',
        'libx264',
        '-preset',
        'veryfast',
        '-crf',
        '22',
        '-pix_fmt',
        'yuv420p',
        // Short GOP: the editor scrubs this clip on slow phones too.
        '-g',
        '15',
        '-movflags',
        '+faststart',
      ] else ...[
        '-frames:v',
        '1',
        '-q:v',
        '2',
      ],
      tmp,
    ];
    final session = await FFmpegKit.executeWithArguments(args);
    final rc = await session.getReturnCode();
    final tmpFile = File(tmp);
    if (!ReturnCode.isSuccess(rc) ||
        !await tmpFile.exists() ||
        await tmpFile.length() == 0) {
      if (await tmpFile.exists()) await tmpFile.delete();
      throw StateError('background_crop_failed:${item.id}');
    }
    await tmpFile.rename(out.path);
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

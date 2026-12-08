import 'dart:convert';

import 'package:flutter/foundation.dart';
import 'package:http/http.dart' as http;

enum ShareTargetKind { youtube, instagram, facebook, tiktok }

class ShareTarget {
  const ShareTarget({required this.kind, required this.labels});

  final ShareTargetKind kind;
  final Map<String, String> labels;

  String labelFor(String languageCode, String fallback) {
    final localized = labels[languageCode];
    if (localized != null && localized.isNotEmpty) return localized;
    final english = labels['en'];
    if (english != null && english.isNotEmpty) return english;
    return fallback;
  }
}

/// Ordered share destinations from the server catalog.
///
/// No built-in fallback: the list is server-driven, and sharing needs the
/// network anyway. [load] returns null when the server can't be reached so the
/// screen can show "no connection" + retry instead of a guessed list.
/// A successful response is kept in memory for the rest of the session.
class ShareCatalogService {
  ShareCatalogService({http.Client? client})
    : _client = client ?? http.Client();

  static const catalogUrl =
      'https://aveditorserver.vercel.app/share/catalog.json';

  static List<ShareTarget>? _memo;

  /// Server list already fetched this session, else null.
  static List<ShareTarget>? get current => _memo;

  final http.Client _client;

  static Future<List<ShareTarget>?>? _inFlight;

  /// Server list, or null when offline / server error. Concurrent callers
  /// (app-start prefetch + share screen) share one request.
  Future<List<ShareTarget>?> load() {
    final pending = _inFlight;
    if (pending != null) return pending;
    final request = _fetch().whenComplete(() => _inFlight = null);
    return _inFlight = request;
  }

  Future<List<ShareTarget>?> _fetch() async {
    try {
      final response = await _client
          .get(Uri.parse(catalogUrl))
          .timeout(const Duration(seconds: 8));
      if (response.statusCode == 200) {
        final targets = _parse(response.body);
        debugPrint('[ExportShare] 공유 목록 ${targets.length}개 (서버)');
        return _memo = targets;
      }
      debugPrint('[ExportShare] 공유 목록 응답 ${response.statusCode}');
    } catch (error) {
      debugPrint('[ExportShare] 공유 목록 실패: $error');
    }
    return null;
  }

  static List<ShareTarget> _parse(String body) {
    final decoded = jsonDecode(body);
    if (decoded is! Map) return const [];
    final raw = decoded['targets'];
    if (raw is! List) return const [];
    final targets = <ShareTarget>[];
    for (final item in raw) {
      if (item is! Map) continue;
      final kind = _kind(item['kind']);
      if (kind == null) continue;
      if (targets.any((target) => target.kind == kind)) continue;
      targets.add(ShareTarget(kind: kind, labels: _labels(item['label'])));
    }
    return targets;
  }

  static ShareTargetKind? _kind(Object? value) {
    return switch (value) {
      'youtube' => ShareTargetKind.youtube,
      'instagram' => ShareTargetKind.instagram,
      'facebook' => ShareTargetKind.facebook,
      'tiktok' => ShareTargetKind.tiktok,
      _ => null,
    };
  }

  static Map<String, String> _labels(Object? value) {
    if (value is! Map) return const {};
    return {
      for (final entry in value.entries)
        if (entry.key is String && entry.value is String)
          entry.key as String: entry.value as String,
    };
  }
}

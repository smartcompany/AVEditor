import 'dart:async';
import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';

import 'package:aveditor/models/clip_segment.dart';
import 'package:aveditor/models/video_project.dart';
import 'package:aveditor/services/credit_service.dart';
import 'package:aveditor/services/media_concat_service.dart';
import 'package:characters/characters.dart';
import 'package:ffmpeg_kit_flutter_new_min_gpl/ffmpeg_kit.dart';
import 'package:ffmpeg_kit_flutter_new_min_gpl/return_code.dart';
import 'package:flutter/foundation.dart';
import 'package:http/http.dart' as http;
import 'package:path/path.dart' as p;
import 'package:path_provider/path_provider.dart';

/// A caption in timeline (sequence) time.
class CaptionCue {
  const CaptionCue({
    required this.start,
    required this.end,
    required this.text,
  });

  final Duration start;
  final Duration end;
  final String text;
}

enum AutoCaptionPhase { prepare, upload, transcribe }

class AutoCaptionCancelled implements Exception {
  const AutoCaptionCancelled();
}

class AutoCaptionException implements Exception {
  const AutoCaptionException(this.code);

  /// `no_speech`, `too_long`, `network`, `transcribe_failed`.
  final String code;

  @override
  String toString() => 'AutoCaptionException($code)';
}

/// Cloud auto captions: only the clips' audio (AAC mono 16 kHz ~32 kbps, at
/// most [maxAudio]) goes to our server, which asks Gemini for timed cues.
class AutoCaptionService {
  AutoCaptionService._();

  static final instance = AutoCaptionService._();

  /// Longest speech audio sent per request (sum of the video clips).
  static const maxAudio = Duration(minutes: 5);

  static const _baseUrl = String.fromEnvironment(
    'CAPTIONS_BASE_URL',
    defaultValue: CreditService.baseUrl,
  );

  /// Shared key the server checks (`CAPTIONS_APP_KEY`). It ships inside the
  /// app, so it only keeps out casual callers; the server also caps size.
  static const _appKey = String.fromEnvironment(
    'CAPTIONS_APP_KEY',
    defaultValue: 'feb208f9de7e98eb6e2882fcec20cb6ec0690b77e07baba7',
  );

  static const _sampleRate = 16000;
  static const _bytesPerSecond = _sampleRate * 2; // s16le mono

  bool _cancelled = false;
  http.Client? _client;

  /// Stops a running [generate].
  void cancel() {
    _cancelled = true;
    _client?.close();
  }

  void _checkCancel() {
    if (_cancelled) throw const AutoCaptionCancelled();
  }

  /// Total length of the video clips whose audio would be sent.
  static Duration speechDuration(VideoProject project) {
    var total = Duration.zero;
    for (final seg in project.segments) {
      if (_isVideo(project, seg)) total += seg.duration;
    }
    return total;
  }

  static bool _isVideo(VideoProject project, ClipSegment seg) {
    final asset = project.assetById(seg.mediaId);
    final path = project.pathForSegment(seg);
    final isImage =
        (asset?.isImage ?? false) ||
        (path != null && MediaConcatService.isImagePath(path));
    return path != null && !isImage && seg.duration > Duration.zero;
  }

  Future<bool> _ffmpeg(List<String> args) async {
    final session = await FFmpegKit.executeWithArguments(args);
    return ReturnCode.isSuccess(await session.getReturnCode());
  }

  /// 16 kHz mono s16le PCM of [path] from [start] for [duration], or null
  /// when the clip has no audio stream.
  Future<Uint8List?> _extractPcm(
    String path,
    Duration start,
    Duration duration,
    String outPath,
  ) async {
    final ok = await _ffmpeg([
      '-y',
      '-ss',
      (start.inMicroseconds / 1e6).toStringAsFixed(3),
      '-t',
      (duration.inMicroseconds / 1e6).toStringAsFixed(3),
      '-i',
      path,
      '-vn',
      '-ac',
      '1',
      '-ar',
      '$_sampleRate',
      '-f',
      's16le',
      outPath,
    ]);
    final out = File(outPath);
    if (!ok || !await out.exists()) return null;
    final bytes = await out.readAsBytes();
    await out.delete();
    // Under ~0.3 s of samples is not worth sending.
    if (bytes.length < _bytesPerSecond * 0.3) return null;
    return bytes;
  }

  /// Recognises speech in every video clip of [project] and returns cues in
  /// sequence time (clips back to back, like the timeline and export).
  ///
  /// [language] is an ISO 639-1 code (`ko`, `en`, …) or `auto`.
  Future<List<CaptionCue>> generate(
    VideoProject project, {
    required String language,
    required void Function(AutoCaptionPhase phase, double progress) onProgress,
  }) async {
    _cancelled = false;
    final segments = project.segments;
    final work = <({int index, Duration offset})>[];
    var offset = Duration.zero;
    for (var i = 0; i < segments.length; i++) {
      if (_isVideo(project, segments[i])) {
        work.add((index: i, offset: offset));
      }
      offset += segments[i].duration;
    }
    if (work.isEmpty) throw const AutoCaptionException('no_speech');
    if (speechDuration(project) > maxAudio + const Duration(seconds: 1)) {
      throw const AutoCaptionException('too_long');
    }

    // 1. Every clip's audio, back to back, remembering where each piece
    //    sits in the joined audio and on the timeline.
    final tmp = await getTemporaryDirectory();
    final joined = BytesBuilder(copy: false);
    final pieces =
        <({Duration audioStart, Duration length, Duration seqStart})>[];
    for (var w = 0; w < work.length; w++) {
      _checkCancel();
      final item = work[w];
      final seg = segments[item.index];
      final pcm = await _extractPcm(
        project.pathForSegment(seg)!,
        seg.start,
        seg.duration,
        p.join(tmp.path, 'caption_${seg.id}.pcm'),
      );
      onProgress(AutoCaptionPhase.prepare, (w + 1) / work.length);
      if (pcm == null) continue;
      final audioStart = Duration(
        microseconds: joined.length * 1000000 ~/ _bytesPerSecond,
      );
      // Never longer than the clip, so cues map back inside it.
      final maxBytes =
          (seg.duration.inMicroseconds * _bytesPerSecond ~/ 1000000) & ~1;
      final take = pcm.length > maxBytes ? maxBytes : pcm.length & ~1;
      joined.add(Uint8List.sublistView(pcm, 0, take));
      pieces.add((
        audioStart: audioStart,
        length: Duration(microseconds: take * 1000000 ~/ _bytesPerSecond),
        seqStart: item.offset,
      ));
    }
    if (pieces.isEmpty) throw const AutoCaptionException('no_speech');
    _checkCancel();

    // 2. One small AAC file for the upload.
    final pcmFile = File(p.join(tmp.path, 'caption_audio.pcm'));
    final m4aFile = File(p.join(tmp.path, 'caption_audio.m4a'));
    final totalBytes = joined.length;
    await pcmFile.writeAsBytes(joined.takeBytes(), flush: true);
    final seconds = totalBytes / _bytesPerSecond;
    try {
      final ok = await _ffmpeg([
        '-y',
        '-f',
        's16le',
        '-ar',
        '$_sampleRate',
        '-ac',
        '1',
        '-i',
        pcmFile.path,
        '-c:a',
        'aac',
        '-b:a',
        '32k',
        m4aFile.path,
      ]);
      if (!ok || !await m4aFile.exists()) {
        throw const AutoCaptionException('transcribe_failed');
      }
      _checkCancel();

      // 3. Upload and recognise.
      onProgress(AutoCaptionPhase.upload, 0);
      final raw = await _transcribe(
        await m4aFile.readAsBytes(),
        seconds: seconds,
        language: language,
        onUploaded: () => onProgress(AutoCaptionPhase.transcribe, 0),
      );

      // 4. Back to timeline time.
      final cues = <CaptionCue>[];
      for (final c in raw) {
        final text = _clean(c.text);
        if (text.isEmpty) continue;
        final piece = pieces.lastWhere(
          (pc) => pc.audioStart <= c.start,
          orElse: () => pieces.first,
        );
        var start = c.start - piece.audioStart;
        var end = c.end - piece.audioStart;
        if (start < Duration.zero) start = Duration.zero;
        if (start >= piece.length) continue;
        if (end > piece.length) end = piece.length;
        if (end <= start) continue;
        cues.addAll(
          splitCue(
            CaptionCue(
              start: piece.seqStart + start,
              end: piece.seqStart + end,
              text: text,
            ),
          ),
        );
      }
      if (cues.isEmpty) throw const AutoCaptionException('no_speech');
      return cues;
    } finally {
      for (final f in [pcmFile, m4aFile]) {
        if (await f.exists()) await f.delete();
      }
    }
  }

  Future<List<CaptionCue>> _transcribe(
    Uint8List audio, {
    required double seconds,
    required String language,
    required VoidCallback onUploaded,
  }) async {
    final uri = Uri.parse(
      '$_baseUrl/api/captions/transcribe',
    ).replace(queryParameters: language == 'auto' ? null : {'lang': language});
    final client = http.Client();
    _client = client;
    try {
      final req = http.Request('POST', uri)
        ..headers.addAll({
          'Content-Type': 'audio/mp4',
          'x-app-key': _appKey,
          'x-audio-seconds': seconds.toStringAsFixed(2),
        })
        ..bodyBytes = audio;
      final streamed = await client
          .send(req)
          .timeout(const Duration(seconds: 30));
      onUploaded();
      final res = await http.Response.fromStream(
        streamed,
      ).timeout(const Duration(seconds: 75));
      _checkCancel();
      if (res.statusCode == 413) {
        throw const AutoCaptionException('too_long');
      }
      if (res.statusCode != 200) {
        debugPrint('[AutoCaption] server ${res.statusCode}: ${res.body}');
        throw const AutoCaptionException('transcribe_failed');
      }
      final data = jsonDecode(utf8.decode(res.bodyBytes));
      final list = data is Map ? data['cues'] : null;
      if (list is! List) throw const AutoCaptionException('transcribe_failed');
      Duration sec(Object? v) =>
          Duration(microseconds: ((v as num) * 1e6).round());
      return [
        for (final c in list)
          if (c is Map &&
              c['start'] is num &&
              c['end'] is num &&
              c['text'] is String)
            CaptionCue(
              start: sec(c['start']),
              end: sec(c['end']),
              text: c['text'] as String,
            ),
      ];
    } on AutoCaptionException {
      rethrow;
    } catch (e) {
      if (_cancelled) throw const AutoCaptionCancelled();
      debugPrint('[AutoCaption] request failed: $e');
      throw const AutoCaptionException('network');
    } finally {
      _client = null;
      client.close();
    }
  }

  /// Display width of [text] in "units": CJK / Hangul count 2, others 1.
  static int _units(String text) {
    var n = 0;
    for (final r in text.runes) {
      final wide =
          (r >= 0x1100 && r <= 0x11FF) ||
          (r >= 0x2E80 && r <= 0x9FFF) ||
          (r >= 0xAC00 && r <= 0xD7AF) ||
          (r >= 0xF900 && r <= 0xFAFF) ||
          (r >= 0xFF00 && r <= 0xFFEF);
      n += wide ? 2 : 1;
    }
    return n;
  }

  /// Splits a long recognised segment into caption-sized pieces (about two
  /// short lines: ≤ [maxUnits], ~20 Hangul or ~40 Latin chars) at spaces,
  /// giving each piece time in proportion to its length. Text without spaces
  /// (ja / zh) is cut by characters.
  @visibleForTesting
  static List<CaptionCue> splitCue(CaptionCue cue, {int maxUnits = 40}) {
    if (_units(cue.text) <= maxUnits) return [cue];
    final words = cue.text.split(' ').where((w) => w.isNotEmpty).toList();
    final pieces = <String>[];
    var current = '';
    void flush() {
      if (current.isNotEmpty) pieces.add(current);
      current = '';
    }

    for (final word in words) {
      if (_units(word) > maxUnits) {
        flush();
        var chunk = '';
        for (final ch in word.characters) {
          if (_units(chunk + ch) > maxUnits) {
            pieces.add(chunk);
            chunk = '';
          }
          chunk += ch;
        }
        current = chunk;
        continue;
      }
      final next = current.isEmpty ? word : '$current $word';
      if (_units(next) > maxUnits) {
        flush();
        current = word;
      } else {
        current = next;
      }
    }
    flush();
    if (pieces.length <= 1) return [cue];

    final total = pieces.fold<int>(0, (sum, t) => sum + _units(t));
    final span = cue.end - cue.start;
    final out = <CaptionCue>[];
    var at = cue.start;
    var used = 0;
    for (var i = 0; i < pieces.length; i++) {
      used += _units(pieces[i]);
      final end = i == pieces.length - 1
          ? cue.end
          : cue.start + span * (used / total);
      out.add(CaptionCue(start: at, end: end, text: pieces[i]));
      at = end;
    }
    return out;
  }

  /// Drops non-speech markers like `[음악]`, `(박수)`, `♪`.
  @visibleForTesting
  static String cleanText(String raw) => _clean(raw);

  static String _clean(String raw) {
    var t = raw.replaceAll(RegExp(r'\[[^\]]*\]|\([^)]*\)|♪+|\*[^*]*\*'), ' ');
    t = t.replaceAll(RegExp(r'\s+'), ' ').trim();
    return t;
  }
}

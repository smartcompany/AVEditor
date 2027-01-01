import 'dart:async';
import 'dart:convert';
import 'dart:io';
import 'dart:math' as math;
import 'dart:typed_data';

import 'package:aveditor/models/clip_segment.dart';
import 'package:aveditor/models/video_project.dart';
import 'package:aveditor/services/ai_run_payment.dart';
import 'package:aveditor/services/analytics_service.dart';
import 'package:aveditor/services/credit_service.dart';
import 'package:aveditor/services/export_audio_mixdown.dart';
import 'package:aveditor/services/media_concat_service.dart';
import 'package:aveditor/services/music_storage_service.dart';
import 'package:aveditor/services/scene_clip_service.dart';
import 'package:characters/characters.dart';
import 'package:ffmpeg_kit_flutter_new_min_gpl/ffmpeg_kit.dart';
import 'package:ffmpeg_kit_flutter_new_min_gpl/return_code.dart';
import 'package:aveditor/utils/caption_range.dart';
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

/// What to caption: the video clips' own audio, or voice recordings.
enum AutoCaptionSource { video, recordings }

/// Where the words come from: speech, or what the pictures show.
enum CaptionMode { speech, scene }

/// Voice of AI scene captions. Names are sent to the server.
enum SceneTone { info, mood, fun }

typedef _AudioPiece = ({
  String id,
  String path,
  Duration start,
  Duration duration,
  Duration seqStart,
  double speed,
});

class AutoCaptionCancelled implements Exception {
  const AutoCaptionCancelled();
}

class AutoCaptionException implements Exception {
  const AutoCaptionException(this.code, {this.recognized = false});

  /// `no_speech`, `too_long`, `network`, `transcribe_failed`,
  /// `insufficient_credits`, `scene_unreadable`, `rate_limited`,
  /// `needs_credits`.
  final String code;

  /// The server ran recognition (the API cost is spent) and found nothing
  /// usable. A watched ad then earns no free retry.
  final bool recognized;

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

  /// Samples up to this (about -50 dB) are nothing anyone hears.
  static const _silentLevel = 100;

  /// Tests: answers in place of the server, so no run calls the paid AI.
  @visibleForTesting
  static http.Client Function()? debugClient;

  /// Client for one `/api/captions/…` request (captions, scenes, narration).
  static http.Client newClient() => debugClient?.call() ?? http.Client();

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

  /// Pieces of audio to recognise for [source], each with where it sits on
  /// the timeline (sequence time).
  static List<_AudioPiece> _work(
    VideoProject project,
    AutoCaptionSource source, [
    CaptionRange? range,
    bool skipMuted = false,
  ]) {
    final out = <_AudioPiece>[];
    switch (source) {
      case AutoCaptionSource.video:
        var offset = Duration.zero;
        for (final seg in project.segments) {
          if (_isVideo(project, seg) && !(skipMuted && seg.volume <= 0)) {
            out.add((
              id: seg.id,
              path: project.pathForSegment(seg)!,
              start: seg.start,
              // Sent at its own speed (fast speech is hard to recognise);
              // the cues are mapped back to the clip's speed.
              duration: seg.sourceDuration,
              seqStart: offset,
              speed: seg.speed,
            ));
          }
          offset += seg.duration;
        }
      case AutoCaptionSource.recordings:
        final dir = project.projectDir;
        final takes = project.musicTracks.where((m) => m.isRecording).toList()
          ..sort((a, b) => a.timelineStart.compareTo(b.timelineStart));
        for (final m in takes) {
          if (m.clipDuration <= Duration.zero) continue;
          out.add((
            id: m.id,
            path: MusicStorageService.musicPath(dir, m),
            start: m.sourceOffset,
            duration: m.clipDuration,
            seqStart: m.timelineStart,
            speed: 1,
          ));
        }
    }
    final joined = _joinContinuous(out);
    if (range == null) return joined;
    return [for (final piece in joined) ?_within(piece, range)];
  }

  /// The part of [piece] inside [range]; null when there is none.
  static _AudioPiece? _within(_AudioPiece piece, CaptionRange range) {
    final pieceEnd = piece.seqStart + piece.duration * (1 / piece.speed);
    if (range.start <= piece.seqStart && range.end >= pieceEnd) return piece;
    final from = range.start > piece.seqStart ? range.start : piece.seqStart;
    final to = range.end < pieceEnd ? range.end : pieceEnd;
    if (to <= from) return null;
    return (
      id: piece.id,
      path: piece.path,
      start: piece.start + (from - piece.seqStart) * piece.speed,
      duration: (to - from) * piece.speed,
      seqStart: from,
      speed: piece.speed,
    );
  }

  /// Merges pieces that are one continuous run of the same file: a clip cut
  /// in two (split, nothing removed) continues where the other ends, both in
  /// the file and on the timeline. Extracting that run once keeps the speech
  /// whole instead of stitching it back from separate extractions.
  static List<_AudioPiece> _joinContinuous(List<_AudioPiece> pieces) {
    const slack = Duration(milliseconds: 5);
    bool near(Duration a, Duration b) => (a - b).abs() <= slack;
    final out = <_AudioPiece>[];
    for (final piece in pieces) {
      if (out.isNotEmpty) {
        final last = out.last;
        if (last.path == piece.path &&
            last.speed == piece.speed &&
            near(last.start + last.duration, piece.start) &&
            near(
              last.seqStart + last.duration * (1 / last.speed),
              piece.seqStart,
            )) {
          out[out.length - 1] = (
            id: last.id,
            path: last.path,
            start: last.start,
            duration: piece.start + piece.duration - last.start,
            seqStart: last.seqStart,
            speed: last.speed,
          );
          continue;
        }
      }
      out.add(piece);
    }
    return out;
  }

  /// Where the last voice recording ends on the timeline.
  static Duration recordingsEnd(VideoProject project) =>
      _work(project, AutoCaptionSource.recordings).fold(Duration.zero, (
        end,
        piece,
      ) {
        final pieceEnd = piece.seqStart + piece.duration;
        return pieceEnd > end ? pieceEnd : end;
      });

  /// Total length of the audio [source] would send ([range] of it).
  static Duration speechDuration(
    VideoProject project, [
    AutoCaptionSource source = AutoCaptionSource.video,
    CaptionRange? range,
  ]) => _work(
    project,
    source,
    range,
  ).fold(Duration.zero, (sum, piece) => sum + piece.duration);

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
    final ok = ReturnCode.isSuccess(await session.getReturnCode());
    if (!ok) {
      final output = await session.getOutput() ?? '';
      final tail = output.length > 600
          ? output.substring(output.length - 600)
          : output;
      debugPrint('[AutoCaption] ffmpeg failed: $tail');
    }
    return ok;
  }

  /// 16 kHz mono s16le PCM of [path] from [start] for [duration], or null
  /// when the clip has no audio stream. [speed]: played this much faster.
  Future<Uint8List?> _extractPcm(
    String path,
    Duration start,
    Duration duration,
    String outPath, {
    double speed = 1,
  }) async {
    final ok = await _ffmpeg([
      '-y',
      '-ss',
      (start.inMicroseconds / 1e6).toStringAsFixed(3),
      '-t',
      (duration.inMicroseconds / 1e6).toStringAsFixed(3),
      '-i',
      path,
      '-vn',
      if (speed != 1) ...['-af', ExportAudioMixdown.atempo(speed)],
      '-ac',
      '1',
      '-ar',
      '$_sampleRate',
      '-f',
      's16le',
      outPath,
    ]);
    final out = File(outPath);
    if (!ok || !await out.exists()) {
      debugPrint(
        '[AutoCaption] audio extract failed ${p.basename(path)} '
        'at ${start.inMilliseconds}ms for ${duration.inMilliseconds}ms',
      );
      return null;
    }
    final bytes = await out.readAsBytes();
    await out.delete();
    // Under ~0.3 s of samples is not worth sending.
    if (bytes.length < _bytesPerSecond * 0.3) return null;
    return bytes;
  }

  /// Recognises speech in [source] (the video clips' own audio, or voice
  /// recordings) and returns cues in timeline (sequence) time.
  ///
  /// Only [range] of the timeline is recognised when given.
  /// [language] is an ISO 639-1 code (`ko`, `en`, …) or `auto`.
  /// [paidWith] is how the user pays: `ad`, `credits` (the server charges
  /// them) or `pass` (a saved free run); the server logs it per call.
  /// [payLength] is what the sheet priced the run by.
  /// [skipMuted] leaves out clips the user turned the sound off for.
  /// [keepLanguages] leaves out what is said in any other language; it counts
  /// for `run` only. Null keeps all.
  Future<List<CaptionCue>> generate(
    VideoProject project, {
    AutoCaptionSource source = AutoCaptionSource.video,
    CaptionRange? range,
    bool skipMuted = false,
    required String language,
    Set<String>? keepLanguages,
    String paidWith = 'ad',
    required Duration payLength,
    required void Function(AutoCaptionPhase phase, double progress) onProgress,
  }) async {
    _cancelled = false;
    final work = _work(project, source, range, skipMuted);
    if (work.isEmpty) throw const AutoCaptionException('no_speech');
    if (speechDuration(project, source, range) >
        maxAudio + const Duration(seconds: 1)) {
      throw const AutoCaptionException('too_long');
    }

    // 1. Every clip's audio, back to back, remembering where each piece
    //    sits in the joined audio and on the timeline.
    final tmp = await getTemporaryDirectory();
    final joined = BytesBuilder(copy: false);
    final pieces =
        <
          ({
            Duration audioStart,
            Duration length,
            Duration seqStart,
            double speed,
          })
        >[];
    for (var w = 0; w < work.length; w++) {
      _checkCancel();
      final item = work[w];
      final pcm = await _extractPcm(
        item.path,
        item.start,
        item.duration,
        p.join(tmp.path, 'caption_${item.id}.pcm'),
      );
      onProgress(AutoCaptionPhase.prepare, (w + 1) / work.length);
      debugPrint(
        '[AutoCaption] piece ${w + 1}/${work.length} '
        'file=${p.basename(item.path)} '
        'src=${item.start.inMilliseconds}+${item.duration.inMilliseconds}ms '
        'timeline=${item.seqStart.inMilliseconds}ms '
        'pcm=${pcm == null ? 'none' : '${pcm.length}B'}',
      );
      // No audio stream (or extraction failed): skip, logged above.
      if (pcm == null) continue;
      final audioStart = Duration(
        microseconds: joined.length * 1000000 ~/ _bytesPerSecond,
      );
      // Never longer than the clip, so cues map back inside it.
      final maxBytes =
          (item.duration.inMicroseconds * _bytesPerSecond ~/ 1000000) & ~1;
      final take = pcm.length > maxBytes ? maxBytes : pcm.length & ~1;
      joined.add(Uint8List.sublistView(pcm, 0, take));
      pieces.add((
        audioStart: audioStart,
        length: Duration(microseconds: take * 1000000 ~/ _bytesPerSecond),
        seqStart: item.seqStart,
        speed: item.speed,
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
        keepLanguages: keepLanguages,
        paidWith: paidWith,
        payLength: payLength,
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
              start: piece.seqStart + start * (1 / piece.speed),
              end: piece.seqStart + end * (1 / piece.speed),
              text: text,
            ),
          ),
        );
      }
      if (cues.isEmpty) {
        throw const AutoCaptionException('no_speech', recognized: true);
      }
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
    required Set<String>? keepLanguages,
    required String paidWith,
    required Duration payLength,
    required VoidCallback onUploaded,
  }) async {
    final client = newClient();
    _client = client;
    try {
      // The audio is small (≤ ~1.2 MB): the wait is the server, which only
      // answers once recognition is done (its limit is 60 s).
      onUploaded();
      final data = await _post(
        client,
        'transcribe',
        audio,
        query: {
          if (language != 'auto') 'lang': language,
          'keep': ?keepLanguages?.join(','),
        },
        headers: {
          'Content-Type': 'audio/mp4',
          'x-audio-seconds': seconds.toStringAsFixed(2),
          'x-pay': paidWith,
          'x-pay-seconds': '${payLength.inMilliseconds / 1000}',
          // Credits stay charged when no speech is found; this app gives a
          // free run instead (older apps still get the refund).
          'x-no-speech': 'pass',
        },
      );
      return _readCues(data);
    } finally {
      _client = null;
      client.close();
    }
  }

  /// Whether the dashboard wants the clips' sound sent with scene captions.
  /// Asked before every run, so switching it off counts at once; no answer
  /// means no.
  Future<bool> _wantsSceneSound() async {
    final client = newClient();
    try {
      final res = await client
          .get(
            Uri.parse('$_baseUrl/api/captions/scene'),
            headers: {'x-app-key': _appKey},
          )
          .timeout(const Duration(seconds: 5));
      if (res.statusCode != 200) return false;
      final data = jsonDecode(res.body);
      return data is Map && data['sound'] == true;
    } catch (e) {
      debugPrint('[AutoCaption] scene sound setting not read: $e');
      return false;
    } finally {
      client.close();
    }
  }

  /// The clips' own sound over [range], at its place on the timeline with
  /// silence between; null when nothing can be heard. Muted clips stay
  /// silent.
  Future<Uint8List?> _sceneSound(
    VideoProject project,
    CaptionRange range,
  ) async {
    int bytesAt(Duration d) =>
        (d.inMicroseconds * _bytesPerSecond ~/ 1000000) & ~1;
    final tmp = await getTemporaryDirectory();
    final sound = Uint8List(bytesAt(range.length));
    for (final item in _work(project, AutoCaptionSource.video, range, true)) {
      _checkCancel();
      final pcm = await _extractPcm(
        item.path,
        item.start,
        item.duration,
        p.join(tmp.path, 'scene_${item.id}.pcm'),
        speed: item.speed,
      );
      if (pcm == null) continue;
      final at = bytesAt(item.seqStart - range.start);
      final clipBytes = bytesAt(item.duration * (1 / item.speed));
      final take = math.min(
        math.min(pcm.length & ~1, clipBytes),
        sound.length - at,
      );
      if (take > 0) sound.setRange(at, at + take, pcm);
    }
    final samples = sound.buffer.asInt16List();
    return samples.any((s) => s.abs() > _silentLevel) ? sound : null;
  }

  /// Captions written from what [range] of the timeline shows (at most
  /// [SceneClipService.maxDuration]), in timeline (sequence) time.
  ///
  /// The AI names the place by itself when it is sure. [language] is the
  /// language to write in, [paidWith] as in [generate]. [focus] is the
  /// creator's optional request ("focus on the food"); servers before it
  /// ignore it.
  Future<List<CaptionCue>> generateFromScenes(
    VideoProject project, {
    required CaptionRange range,
    required String language,
    required SceneTone tone,
    required String? focus,
    required String paidWith,
    required Duration payLength,
    required void Function(AutoCaptionPhase phase, double progress) onProgress,
  }) async {
    _cancelled = false;
    final wantsSound = _wantsSceneSound();
    final pictures = await SceneClipService.instance.build(
      project,
      range: range,
      onProgress: (v) => onProgress(AutoCaptionPhase.prepare, v),
      cancelled: () => _cancelled,
    );
    _checkCancel();
    if (pictures == null) {
      throw const AutoCaptionException('scene_unreadable');
    }
    SceneClip? withSound;
    if (await wantsSound) {
      final pcm = await _sceneSound(
        project,
        SceneClipService.coveredRange(project, range),
      );
      if (pcm != null) {
        withSound = await SceneClipService.instance.withSound(
          pictures,
          pcm,
          sampleRate: _sampleRate,
        );
      }
    }
    _checkCancel();
    final clip = withSound ?? pictures;
    final client = newClient();
    _client = client;
    try {
      onProgress(AutoCaptionPhase.transcribe, 0);
      final data = await _post(
        client,
        'scene',
        clip.bytes,
        query: {
          'lang': language,
          'tone': tone.name,
          if (focus != null && focus.isNotEmpty) 'focus': focus,
        },
        headers: {
          'Content-Type': 'video/mp4',
          'x-video-seconds': (clip.duration.inMilliseconds / 1000)
              .toStringAsFixed(2),
          'x-frame-seconds': '${SceneClipService.frameSpacing.inSeconds}',
          if (withSound != null) 'x-video-sound': '1',
          'x-pay': paidWith,
          'x-pay-seconds': '${payLength.inMilliseconds / 1000}',
        },
      );
      final cues = [
        for (final c in _readCues(data))
          if (c.text.trim().isNotEmpty &&
              c.end > c.start &&
              range.start + c.start < range.end)
            // The AI saw the range as a video of its own, from 0.
            CaptionCue(
              start: range.start + c.start,
              end: range.start + c.end < range.end
                  ? range.start + c.end
                  : range.end,
              text: c.text,
            ),
      ];
      if (cues.isEmpty) throw const AutoCaptionException('transcribe_failed');
      return cues;
    } finally {
      _client = null;
      client.close();
    }
  }

  /// Posts JSON [body] to `/api/captions/[action]` with the app headers, for
  /// other caption-API features (AI narration). Errors as [_post];
  /// closing [client] stops the request (`network`).
  Future<Map<String, dynamic>> postJson(
    http.Client client,
    String action,
    Map<String, Object?> body, {
    required Map<String, String> headers,
  }) => _post(
    client,
    action,
    Uint8List.fromList(utf8.encode(jsonEncode(body))),
    query: const {},
    headers: {'Content-Type': 'application/json', ...headers},
  );

  /// Posts a small video, for other features that show the AI pictures (AI
  /// auto cut). Otherwise as [postJson].
  Future<Map<String, dynamic>> postMedia(
    http.Client client,
    String action,
    Uint8List media, {
    required Map<String, String> query,
    required Map<String, String> headers,
  }) => _post(client, action, media, query: query, headers: headers);

  /// Posts [body] to `/api/captions/[action]` and returns the JSON answer.
  ///
  /// `x-pay` in [headers]: with `credits` the server charges the feature's
  /// cost (refunded on failure); other values are only logged.
  Future<Map<String, dynamic>> _post(
    http.Client client,
    String action,
    Uint8List body, {
    required Map<String, String> query,
    required Map<String, String> headers,
  }) async {
    final uri = Uri.parse(
      '$_baseUrl/api/captions/$action',
    ).replace(queryParameters: query.isEmpty ? null : query);
    try {
      final req = http.Request('POST', uri)
        ..headers.addAll({
          'x-app-key': _appKey,
          // Lets the dashboard attribute API cost; debug runs are flagged.
          'x-install-id': ?AnalyticsService.instance.installId,
          'x-platform': AnalyticsService.instance.platform,
          'x-app-version': AnalyticsService.instance.appVersion,
          // When the day of its daily ad runs begins.
          'x-utc-offset': '${CreditService.utcOffset}',
          if (kDebugMode) 'x-app-debug': '1',
          ...headers,
          // The server has no simulated credits to take.
          if (headers['x-pay'] == AutoCaptionPayment.credits.name &&
              CreditService.instance.hasDebugCredits)
            'x-pay': AutoCaptionPayment.pass.name,
        })
        ..bodyBytes = body;
      final res = await client
          .send(req)
          .then(http.Response.fromStream)
          .timeout(const Duration(seconds: 90));
      if (res.statusCode == 413) {
        throw const AutoCaptionException('too_long');
      }
      if (res.statusCode == 402) {
        // An ad can't pay for a run this long.
        if (res.body.contains('"needs_credits"')) {
          throw const AutoCaptionException('needs_credits');
        }
        // This phone had its free run in an earlier install.
        if (res.body.contains('"free_used"')) {
          throw const AutoCaptionException('free_used');
        }
        if (res.body.contains('"ad_used_today"')) {
          unawaited(CreditService.instance.refresh());
          throw const AutoCaptionException('ad_used_today');
        }
        unawaited(CreditService.instance.refresh());
        throw const AutoCaptionException('insufficient_credits');
      }
      // AI narration: the TTS model's per-minute limit; try again shortly.
      if (res.statusCode == 429) {
        throw const AutoCaptionException('rate_limited');
      }
      if (res.statusCode != 200) {
        debugPrint('[AutoCaption] server ${res.statusCode}: ${res.body}');
        throw const AutoCaptionException('transcribe_failed');
      }
      final data = jsonDecode(utf8.decode(res.bodyBytes));
      if (data is! Map<String, dynamic>) {
        throw const AutoCaptionException('transcribe_failed');
      }
      final balance = data['balance'];
      if (balance is num) CreditService.instance.applyBalance(balance.toInt());
      return data;
    } on AutoCaptionException {
      rethrow;
    } catch (e) {
      // [cancel] closes [_client] under a running request.
      if (_cancelled && identical(client, _client)) {
        throw const AutoCaptionCancelled();
      }
      debugPrint('[AutoCaption] request failed: $e');
      throw const AutoCaptionException('network');
    }
  }

  List<CaptionCue> _readCues(Map<String, dynamic> data) {
    _checkCancel();
    final list = data['cues'];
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

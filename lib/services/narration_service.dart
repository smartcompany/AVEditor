import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:aveditor/services/auto_caption_service.dart';
import 'package:aveditor/services/device_speech_service.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';
import 'package:http/http.dart' as http;
import 'package:path/path.dart' as p;
import 'package:shared_preferences/shared_preferences.dart';
import 'package:uuid/uuid.dart';

/// Who speaks: the phone's own voices (free) or the AI voices on our server
/// (an ad or credits, like auto captions).
enum NarrationEngine { device, cloud }

enum NarrationGender { female, male }

enum NarrationTone { calm, bright, warm, firm }

/// A voice by gender and tone.
class NarrationVoice {
  const NarrationVoice(this.gender, this.tone);

  final NarrationGender gender;
  final NarrationTone tone;

  static const _prefGender = 'narration_gender';
  static const _prefTone = 'narration_tone';

  /// The one used last, in any feature.
  static Future<NarrationVoice> load() async {
    final prefs = await SharedPreferences.getInstance();
    return NarrationVoice(
      NarrationGender.values.asNameMap()[prefs.getString(_prefGender)] ??
          NarrationGender.female,
      NarrationTone.values.asNameMap()[prefs.getString(_prefTone)] ??
          NarrationTone.calm,
    );
  }

  Future<void> save() async {
    final prefs = await SharedPreferences.getInstance();
    await prefs.setString(_prefGender, gender.name);
    await prefs.setString(_prefTone, tone.name);
  }

  /// The server's voice id (`server/lib/narration.ts` VOICES).
  String get cloudId => '${gender.name}_${tone.name}';

  /// Device voices have no tones: speed and pitch stand in for them.
  ({double rate, double pitch}) get deviceProsody => switch (tone) {
    NarrationTone.calm => (rate: 0.9, pitch: 0.95),
    NarrationTone.bright => (rate: 1.05, pitch: 1.12),
    NarrationTone.warm => (rate: 0.95, pitch: 1.0),
    NarrationTone.firm => (rate: 1.0, pitch: 0.9),
  };

  @override
  bool operator ==(Object other) =>
      other is NarrationVoice && other.gender == gender && other.tone == tone;

  @override
  int get hashCode => Object.hash(gender, tone);
}

/// One text to speak, from the text list.
class NarrationLine {
  const NarrationLine({
    required this.overlayId,
    required this.text,
    required this.start,
  });

  final String overlayId;
  final String text;

  /// Where the text starts on the timeline; the narration starts there too.
  final Duration start;
}

/// A spoken line: a WAV file in the run's folder.
class NarrationAudio {
  const NarrationAudio({
    required this.line,
    required this.path,
    required this.duration,
  });

  final NarrationLine line;
  final String path;

  /// Read from the WAV header; null when it couldn't be read.
  final Duration? duration;
}

/// How far a run is: lines done of all, and whether it is waiting out the
/// AI voice's per-minute limit.
typedef NarrationProgress = ({int done, int total, bool waiting});

class NarrationCancelled implements Exception {
  const NarrationCancelled();
}

class NarrationException implements Exception {
  const NarrationException(this.code);

  /// `text_too_long`, `too_many`, `insufficient_credits`, `needs_credits`
  /// (an ad can't pay for this length), `rate_limited`, `network`, `failed`,
  /// `no_voice`.
  final String code;

  @override
  String toString() => 'NarrationException($code)';
}

/// Turns the text list's texts into speech files, one per text.
class NarrationService {
  NarrationService._();

  static final instance = NarrationService._();

  /// Server limits (`server/lib/narration.ts`).
  static const maxTextChars = 200;
  static const maxLines = 50;
  static const maxTotalChars = 4000;

  /// One AI call: at most this many texts and characters (one longer text
  /// goes alone).
  static const maxChunkLines = 12;
  static const maxChunkChars = 300;

  /// The TTS model's per-minute limit: wait this long, this many times.
  static const _rateLimitWait = Duration(seconds: 8);
  static const _maxRateLimitWaits = 8;

  bool _cancelled = false;
  final Set<http.Client> _clients = {};

  void cancel() {
    _cancelled = true;
    for (final c in _clients) {
      c.close();
    }
    unawaited(DeviceSpeechService.instance.stop().catchError((_) {}));
  }

  void _checkCancel() {
    if (_cancelled) throw const NarrationCancelled();
  }

  /// The pause read between two texts of one AI call.
  static const _pauseSeconds = 1.0;

  /// Seconds a letter takes to say, by script (spaces are free); the server
  /// estimates the same way.
  static double _letterSeconds(int r) {
    if (r == 0x20 || r == 0x09 || r == 0x0A || r == 0x0D || r == 0x3000) {
      return 0;
    }
    if (r >= 0xAC00 && r <= 0xD7A3 || r >= 0x1100 && r <= 0x11FF) {
      return 1 / 6.5;
    }
    if (r >= 0x3040 && r <= 0x30FF) return 1 / 7.5;
    if (r >= 0x4E00 && r <= 0x9FFF) return 1 / 4.5;
    return 1 / 13;
  }

  /// About how long [lines] take to say (what the AI voice costs): their
  /// letters plus a pause per text.
  static Duration estimateSpeech(List<NarrationLine> lines) {
    var seconds = 0.0;
    for (final l in lines) {
      for (final r in l.text.trim().runes) {
        seconds += _letterSeconds(r);
      }
      seconds += _pauseSeconds;
    }
    return Duration(milliseconds: (seconds * 1000).round());
  }

  /// Why the AI voice can't read [lines] (an error code), or null.
  static String? cloudLimitError(List<NarrationLine> lines) {
    if (lines.length > maxLines) return 'too_many';
    var total = 0;
    for (final l in lines) {
      if (l.text.length > maxTextChars) return 'text_too_long';
      total += l.text.length;
    }
    return total > maxTotalChars ? 'too_many' : null;
  }

  /// The language the texts are written in (ISO 639-1), from their letters:
  /// Hangul → ko, kana → ja, other CJK → zh, else en.
  static String guessLanguage(Iterable<String> texts) {
    var hangul = 0, kana = 0, han = 0, latin = 0;
    for (final t in texts) {
      for (final r in t.runes) {
        if (r >= 0xAC00 && r <= 0xD7A3 || r >= 0x1100 && r <= 0x11FF) {
          hangul++;
        } else if (r >= 0x3040 && r <= 0x30FF) {
          kana++;
        } else if (r >= 0x4E00 && r <= 0x9FFF) {
          han++;
        } else if (r >= 0x41 && r <= 0x7A) {
          latin++;
        }
      }
    }
    if (hangul > 0 && hangul >= kana && hangul >= han) return 'ko';
    if (kana > 0) return 'ja';
    if (han > latin) return 'zh';
    return 'en';
  }

  /// Length of a PCM WAV from its bytes (walks the chunks), or null.
  static Duration? wavDuration(Uint8List bytes) {
    if (bytes.length < 12) return null;
    final data = ByteData.sublistView(bytes);
    String tag(int at) => String.fromCharCodes(bytes.sublist(at, at + 4));
    if (tag(0) != 'RIFF' || tag(8) != 'WAVE') return null;
    int? byteRate;
    var at = 12;
    while (at + 8 <= bytes.length) {
      final id = tag(at);
      var size = data.getUint32(at + 4, Endian.little);
      if (id == 'fmt ' && at + 20 <= bytes.length) {
        byteRate = data.getUint32(at + 16, Endian.little);
      } else if (id == 'data') {
        // Some writers leave the size open (0 or 0xFFFFFFFF): use the rest.
        final rest = bytes.length - at - 8;
        if (size == 0 || size > rest) size = rest;
        if (byteRate == null || byteRate == 0) return null;
        return Duration(microseconds: (size * 1e6 / byteRate).round());
      }
      at += 8 + size + (size.isOdd ? 1 : 0);
    }
    return null;
  }

  /// Speaks every line into [outDir]. [payment] (`ad` / `credits`) is how
  /// the AI run was paid; ignored for the device. [token] of an earlier paid
  /// run covers these lines: nothing is paid again.
  Future<List<NarrationAudio>> generate({
    required NarrationEngine engine,
    required NarrationVoice voice,
    required List<NarrationLine> lines,
    required String payment,
    String? token,
    required Directory outDir,
    required void Function(NarrationProgress progress) onProgress,
  }) async {
    _cancelled = false;
    await outDir.create(recursive: true);
    return switch (engine) {
      NarrationEngine.device => _generateOnDevice(
        voice,
        lines,
        outDir,
        onProgress,
      ),
      NarrationEngine.cloud => _generateInCloud(
        voice,
        lines,
        payment,
        token,
        outDir,
        onProgress,
      ),
    };
  }

  /// Speaks [text] with the device voice into [outDir] (the sheet's
  /// preview). Free, so no payment.
  Future<String> previewOnDevice({
    required NarrationVoice voice,
    required String text,
    required Directory outDir,
  }) async {
    await outDir.create(recursive: true);
    final lang = guessLanguage([text]);
    final pick = await _deviceVoice(lang, voice);
    final path = p.join(outDir.path, 'preview_${const Uuid().v4()}.wav');
    await _speakOnDevice(text, path, lang, pick);
    return path;
  }

  Future<({String? id, double rate, double pitch})> _deviceVoice(
    String lang,
    NarrationVoice voice,
  ) async {
    final voices = await DeviceSpeechService.instance.voices(lang);
    final prosody = voice.deviceProsody;
    final match = voices.where((v) => v.gender == voice.gender.name);
    if (match.isNotEmpty) {
      return (id: match.first.id, rate: prosody.rate, pitch: prosody.pitch);
    }
    // No voice of that gender (Android never says): the best voice, pitched
    // down for a male voice (or up when it is a known male voice).
    final fallback = voices.firstOrNull;
    final shift = switch (voice.gender) {
      NarrationGender.male => 0.78,
      NarrationGender.female => fallback?.gender == 'male' ? 1.25 : 1.0,
    };
    return (id: fallback?.id, rate: prosody.rate, pitch: prosody.pitch * shift);
  }

  Future<void> _speakOnDevice(
    String text,
    String path,
    String lang,
    ({String? id, double rate, double pitch}) pick,
  ) async {
    try {
      await DeviceSpeechService.instance.synthesize(
        text: text,
        path: path,
        lang: lang,
        voiceId: pick.id,
        rate: pick.rate,
        pitch: pick.pitch,
      );
    } on PlatformException catch (e) {
      _checkCancel();
      debugPrint('[Narration] device speech failed: ${e.code} ${e.message}');
      throw NarrationException(e.code == 'unavailable' ? 'no_voice' : 'failed');
    }
  }

  Future<List<NarrationAudio>> _generateOnDevice(
    NarrationVoice voice,
    List<NarrationLine> lines,
    Directory outDir,
    void Function(NarrationProgress progress) onProgress,
  ) async {
    final lang = guessLanguage(lines.map((l) => l.text));
    final pick = await _deviceVoice(lang, voice);
    final out = <NarrationAudio>[];
    onProgress((done: 0, total: lines.length, waiting: false));
    for (final line in lines) {
      _checkCancel();
      final path = p.join(outDir.path, 'narration_${const Uuid().v4()}.wav');
      await _speakOnDevice(line.text, path, lang, pick);
      final file = File(path);
      if (!await file.exists()) throw const NarrationException('failed');
      out.add(
        NarrationAudio(
          line: line,
          path: path,
          duration: wavDuration(await file.readAsBytes()),
        ),
      );
      onProgress((done: out.length, total: lines.length, waiting: false));
    }
    return out;
  }

  /// Consecutive [lines] in runs the server speaks in one call
  /// (`server/lib/narration.ts` chunk limits), as `[from, to)`.
  static List<(int, int)> cloudChunks(List<NarrationLine> lines) {
    final out = <(int, int)>[];
    var from = 0;
    var chars = 0;
    for (var i = 0; i < lines.length; i++) {
      final len = lines[i].text.length;
      final size = i - from;
      if (size > 0 && (size >= maxChunkLines || chars + len > maxChunkChars)) {
        out.add((from, i));
        from = i;
        chars = 0;
      }
      chars += len;
    }
    if (from < lines.length) out.add((from, lines.length));
    return out;
  }

  Future<List<NarrationAudio>> _generateInCloud(
    NarrationVoice voice,
    List<NarrationLine> lines,
    String payment,
    String? paidToken,
    Directory outDir,
    void Function(NarrationProgress progress) onProgress,
  ) async {
    final limit = cloudLimitError(lines);
    if (limit != null) throw NarrationException(limit);
    final texts = [for (final l in lines) l.text];
    final out = <NarrationAudio>[];
    onProgress((done: 0, total: lines.length, waiting: false));
    var token = paidToken;
    // One chunk at a time: the TTS model takes few calls a minute.
    for (final (from, to) in cloudChunks(lines)) {
      _checkCancel();
      final data = await _callWithWait(
        voice,
        texts,
        from,
        to,
        payment: token == null ? payment : null,
        token: token,
        onWaiting: (waiting) => onProgress((
          done: out.length,
          total: lines.length,
          waiting: waiting,
        )),
      );
      // The first call is the paid one, if none was, and returns the run's
      // token.
      if (token == null) {
        final t = data['token'];
        if (t is! String) throw const NarrationException('failed');
        token = t;
      }
      final clips = data['clips'];
      if (clips is! List || clips.length != to - from) {
        throw const NarrationException('failed');
      }
      for (var i = 0; i < clips.length; i++) {
        final clip = clips[i];
        if (clip is! String) throw const NarrationException('failed');
        final bytes = base64Decode(clip);
        final path = p.join(outDir.path, 'narration_${const Uuid().v4()}.wav');
        await File(path).writeAsBytes(bytes, flush: true);
        out.add(
          NarrationAudio(
            line: lines[from + i],
            path: path,
            duration: wavDuration(bytes),
          ),
        );
      }
      onProgress((done: out.length, total: lines.length, waiting: false));
    }
    return out;
  }

  /// [_call], waiting out the TTS model's per-minute limit and retrying a
  /// brief failure once.
  Future<Map<String, dynamic>> _callWithWait(
    NarrationVoice voice,
    List<String> texts,
    int from,
    int to, {
    required String? payment,
    required String? token,
    required ValueChanged<bool> onWaiting,
  }) async {
    var waits = 0;
    var retried = false;
    while (true) {
      try {
        return await _call(
          voice,
          texts,
          from,
          to,
          payment: payment,
          token: token,
        );
      } on NarrationException catch (e) {
        if (e.code == 'rate_limited' && waits < _maxRateLimitWaits) {
          waits++;
          onWaiting(true);
          await _sleep(_rateLimitWait);
          onWaiting(false);
          continue;
        }
        // A paid run's later chunks get one retry for a brief failure.
        if (token != null &&
            !retried &&
            (e.code == 'network' || e.code == 'failed')) {
          retried = true;
          continue;
        }
        rethrow;
      }
    }
  }

  /// Waits [d], ending early with [NarrationCancelled] on [cancel].
  Future<void> _sleep(Duration d) async {
    final end = DateTime.now().add(d);
    while (DateTime.now().isBefore(end)) {
      _checkCancel();
      await Future<void>.delayed(const Duration(milliseconds: 250));
    }
    _checkCancel();
  }

  Future<Map<String, dynamic>> _call(
    NarrationVoice voice,
    List<String> texts,
    int from,
    int to, {
    required String? payment,
    required String? token,
  }) async {
    _checkCancel();
    final client = AutoCaptionService.newClient();
    _clients.add(client);
    try {
      return await AutoCaptionService.instance.postJson(
        client,
        'narration',
        {
          'voice': voice.cloudId,
          'texts': texts,
          'from': from,
          'to': to,
          'token': ?token,
        },
        headers: {'x-pay': ?payment},
      );
    } on AutoCaptionException catch (e) {
      _checkCancel();
      throw NarrationException(switch (e.code) {
        'insufficient_credits' => 'insufficient_credits',
        'needs_credits' => 'needs_credits',
        'rate_limited' => 'rate_limited',
        'too_long' => 'text_too_long',
        'network' => 'network',
        _ => 'failed',
      });
    } finally {
      _clients.remove(client);
      client.close();
    }
  }
}

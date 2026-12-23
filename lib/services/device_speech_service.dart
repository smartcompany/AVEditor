import 'package:flutter/services.dart';

/// One installed system voice.
class DeviceVoice {
  const DeviceVoice({
    required this.id,
    required this.name,
    required this.language,
    required this.gender,
    required this.quality,
  });

  factory DeviceVoice.fromMap(Map<Object?, Object?> m) => DeviceVoice(
    id: m['id'] as String,
    name: m['name'] as String,
    language: m['language'] as String,
    gender: m['gender'] as String,
    quality: (m['quality'] as num).toInt(),
  );

  final String id;
  final String name;

  /// BCP 47 tag, e.g. `ko-KR`.
  final String language;

  /// `female`, `male`, or empty when the system doesn't say (Android).
  final String gender;

  /// Higher is better (platform scale).
  final int quality;
}

/// The phone's own text-to-speech (free, offline): native channel
/// `aveditor/speech_synth` (ios/Runner/SpeechSynthChannel.swift, shared with
/// macOS, and android/…/SpeechSynthChannel.kt).
class DeviceSpeechService {
  DeviceSpeechService._();

  static final instance = DeviceSpeechService._();

  static const _channel = MethodChannel('aveditor/speech_synth');

  /// Installed voices for [lang] (ISO 639-1), best first.
  Future<List<DeviceVoice>> voices(String lang) async {
    final list = await _channel.invokeListMethod<Object?>('voices', {
      'lang': lang,
    });
    return [
      for (final v in list ?? const [])
        if (v is Map) DeviceVoice.fromMap(v),
    ];
  }

  /// Speaks [text] into a WAV file at [path]. [rate] and [pitch] are
  /// multipliers of the normal speed and pitch. One call at a time.
  Future<void> synthesize({
    required String text,
    required String path,
    required String lang,
    required String? voiceId,
    required double rate,
    required double pitch,
  }) async {
    await _channel.invokeMethod<Object?>('synthesize', {
      'text': text,
      'path': path,
      'lang': lang,
      'voiceId': ?voiceId,
      'rate': rate,
      'pitch': pitch,
    });
  }

  /// Stops a running [synthesize] (it then fails with `cancelled`).
  Future<void> stop() => _channel.invokeMethod<void>('stop');
}

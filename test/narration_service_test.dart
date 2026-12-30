import 'dart:io';
import 'dart:typed_data';

import 'package:aveditor/models/project_music.dart';
import 'package:aveditor/services/music_storage_service.dart';
import 'package:aveditor/services/credit_service.dart';
import 'package:aveditor/services/narration_service.dart';
import 'package:flutter_test/flutter_test.dart';

/// A 16-bit mono WAV of [seconds] of silence, with an extra chunk before
/// `data` like some writers add.
Uint8List _wav(double seconds, {int rate = 24000, bool extraChunk = false}) {
  final samples = (seconds * rate).round();
  final dataBytes = samples * 2;
  final extra = extraChunk ? 12 : 0;
  final b = BytesBuilder();
  void str(String s) => b.add(s.codeUnits);
  void u32(int v) =>
      b.add((ByteData(4)..setUint32(0, v, Endian.little)).buffer.asUint8List());
  void u16(int v) =>
      b.add((ByteData(2)..setUint16(0, v, Endian.little)).buffer.asUint8List());
  str('RIFF');
  u32(36 + extra + dataBytes);
  str('WAVE');
  str('fmt ');
  u32(16);
  u16(1);
  u16(1);
  u32(rate);
  u32(rate * 2);
  u16(2);
  u16(16);
  if (extraChunk) {
    str('FLLR');
    u32(4);
    u32(0);
  }
  str('data');
  u32(dataBytes);
  b.add(Uint8List(dataBytes));
  return b.toBytes();
}

NarrationLine _line(String text, [int i = 0]) => NarrationLine(
  overlayId: 'o$i',
  text: text,
  start: Duration(seconds: i),
);

void main() {
  test('guesses the language from the letters', () {
    expect(NarrationService.guessLanguage(['제주도 바다', 'Jeju']), 'ko');
    expect(NarrationService.guessLanguage(['こんにちは、東京']), 'ja');
    expect(NarrationService.guessLanguage(['你好，北京']), 'zh');
    expect(NarrationService.guessLanguage(['Hello there']), 'en');
    expect(NarrationService.guessLanguage(['123 !!']), 'en');
  });

  test('reads a WAV length, past extra chunks', () {
    expect(
      NarrationService.wavDuration(_wav(1.5)),
      const Duration(milliseconds: 1500),
    );
    expect(
      NarrationService.wavDuration(_wav(2, rate: 22050, extraChunk: true)),
      const Duration(seconds: 2),
    );
    expect(NarrationService.wavDuration(Uint8List.fromList([1, 2, 3])), isNull);
  });

  test('chunks follow the server limits', () {
    final short = [for (var i = 0; i < 30; i++) _line('짧은 자막 $i', i)];
    final chunks = NarrationService.cloudChunks(short);
    expect(chunks.first, (0, NarrationService.maxChunkLines));
    expect(chunks.last.$2, 30);
    for (var i = 1; i < chunks.length; i++) {
      expect(chunks[i].$1, chunks[i - 1].$2, reason: 'no gaps');
    }
    // A long text goes alone, and characters cap a chunk.
    final long = [
      _line('a' * 120, 0),
      _line('b' * 120, 1),
      _line('c' * 120, 2),
      _line('d' * 200, 3),
    ];
    expect(NarrationService.cloudChunks(long), [(0, 2), (2, 3), (3, 4)]);
  });

  test('AI voice limits', () {
    expect(NarrationService.cloudLimitError([_line('hi')]), isNull);
    expect(
      NarrationService.cloudLimitError([
        _line('x' * (NarrationService.maxTextChars + 1)),
      ]),
      'text_too_long',
    );
    expect(
      NarrationService.cloudLimitError([
        for (var i = 0; i <= NarrationService.maxLines; i++) _line('x', i),
      ]),
      'too_many',
    );
  });

  test('voice ids match the server', () {
    expect(
      const NarrationVoice(NarrationGender.female, NarrationTone.calm).cloudId,
      'female_calm',
    );
    expect(
      const NarrationVoice(NarrationGender.male, NarrationTone.firm).cloudId,
      'male_firm',
    );
  });

  test('a narration file moves into the project as an audio clip', () async {
    final root = await Directory.systemTemp.createTemp('narration_import');
    addTearDown(() => root.delete(recursive: true));
    final project = await Directory('${root.path}/project').create();
    final spoken = File('${root.path}/narration_tmp.wav')
      ..writeAsBytesSync(_wav(0.5));
    final clip = await MusicStorageService().importNarration(
      projectDir: project.path,
      path: spoken.path,
      title: '첫 번째 자막',
      duration: const Duration(milliseconds: 500),
      timelineStart: const Duration(seconds: 3),
      overlayId: 'caption-1',
    );
    expect(clip.narratedOverlayId, 'caption-1');
    expect(
      ProjectMusic.fromJson(clip.toJson()).copyWith(lane: 2).narratedOverlayId,
      'caption-1',
      reason: 'kept when saved and moved',
    );
    expect(spoken.existsSync(), false, reason: 'moved, not copied');
    expect(File('${project.path}/${clip.fileName}').existsSync(), true);
    expect(clip.fileName, startsWith('narration_'));
    expect(clip.fileName, endsWith('.wav'));
    expect(clip.isRecording, false, reason: 'auto captions skip it');
    expect(clip.title, '첫 번째 자막');
    expect(clip.timelineStart, const Duration(seconds: 3));
    expect(clip.volume, 1.0);
    // Shorter than the shortest clip: the clip is padded, the file not.
    expect(clip.fileDuration, const Duration(milliseconds: 500));
    expect(clip.clipDuration, minMusicClipDuration);
  });

  test('expected speech length and AI blocks', () {
    final credits = CreditService.instance;
    addTearDown(() => credits.debugSet(balance: 0, costs: const {}));
    int units(List<NarrationLine> lines) => credits.unitsFor(
      'ai_narration',
      NarrationService.estimateSpeech(lines),
    );
    void adCovers(int seconds) => credits.debugSet(
      balance: 0,
      costs: const {},
      adLengths: {'ai_narration': Duration(seconds: seconds)},
    );
    adCovers(90);
    // 20 Hangul letters (≈ 3.1 s) + 2 marks + one pause ≈ 4.2 s; spoken 4.0 s.
    final one = [_line('제주도 바다는 오늘도 맑아요. 천천히 걸어볼까요?')];
    expect(
      NarrationService.estimateSpeech(one).inMilliseconds,
      closeTo(4230, 20),
    );
    expect(units(one), 1);
    // A long video with few words costs little: 20 short captions.
    final sparse = [for (var i = 0; i < 20; i++) _line('가나다라마', i)];
    expect(NarrationService.estimateSpeech(sparse).inSeconds, 35);
    expect(units(sparse), 1);
    // Just over one block → two.
    final long = [for (var i = 0; i < 7; i++) _line('가' * 90, i)];
    expect(NarrationService.estimateSpeech(long).inSeconds, greaterThan(90));
    expect(units(long), 2);
    // The dashboard decides what one ad covers.
    adCovers(30);
    expect(units(sparse), 2);
    // No answer from the server: it checks the run itself.
    credits.debugSet(balance: 0, costs: const {});
    expect(units(long), 1);
    // English reads faster per letter.
    expect(
      NarrationService.estimateSpeech([_line('a' * 130)]),
      const Duration(seconds: 11),
    );
  });
}

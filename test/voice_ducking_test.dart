import 'package:aveditor/models/project_music.dart';
import 'package:aveditor/models/voice_ducking.dart';
import 'package:aveditor/services/export_audio_mixdown.dart';
import 'package:flutter_test/flutter_test.dart';

ProjectMusic _clip(
  String file,
  int startMs,
  int lengthMs, {
  bool? duck,
  double volume = 1,
}) => ProjectMusic(
  title: file,
  fileName: file,
  timelineStart: Duration(milliseconds: startMs),
  clipDuration: Duration(milliseconds: lengthMs),
  volume: volume,
  duckUnderVoice: duck,
);

void main() {
  final music = _clip('music_a.mp3', 0, 30000, duck: true);
  final line1 = _clip('narration_1.wav', 5000, 2000);
  final take = _clip('recording_1.m4a', 15000, 3000);

  double at(VoiceDucking ducking, int ms) =>
      ducking.gainAt(Duration(milliseconds: ms));

  test('music goes down before a voice and comes back after it', () {
    final ducking = VoiceDucking.forClip(music, [music, take, line1]);
    expect(at(ducking, 4000), 1);
    expect(at(ducking, 4850), closeTo(0.625, 0.001));
    expect(at(ducking, 5000), VoiceDucking.level);
    expect(at(ducking, 7000), VoiceDucking.level);
    expect(at(ducking, 7300), closeTo(0.625, 0.001));
    expect(at(ducking, 7600), 1);
    expect(at(ducking, 16000), VoiceDucking.level);
  });

  test('stays down between sentences close together', () {
    final line2 = _clip('narration_2.wav', 8000, 2000);
    final ducking = VoiceDucking.forClip(music, [music, line1, line2]);
    expect(ducking.spans, hasLength(1));
    expect(at(ducking, 7500), VoiceDucking.level);
  });

  test('voices, muted voices and music switched off leave it alone', () {
    final off = _clip('music_b.mp3', 0, 30000, duck: false);
    final old = _clip('music_c.mp3', 0, 30000);
    final muted = _clip('narration_3.wav', 5000, 2000, volume: 0);
    expect(VoiceDucking.forClip(line1, [line1, take]).spans, isEmpty);
    expect(VoiceDucking.forClip(off, [off, line1]).spans, isEmpty);
    expect(VoiceDucking.forClip(old, [old, line1]).spans, isEmpty);
    expect(VoiceDucking.forClip(music, [music, muted]).spans, isEmpty);
  });

  test('the choice is saved, and unset in older projects', () {
    expect(ProjectMusic.fromJson(music.toJson()).duckUnderVoice, isTrue);
    final old = _clip('music_c.mp3', 0, 30000).toJson();
    expect(old.containsKey('duckUnderVoice'), isFalse);
    expect(ProjectMusic.fromJson(old).duckUnderVoice, isNull);
  });

  test('the first voice turns it on, unless it was turned off', () {
    final tracks = [
      _clip('music_c.mp3', 0, 30000),
      _clip('music_b.mp3', 0, 30000, duck: false),
    ];
    duckMusicForFirstVoice(tracks);
    expect(tracks.map((m) => m.duckUnderVoice), [true, false]);
  });

  test('a project that already has a voice is left as it was', () {
    final tracks = [_clip('music_c.mp3', 0, 30000), line1];
    duckMusicForFirstVoice(tracks);
    expect(tracks.first.duckUnderVoice, isNull);
  });

  test('the export only carries voices over the clip', () {
    final ducking = VoiceDucking.forClip(music, [music, line1, take]);
    AudioMixInput input(VoiceDucking ducking) => AudioMixInput(
      path: '/m.mp3',
      sourceStartMs: 0,
      durationMs: 6000,
      timelineStartMs: 4900,
      volume: 1,
      fadeInMs: 0,
      fadeOutMs: 0,
      ducking: ducking,
    );
    expect(
      ExportAudioMixdown.gainExpression(input(ducking)),
      '1.0000*(1-0.75*(clip(min((t-(-0.200))/0.300,(2.700-t)/0.600),0,1)))',
    );
    expect(
      ExportAudioMixdown.gainExpression(input(VoiceDucking.none)),
      '1.0000',
    );
  });
}

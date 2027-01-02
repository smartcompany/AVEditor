import 'dart:io';

import 'package:aveditor/models/project_music.dart';
import 'package:aveditor/models/video_project.dart';
import 'package:aveditor/models/voice_ducking.dart';
import 'package:aveditor/services/music_preview_player.dart';
import 'package:aveditor/services/music_storage_service.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:path/path.dart' as p;

/// The sound plugin's native side: which file each player holds and whether
/// it sounds.
class _FakeAudio {
  _FakeAudio() {
    _messenger.setMockMethodCallHandler(
      const MethodChannel('xyz.luan/audioplayers.global'),
      (_) async => null,
    );
    _messenger.setMockStreamHandler(
      const EventChannel('xyz.luan/audioplayers.global/events'),
      MockStreamHandler.inline(onListen: (_, _) {}),
    );
    _messenger.setMockMethodCallHandler(
      const MethodChannel('xyz.luan/audioplayers'),
      _onCall,
    );
  }

  final _messenger =
      TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger;
  final _events = <String, MockStreamHandlerEventSink>{};
  final _files = <String, String>{};
  final _playing = <String>{};
  final volumes = <String, double>{};

  /// File and position (ms) of every seek.
  final seeks = <(String, int)>[];

  Set<String> get sounding => {for (final id in _playing) _files[id]!};

  void finish(String file) {
    final id = _playing.firstWhere((id) => _files[id] == file);
    _playing.remove(id);
    _events[id]!.success({'event': 'audio.onComplete'});
  }

  Future<Object?> _onCall(MethodCall call) async {
    final args = call.arguments as Map;
    final id = args['playerId'] as String;
    switch (call.method) {
      case 'create':
        _messenger.setMockStreamHandler(
          EventChannel('xyz.luan/audioplayers/events/$id'),
          MockStreamHandler.inline(onListen: (_, sink) => _events[id] = sink),
        );
      case 'setSourceUrl':
        _playing.remove(id);
        _files[id] = p.basename(args['url'] as String);
        _events[id]!.success({'event': 'audio.onPrepared', 'value': true});
      case 'seek':
        seeks.add((_files[id]!, args['position'] as int));
        _events[id]!.success({'event': 'audio.onSeekComplete'});
      case 'setVolume':
        volumes[_files[id] ?? ''] = args['volume'] as double;
      case 'resume':
        _playing.add(id);
      case 'pause' || 'stop' || 'dispose':
        _playing.remove(id);
    }
    return null;
  }
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  late _FakeAudio audio;
  late Directory dir;
  late VideoProject project;
  late MusicPreviewPlayer preview;
  var playing = true;

  ProjectMusic clip(String name, int startS, int lengthS, int lane) {
    final music = ProjectMusic(
      id: name,
      title: name,
      fileName: name,
      timelineStart: Duration(seconds: startS),
      clipDuration: Duration(seconds: lengthS),
      volume: 0.5,
      lane: lane,
    );
    File(MusicStorageService.musicPath(dir.path, music)).writeAsBytesSync([0]);
    return music;
  }

  setUp(() {
    audio = _FakeAudio();
    dir = Directory.systemTemp.createTempSync('music_preview');
    playing = true;
    // Narration line by line on one lane, music on another.
    project = VideoProject(
      id: 'p',
      sourcePath: '${dir.path}/source.mp4',
      duration: const Duration(seconds: 20),
      musicTracks: [
        clip('music', 0, 20, 0),
        clip('line1', 2, 3, 1),
        clip('line2', 5, 3, 1),
      ],
    );
    preview = MusicPreviewPlayer(isPlaying: () => playing);
  });

  tearDown(() async {
    await preview.dispose();
    dir.deleteSync(recursive: true);
  });

  const s = Duration(seconds: 1);

  test('music and narration sound together', () async {
    await preview.sync(project, s * 3);
    expect(audio.sounding, {'music', 'line1'});
    expect(audio.seeks, containsAll([('music', 3000), ('line1', 1000)]));
  });

  test('music plays on while narration lines come and go', () async {
    await preview.sync(project, s);
    expect(audio.sounding, {'music'});
    await preview.tick(project, s * 2);
    expect(audio.sounding, {'music', 'line1'});
    await preview.tick(project, s * 5);
    expect(audio.sounding, {'music', 'line2'});
    await preview.tick(project, s * 9);
    expect(audio.sounding, {'music'});
    expect(audio.seeks.where((seek) => seek.$1 == 'music'), hasLength(1));
  });

  test('pausing the preview silences every clip', () async {
    await preview.sync(project, s * 3);
    playing = false;
    await preview.sync(project, s * 3);
    expect(audio.sounding, isEmpty);
    playing = true;
    await preview.sync(project, s * 3);
    expect(audio.sounding, {'music', 'line1'});
    await preview.pause();
    expect(audio.sounding, isEmpty);
  });

  test('music set to it is quieter while a voice sounds', () async {
    project.musicTracks
      ..clear()
      ..addAll([
        clip('music', 0, 20, 0).copyWith(duckUnderVoice: true),
        clip('narration_1.wav', 5, 3, 1),
      ]);
    await preview.sync(project, s * 3);
    expect(audio.volumes['music'], 0.5);
    await preview.tick(project, s * 6);
    expect(audio.volumes['music'], 0.5 * VoiceDucking.level);
    expect(audio.volumes['narration_1.wav'], 0.5);
    await preview.tick(project, s * 9);
    expect(audio.volumes['music'], 0.5);
  });

  test('a removed clip stops, the other goes on', () async {
    await preview.sync(project, s * 3);
    project.musicTracks.removeWhere((music) => music.id == 'line1');
    await preview.sync(project, s * 3);
    expect(audio.sounding, {'music'});
  });

  test('a file shorter than its clip is not restarted until rewound', () async {
    await preview.sync(project, s * 3);
    audio.finish('line1');
    await pumpEventQueue();
    await preview.tick(project, s * 4);
    expect(audio.sounding, {'music'});
    await preview.sync(project, s * 2);
    expect(audio.sounding, {'music', 'line1'});
  });

  test('closed for an export: silent, and opens again afterwards', () async {
    await preview.sync(project, const Duration(seconds: 3));
    expect(audio.sounding, {'music', 'line1'});
    await preview.close();
    expect(audio.sounding, isEmpty);
    await preview.sync(project, const Duration(seconds: 3));
    expect(audio.sounding, {'music', 'line1'});
  });
}

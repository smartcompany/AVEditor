import 'dart:async';
import 'dart:io';

import 'package:aveditor/models/project_music.dart';
import 'package:aveditor/models/video_project.dart';
import 'package:aveditor/models/voice_ducking.dart';
import 'package:aveditor/services/music_storage_service.dart';
import 'package:audioplayers/audioplayers.dart';

/// Plays the project's audio clips (music, narration, recordings) along with
/// the editor preview. Clips that overlap sound together, each on a player of
/// its own, like in the export.
class MusicPreviewPlayer {
  MusicPreviewPlayer({required this.isPlaying});

  /// Whether the preview is running right now.
  final bool Function() isPlaying;

  final _voices = <_Voice>[];
  var _disposed = false;

  /// Puts every clip under [playhead] at its place, playing or paused like
  /// the preview, and silences the rest.
  Future<void> sync(VideoProject? project, Duration playhead) async {
    if (_disposed) return;
    final clips = project == null
        ? const <ProjectMusic>[]
        : musicClipsAtTime(project.musicTracks, playhead);
    _leaveClipsNotIn(clips);
    final starts = [
      for (final clip in clips)
        _start(_voiceFor(clip), clip, project!, playhead),
    ];
    await Future.wait([_pauseIdle(), ...starts]);
  }

  /// During playback: starts and stops clips as the playhead enters and leaves
  /// them and follows their fades. Clips already sounding are not interrupted.
  Future<void> tick(VideoProject project, Duration playhead) async {
    if (_disposed) return;
    final clips = musicClipsAtTime(project.musicTracks, playhead);
    final left = _leaveClipsNotIn(clips);
    final work = <Future<void>>[];
    for (final clip in clips) {
      final voice = _voiceOf(clip.id);
      if (voice == null) {
        work.add(_start(_voiceFor(clip), clip, project, playhead));
        continue;
      }
      if (voice.busy) continue;
      work.add(
        _safe(() => voice.player.setVolume(_volumeOf(clip, project, playhead))),
      );
      final wentBack = playhead < voice.playhead;
      voice.playhead = playhead;
      if (!isPlaying() || voice.player.state == PlayerState.playing) continue;
      // The file ended before its clip did: nothing left to play.
      if (voice.player.state == PlayerState.completed && !wentBack) continue;
      work.add(_start(voice, clip, project, playhead));
    }
    if (left) work.add(_pauseIdle());
    await Future.wait(work);
  }

  Future<void> pause() =>
      Future.wait([for (final voice in _voices) _pause(voice)]);

  /// Lets go of every player; the next [sync] opens them again.
  Future<void> close() async {
    final voices = [..._voices];
    _voices.clear();
    for (final voice in voices) {
      voice.gen++;
    }
    await Future.wait([
      for (final voice in voices) _safe(voice.player.dispose),
    ]);
  }

  Future<void> dispose() {
    _disposed = true;
    return close();
  }

  /// Its own volume and fades, lowered while a voice sounds.
  static double _volumeOf(
    ProjectMusic clip,
    VideoProject project,
    Duration playhead,
  ) =>
      clip.volumeAt(playhead - clip.timelineStart) *
      VoiceDucking.forClip(clip, project.musicTracks).gainAt(playhead);

  _Voice? _voiceOf(String clipId) {
    for (final voice in _voices) {
      if (voice.clipId == clipId) return voice;
    }
    return null;
  }

  /// The clip's own player, else an idle one, else a new one.
  _Voice _voiceFor(ProjectMusic clip) {
    var voice = _voiceOf(clip.id);
    if (voice == null) {
      for (final candidate in _voices) {
        if (candidate.clipId != null) continue;
        voice = candidate;
        break;
      }
    }
    if (voice == null) {
      voice = _Voice(takesFocus: _voices.isEmpty);
      _voices.add(voice);
    }
    voice.clipId = clip.id;
    return voice;
  }

  /// True when a player was let go.
  bool _leaveClipsNotIn(List<ProjectMusic> clips) {
    var left = false;
    for (final voice in _voices) {
      final id = voice.clipId;
      if (id == null || clips.any((clip) => clip.id == id)) continue;
      voice.clipId = null;
      left = true;
    }
    return left;
  }

  Future<void> _pauseIdle() => Future.wait([
    for (final voice in _voices)
      if (voice.clipId == null) _pause(voice),
  ]);

  // Prefer pause over stop — seek hangs forever after stop (audioplayers).
  Future<void> _pause(_Voice voice) {
    voice.gen++;
    voice.busy = false;
    return _safe(voice.player.pause);
  }

  Future<void> _start(
    _Voice voice,
    ProjectMusic clip,
    VideoProject project,
    Duration playhead,
  ) async {
    // A newer start or pause of the same player wins.
    final gen = ++voice.gen;
    bool stale() => gen != voice.gen;
    voice.busy = true;
    voice.playhead = playhead;
    final player = voice.player;
    final path = MusicStorageService.musicPath(project.projectDir, clip);
    if (!await File(path).exists()) {
      if (stale()) return;
      voice.clipId = null;
      await _pause(voice);
      return;
    }
    if (stale()) return;

    await voice.ready;
    if (stale()) return;
    final needsLoad =
        voice.path != path ||
        player.state == PlayerState.stopped ||
        player.state == PlayerState.completed;
    if (needsLoad) {
      voice.path = null;
      await _safe(() => player.setSource(DeviceFileSource(path)));
      if (stale()) return;
      voice.path = path;
    }

    final offset = playhead - clip.timelineStart;
    await _safe(() => player.setVolume(_volumeOf(clip, project, playhead)));
    if (stale()) return;
    await _safe(() => player.seek(clip.sourceOffset + offset));
    if (stale()) return;
    await _safe(isPlaying() ? player.resume : player.pause);
    if (stale()) return;
    voice.busy = false;
  }

  /// audioplayers: [AudioPlayer.seek] never completes while stopped (30s
  /// TimeoutException).
  static Future<void> _safe(Future<void> Function() op) async {
    try {
      await op().timeout(const Duration(seconds: 2));
    } on TimeoutException {
      // Ignore — a later sync recovers after reload.
    } catch (_) {
      // Transient native player failures while scrubbing.
    }
  }
}

class _Voice {
  /// Android lets one player at a time hold the audio focus and pauses the one
  /// that loses it, so only the first player asks for it.
  _Voice({required bool takesFocus}) {
    ready = takesFocus || !Platform.isAndroid
        ? Future<void>.value()
        : MusicPreviewPlayer._safe(
            () => player.setAudioContext(
              AudioContext(
                android: const AudioContextAndroid(
                  audioFocus: AndroidAudioFocus.none,
                ),
              ),
            ),
          );
  }

  final player = AudioPlayer();
  late final Future<void> ready;

  /// The clip it plays; null when idle.
  String? clipId;

  /// The file loaded into [player].
  String? path;

  /// Playhead of the last start or tick.
  Duration playhead = Duration.zero;

  /// Bumped by every start and pause.
  var gen = 0;

  /// A start is still under way.
  var busy = false;
}

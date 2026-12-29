import 'package:aveditor/models/project_music.dart';

/// "Lower while speaking": music gets quieter while a narration or a recording
/// sounds and comes back after it. The one curve that the preview and both
/// exports follow; times are on the timeline.
class VoiceDucking {
  const VoiceDucking._(this.spans);

  static const none = VoiceDucking._([]);

  /// What is left of the music's own volume under a voice (about -12 dB).
  static const level = 0.25;

  /// The music goes down just before the voice, to be low at its first word.
  static const fadeDown = Duration(milliseconds: 300);
  static const fadeUp = Duration(milliseconds: 600);

  /// Voices closer than this keep the music down in between, or it would
  /// swell between sentences. Longer than both fades, so that they never meet.
  static const joinGap = Duration(milliseconds: 1500);

  /// Stretches with a voice (start, end), in order, close ones joined.
  final List<(Duration, Duration)> spans;

  /// How [clip] is lowered by the voices among [tracks]; [none] when it is a
  /// voice itself or not set to be.
  factory VoiceDucking.forClip(ProjectMusic clip, List<ProjectMusic> tracks) {
    if (clip.isVoice || clip.duckUnderVoice != true) return none;
    final voices = tracks.where((m) => m.isVoice && m.volume > 0).toList()
      ..sort((a, b) => a.timelineStart.compareTo(b.timelineStart));
    final spans = <(Duration, Duration)>[];
    for (final voice in voices) {
      final start = voice.timelineStart;
      final end = voice.timelineEnd;
      if (spans.isEmpty || start - spans.last.$2 >= joinGap) {
        spans.add((start, end));
      } else if (end > spans.last.$2) {
        spans.last = (spans.last.$1, end);
      }
    }
    return VoiceDucking._(spans);
  }

  /// Share of the music's volume at [time]: 1 without a voice, [level] under
  /// one, straight lines between.
  double gainAt(Duration time) {
    for (final (start, end) in spans) {
      if (time < start - fadeDown || time > end + fadeUp) continue;
      final down =
          (time - start + fadeDown).inMicroseconds / fadeDown.inMicroseconds;
      final up = (end + fadeUp - time).inMicroseconds / fadeUp.inMicroseconds;
      final depth = (down < up ? down : up).clamp(0.0, 1.0);
      return 1 - (1 - level) * depth;
    }
    return 1;
  }

  /// Corners of the curve, for engines that draw lines between them.
  List<(Duration, double)> get points => [
    for (final (start, end) in spans) ...[
      (start - fadeDown, 1.0),
      (start, level),
      (end, level),
      (end + fadeUp, 1.0),
    ],
  ];
}

/// Before the first voice of a project: its music starts to be lowered, unless
/// that was turned off. With voices already there the levels were set by
/// ear, so nothing changes by itself.
void duckMusicForFirstVoice(List<ProjectMusic> tracks) {
  if (tracks.any((music) => music.isVoice)) return;
  for (final (i, music) in tracks.indexed) {
    if (music.duckUnderVoice == null) {
      tracks[i] = music.copyWith(duckUnderVoice: true);
    }
  }
}

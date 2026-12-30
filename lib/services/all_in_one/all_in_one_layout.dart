import 'package:aveditor/models/applied_transition.dart';
import 'package:aveditor/models/clip_segment.dart';
import 'package:aveditor/models/project_music.dart';
import 'package:aveditor/models/text_overlay.dart';
import 'package:aveditor/models/video_project.dart';
import 'package:aveditor/services/all_in_one/all_in_one_footage.dart';
import 'package:aveditor/services/all_in_one/all_in_one_plan.dart';
import 'package:aveditor/services/auto_caption_service.dart';
import 'package:aveditor/services/auto_cut/ai_cut_footage.dart';
import 'package:aveditor/services/auto_cut/auto_cut_plan.dart';
import 'package:aveditor/utils/caption_range.dart';
import 'package:aveditor/utils/timeline_math.dart';

/// One clip the AI got: a part of a clip on the timeline.
class SentClip {
  const SentClip({
    required this.from,
    required this.fromIndex,
    required this.isImage,
    required this.local,
    required this.range,
  });

  /// The clip on the timeline and its place there.
  final ClipSegment from;
  final int fromIndex;
  final bool isImage;

  /// Where this part starts in [from], on the timeline clock.
  final Duration local;

  /// In the sent video.
  final CaptionRange range;

  /// [start] and [end] are times in the sent video.
  ClipSegment part(Duration start, Duration end) => partOf(
    from,
    local + start - range.start,
    local + end - range.start,
    isImage: isImage,
  );
}

/// [pieces] of [project]'s timeline back to back, as the AI gets them.
List<SentClip> sentClips(VideoProject project, List<AiCutPiece> pieces) {
  final index = {for (final (i, s) in project.segments.indexed) s.id: i};
  final clips = <SentClip>[];
  var at = Duration.zero;
  for (final piece in pieces) {
    final i = index[piece.file.mediaId];
    if (i == null) continue;
    clips.add(
      SentClip(
        from: project.segments[i],
        fromIndex: i,
        isImage: piece.file.isImage,
        local: piece.start,
        range: CaptionRange(at, at + piece.length),
      ),
    );
    at += piece.length;
  }
  return clips;
}

/// A shot in the finished video.
class PlacedShot {
  const PlacedShot({
    required this.clip,
    required this.sent,
    required this.at,
    required this.segment,
    required this.newScene,
    required this.transition,
  });

  final SentClip clip;

  /// In the sent video.
  final CaptionRange sent;

  /// In the finished video.
  final Duration at;
  final ClipSegment segment;
  final bool newScene;

  /// [AllInOneShot.transition].
  final String? transition;

  Duration get end => at + segment.duration;
}

/// The finished cut: [shots] back to back, each a part of its [clips].
List<PlacedShot> placeShots(List<AllInOneShot> shots, List<SentClip> clips) {
  final placed = <PlacedShot>[];
  var at = Duration.zero;
  for (final shot in shots) {
    if (shot.clip < 0 || shot.clip >= clips.length) continue;
    final clip = clips[shot.clip];
    var start = _later(shot.start, clip.range.start);
    final end = _earlier(shot.end, clip.range.end);
    if (end - start < kAutoCutMinClip) {
      // Rounding on the way here; the clip may still have room for it.
      start = end - kAutoCutMinClip;
      if (start < clip.range.start) continue;
      if (placed.isNotEmpty && start < placed.last.sent.end) continue;
    }
    final segment = clip.part(start, end);
    placed.add(
      PlacedShot(
        clip: clip,
        sent: CaptionRange(start, end),
        at: at,
        segment: segment,
        newScene: placed.isNotEmpty && shot.newScene,
        transition: shot.transition,
      ),
    );
    at += segment.duration;
  }
  return placed;
}

/// [cues] of the sent video where they are heard in the finished one. What
/// was cut away is left out, also when only its first or last word is heard.
List<CaptionCue> placeSpeech(List<CaptionCue> cues, List<PlacedShot> shots) {
  final placed = <CaptionCue>[];
  for (final cue in cues) {
    CaptionCue? last;
    for (final shot in shots) {
      final from = _later(cue.start, shot.sent.start);
      final to = _earlier(cue.end, shot.sent.end);
      if (to <= from) continue;
      final start = shot.at + (from - shot.sent.start);
      final end = _earlier(shot.at + (to - shot.sent.start), shot.end);
      if (last != null && last.end == start) {
        last = CaptionCue(start: last.start, end: end, text: cue.text);
        placed.last = last;
        continue;
      }
      if ((to - from) * 2 < cue.end - cue.start) continue;
      last = CaptionCue(start: start, end: end, text: cue.text);
      placed.add(last);
    }
  }
  return placed;
}

/// Where [time] of the sent video is in the finished one; null = cut away.
Duration? placeMoment(Duration time, List<PlacedShot> shots) {
  for (final shot in shots) {
    if (time >= shot.sent.start && time < shot.sent.end) {
      return shot.at + (time - shot.sent.start);
    }
  }
  return null;
}

/// What is left of [start]–[end] of the sent video in the finished one, where
/// it is one piece: shots keep their order. Null = cut away.
CaptionRange? placeStretch(
  Duration start,
  Duration end,
  List<PlacedShot> shots,
) {
  final over = shots.where((s) => s.sent.start < end && s.sent.end > start);
  if (over.isEmpty) return null;
  final first = over.first;
  final last = over.last;
  return CaptionRange(
    first.at + _later(start - first.sent.start, Duration.zero),
    _earlier(last.at + (end - last.sent.start), last.end),
  );
}

/// How far a caption may slip behind its picture before it is left out.
const _maxLate = Duration(milliseconds: 2500);

/// Silence between two spoken captions, and around what people say.
const _breath = Duration(milliseconds: 200);

/// The AI's [captions] in the finished video of [total] length, never over
/// [talk] or each other. With [spoken], how long each one is read for, a
/// caption stays at least that long and the next waits for it. Those left
/// without room are dropped; none starts before [from]. The keys are indexes into [captions].
Map<int, CaptionRange> placeCaptions(
  List<CaptionCue> captions, {
  required List<PlacedShot> shots,
  required List<CaptionRange> talk,
  required Duration total,
  Duration from = Duration.zero,
  Duration Function(int index)? spoken,
}) {
  final wanted = <(int, Duration)>[
    for (final (i, caption) in captions.indexed)
      if (placeMoment(caption.start, shots) case final at?) (i, at),
  ]..sort((a, b) => a.$2.compareTo(b.$2));
  final busy = [...talk]..sort((a, b) => a.start.compareTo(b.start));
  final placed = <int, CaptionRange>{};
  var free = from;
  for (final (n, (i, at)) in wanted.indexed) {
    var start = _later(at, free);
    for (final voice in busy) {
      if (start + _breath > voice.start && start < voice.end + _breath) {
        start = voice.end + _breath;
      }
    }
    if (start - at > _maxLate) continue;
    final talkAfter = busy.where((v) => v.start >= start).firstOrNull;
    final limit = talkAfter == null
        ? total
        : _earlier(talkAfter.start - _breath, total);
    final speech = spoken?.call(i) ?? Duration.zero;
    if (start + speech > limit) continue;
    final wish = start + (captions[i].end - captions[i].start);
    // Gives way to the next one, but not while it is being read.
    final next = n + 1 < wanted.length ? wanted[n + 1].$2 : total;
    final end = _earlier(
      _later(
        start + speech,
        next > start + minOverlayDuration ? _earlier(wish, next) : wish,
      ),
      limit,
    );
    if (end - start < minOverlayDuration) continue;
    placed[i] = CaptionRange(start, end);
    free = spoken == null ? end : _later(end, start + speech + _breath);
  }
  return placed;
}

/// Moves what the user put on the timeline along with the new cut.
class TimelineMover {
  /// [project] is as it was before; [shots] are the finished cut and
  /// [tail] tells where the clips after them are now, by their place in the
  /// old timeline.
  TimelineMover(
    VideoProject project,
    List<PlacedShot> shots, {
    required Map<int, Duration> tail,
  }) {
    final starts = <Duration>[];
    var at = Duration.zero;
    for (final segment in project.segments) {
      starts.add(at);
      at += segment.duration;
    }
    for (final shot in shots) {
      _spans.add((
        old:
            starts[shot.clip.fromIndex] +
            shot.clip.local +
            (shot.sent.start - shot.clip.range.start),
        length: shot.segment.duration,
        at: shot.at,
      ));
    }
    for (final MapEntry(key: i, value: at) in tail.entries) {
      _spans.add((
        old: starts[i],
        length: project.segments[i].duration,
        at: at,
      ));
    }
  }

  final _spans = <({Duration old, Duration length, Duration at})>[];

  /// Where [start]–[end] of the old timeline is now; null when all of it was
  /// cut away.
  CaptionRange? move(Duration start, Duration end) {
    final over = _spans.where(
      (span) => span.old < end && span.old + span.length > start,
    );
    if (over.isEmpty) return null;
    final first = over.first;
    final last = over.last;
    return CaptionRange(
      first.at + _later(start - first.old, Duration.zero),
      last.at + _earlier(end - last.old, last.length),
    );
  }

  TextOverlay? overlay(TextOverlay overlay) {
    final range = move(overlay.start, overlay.end);
    if (range == null || range.length < minOverlayDuration) return null;
    return overlay.copyWith(start: range.start, end: range.end);
  }

  ProjectMusic? music(ProjectMusic music) {
    final range = move(music.timelineStart, music.timelineEnd);
    if (range == null) return null;
    final length = _earlier(range.length, music.clipDuration);
    if (length < minMusicClipDuration) return null;
    return music.copyWith(timelineStart: range.start, clipDuration: length);
  }
}

/// How loud the clips are next to a voice that is read over them, when there
/// is no music.
const _underNarration = 0.3;

/// The clips of the finished cut. The user's own transitions stay where the
/// same two clips still meet. Where the scene changes comes the one the AI
/// chose from [transitions]; without a choice they take turns. People are heard; what is around them gives way to [music] or to
/// a [narration]. A clip the user muted stays so.
List<ClipSegment> finishedSegments(
  List<PlacedShot> shots, {
  required List<CaptionCue> speech,
  required List<AppliedTransition> transitions,
  required bool music,
  required bool narration,
}) {
  var turn = 0;
  final out = <ClipSegment>[];
  for (final (i, shot) in shots.indexed) {
    final next = i + 1 < shots.length ? shots[i + 1] : null;
    final own = shot.segment.transition;
    final stillMeet =
        next != null && next.clip.fromIndex == shot.clip.fromIndex + 1;
    final transition = next == null
        ? null
        : own != null && stillMeet
        ? own
        : next.newScene && transitions.isNotEmpty
        ? transitions.where((t) => t.id == next.transition).firstOrNull ??
              transitions[turn++ % transitions.length]
        : null;
    final heard = speech.any((c) => c.start < shot.end && c.end > shot.at);
    final volume =
        shot.segment.volume *
        (heard
            ? 1
            : music
            ? 0
            : narration
            ? _underNarration
            : 1);
    out.add(
      transition == null
          ? shot.segment.copyWith(volume: volume, clearTransition: true)
          : shot.segment.copyWith(volume: volume, transition: transition),
    );
  }
  return out;
}

/// [track] under a video of [length], from the start again as often as it
/// takes.
List<ProjectMusic> loopMusic(
  ProjectMusic track,
  Duration length, {
  required Duration from,
  required double volume,
  required Duration fadeOut,
}) {
  final file = track.fileDuration;
  final out = <ProjectMusic>[];
  var at = Duration.zero;
  while (length - at >= minMusicClipDuration) {
    final offset = out.isEmpty ? from : Duration.zero;
    final left = length - at;
    final rest = file == null ? left : file - offset;
    if (rest < minMusicClipDuration) break;
    final last = rest >= left - minMusicClipDuration;
    out.add(
      track.copyWith(
        newId: out.isNotEmpty,
        timelineStart: at,
        sourceOffset: offset,
        clipDuration: _earlier(rest, left),
        volume: volume,
        fadeOut: last ? fadeOut : Duration.zero,
      ),
    );
    if (last) break;
    at += rest;
  }
  return out;
}

Duration _later(Duration a, Duration b) => a > b ? a : b;
Duration _earlier(Duration a, Duration b) => a < b ? a : b;

import 'dart:math' as math;

import 'package:aveditor/models/clip_segment.dart';
import 'package:aveditor/models/project_music.dart';
import 'package:aveditor/models/text_overlay.dart';
import 'package:aveditor/utils/clip_segment_ops.dart';

/// Less than this left of a text cut short with its picture: it goes too.
const kMinFollowedText = Duration(milliseconds: 500);

/// Texts and voices of a timeline.
typedef PictureCompanions = ({
  List<TextOverlay> overlays,
  List<ProjectMusic> tracks,
});

/// What a deleted clip takes with it, as the user is asked.
enum GoneKind { captions, captionsVoice, texts, textsVoice, voice }

/// The texts and voices of [before] that [after] no longer has; null when
/// there are none.
GoneKind? goneKind(PictureCompanions before, PictureCompanions after) {
  final left = {
    for (final o in after.overlays) o.id,
    for (final m in after.tracks) m.id,
  };
  final texts = before.overlays.where((o) => o.isText && !left.contains(o.id));
  final voice = before.tracks.any((m) => m.isVoice && !left.contains(m.id));
  if (texts.isEmpty) return voice ? GoneKind.voice : null;
  if (texts.every((o) => o.madeByAi)) {
    return voice ? GoneKind.captionsVoice : GoneKind.captions;
  }
  return voice ? GoneKind.textsVoice : GoneKind.texts;
}

/// [overlays] and the voices in [tracks] once the clips went from [before] to
/// [after] by a delete, a trim or a new order (packed timeline clock).
///
/// Each keeps to the picture it was placed on, and goes when that picture is
/// gone. A voice goes with the text it reads
/// ([ProjectMusic.narratedOverlayId]), or by its own start without one. Music
/// and the beat hits made for it stay put, but see [fitMusicToPicture]. With no clip left there is nothing
/// to follow: all stay.
PictureCompanions followPicture({
  required List<ClipSegment> before,
  required List<ClipSegment> after,
  required List<TextOverlay> overlays,
  required List<ProjectMusic> tracks,
}) {
  if (before.isEmpty || after.isEmpty) {
    return (overlays: overlays, tracks: tracks);
  }
  final move = _isReordered(before, after)
      ? _reorderMove(before, after)
      : _cutMove(before, after);
  final kept = <TextOverlay>[];
  for (final overlay in overlays) {
    if (overlay.isBeatHits) {
      kept.add(overlay);
      continue;
    }
    final span = move(overlay.start, overlay.end);
    if (span != null) {
      kept.add(overlay.copyWith(start: span.$1, end: span.$2));
    }
  }
  return (
    overlays: resolveOverlayLanes(kept, keepLanes: true),
    tracks: voicesFollowing(
      fitMusicToPicture(
        tracks,
        before: exportTimelineDuration(before),
        after: exportTimelineDuration(after),
      ),
      before: overlays,
      after: kept,
      move: (voice) => move(voice.timelineStart, voice.timelineEnd)?.$1,
    ),
  );
}

/// [tracks] once the picture went from length [before] to a shorter [after]:
/// music that ended with it or earlier does not run on over black, and still
/// fades away at the end. Music already longer than the picture was meant to be.
List<ProjectMusic> fitMusicToPicture(
  List<ProjectMusic> tracks, {
  required Duration before,
  required Duration after,
}) {
  if (after >= before) return tracks;
  bool isCut(ProjectMusic m) =>
      !m.isVoice && m.timelineEnd > after && m.timelineEnd <= before + _sameEnd;
  // The last piece of a repeated song has the fade.
  final fades = <String, Duration>{};
  for (final m in tracks) {
    if (!isCut(m) || m.fadeOut <= Duration.zero) continue;
    fades[m.fileName] = m.fadeOut;
  }
  final fitted = <ProjectMusic>[];
  for (final m in tracks) {
    var next = m;
    if (isCut(m)) {
      final left = after - m.timelineStart;
      if (left < minMusicClipDuration) continue;
      next = m.copyWith(clipDuration: left);
    }
    final fade = fades[m.fileName];
    final endsIt = (after - next.timelineEnd).abs() < minMusicClipDuration;
    if (!m.isVoice && fade != null && next.fadeOut <= Duration.zero && endsIt) {
      next = next.copyWith(fadeOut: fade);
    }
    fitted.add(next);
  }
  return fitted;
}

/// Ends this close are the same, one frame or so.
const _sameEnd = Duration(milliseconds: 50);

/// [tracks] with every voice moved along with the text it reads, which went
/// from [before] to [after]. [move] gives the new start of a voice without a
/// text; null drops it.
List<ProjectMusic> voicesFollowing(
  List<ProjectMusic> tracks, {
  required List<TextOverlay> before,
  required List<TextOverlay> after,
  required Duration? Function(ProjectMusic voice) move,
}) {
  final old = {for (final o in before) o.id: o.start};
  final now = {for (final o in after) o.id: o.start};
  Duration? startOf(ProjectMusic voice) {
    final was = old[voice.narratedOverlayId];
    if (was == null) return move(voice);
    final start = now[voice.narratedOverlayId];
    if (start == null) return null;
    final moved = voice.timelineStart + (start - was);
    return moved.isNegative ? Duration.zero : moved;
  }

  final kept = <ProjectMusic>[];
  for (final track in tracks) {
    if (!track.isVoice) {
      kept.add(track);
      continue;
    }
    final start = startOf(track);
    if (start != null) kept.add(track.copyWith(timelineStart: start));
  }
  // Each stays on its lane unless it now meets another there.
  final placed = <ProjectMusic>[];
  for (final track in [...kept]..sort((a, b) => a.lane.compareTo(b.lane))) {
    placed.add(assignMusicLane(placed, track, preferLowestLane: false));
  }
  final byId = {for (final track in placed) track.id: track};
  return compactMusicLanes([for (final track in kept) byId[track.id]!]);
}

/// New start and end, or null when it goes.
typedef _Move = (Duration, Duration)? Function(Duration start, Duration end);

bool _isReordered(List<ClipSegment> before, List<ClipSegment> after) {
  final left = {for (final s in after) s.id};
  final order = [
    for (final s in before)
      if (left.contains(s.id)) s.id,
  ];
  for (var i = 0; i < order.length; i++) {
    if (order[i] != after[i].id) return true;
  }
  return false;
}

/// Clips deleted or trimmed: both ends keep to their frame, or go to the
/// nearest one left.
_Move _cutMove(List<ClipSegment> before, List<ClipSegment> after) {
  final left = {for (final s in after) s.id: s};
  Duration at(Duration time, {required bool isEnd}) {
    var was = Duration.zero;
    var now = Duration.zero;
    for (final clip in before) {
      final next = left[clip.id];
      final wasEnd = was + clip.duration;
      if (time < wasEnd || (isEnd && time == wasEnd)) {
        if (next == null) return now;
        final into = time - was;
        if (next.start == clip.start && next.end == clip.end) return now + into;
        final media = into.inMicroseconds * clip.speed;
        final cut = (next.start - clip.start).inMicroseconds;
        final shown = ((media - cut) / next.speed).round();
        return now +
            Duration(
              microseconds: shown.clamp(0, next.duration.inMicroseconds),
            );
      }
      was = wasEnd;
      now += next?.duration ?? Duration.zero;
    }
    // Behind the last picture.
    return now + (time - was);
  }

  return (start, end) {
    final from = at(start, isEnd: false);
    final to = at(end, isEnd: true);
    final shortened = to - from < end - start;
    if (shortened && to - from < kMinFollowedText) return null;
    return (from, to);
  };
}

/// Clips in a new order: goes with the clip that shows most of it. One over
/// several whole clips (a title, a filter) belongs to none and stays.
_Move _reorderMove(List<ClipSegment> before, List<ClipSegment> after) {
  final starts = {
    for (var i = 0; i < after.length; i++)
      after[i].id: clipStartOnTimeline(after, i),
  };
  final total = exportTimelineDuration(before);
  return (start, end) {
    var at = Duration.zero;
    var whole = 0;
    var most = 0;
    var shift = Duration.zero;
    for (final clip in before) {
      final clipEnd = at + clip.duration;
      final int shared =
          math.min(end.inMicroseconds, clipEnd.inMicroseconds) -
          math.max(start.inMicroseconds, at.inMicroseconds);
      if (shared > 0 && shared == clip.duration.inMicroseconds) whole++;
      if (shared > most) {
        most = shared;
        shift = starts[clip.id]! - at;
      }
      at = clipEnd;
    }
    if (whole > 1) return (start, end);
    final from = start + shift;
    final to = end + shift;
    return (
      from.isNegative ? Duration.zero : from,
      // What ended with the video still does.
      end <= total && to > total ? total : to,
    );
  };
}

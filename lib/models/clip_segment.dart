import 'package:aveditor/models/applied_transition.dart';
import 'package:aveditor/models/audio_envelope.dart';
import 'package:aveditor/models/clip_frame.dart';
import 'package:uuid/uuid.dart';

/// Default crossfade length when a transition is applied at a cut.
const defaultTransitionDuration = Duration(milliseconds: 500);

/// Playback speeds offered for a video clip.
const kClipSpeeds = [0.5, 1.0, 1.5, 2.0, 3.0];

/// One timeline clip backed by a [mediaId] asset.
///
/// [start]/[end] are in/out times on that asset (hold length for images).
/// Playback / export / packing follow **list order**.
///
/// Two clocks: [start]/[end]/[sourceDuration] are the media file's own time;
/// [duration], fades and the transition are timeline time. They differ only
/// when [speed] is not 1 — convert with [sourceAt] and [localAt].
class ClipSegment {
  ClipSegment({
    String? id,
    this.mediaId,
    required this.start,
    required this.end,
    this.volume = 1.0,
    this.fadeIn = Duration.zero,
    this.fadeOut = Duration.zero,
    this.speed = 1.0,
    this.frame = ClipFrame.none,
    AppliedTransition? transition,
    // Legacy constructors / call sites.
    String? transitionId,
    Duration? transitionDuration,
  }) : assert(speed > 0),
       id = id ?? const Uuid().v4(),
       transition = _resolveTransition(
         transition: transition,
         transitionId: transitionId,
         transitionDuration: transitionDuration,
       );

  final String id;

  /// References [MediaAsset.id]. Null only on legacy in-memory segments
  /// before v1→v2 migration assigns an id.
  final String? mediaId;

  final Duration start;
  final Duration end;

  /// Source-video audio level for this segment (iMovie-style).
  final double volume;
  final Duration fadeIn;
  final Duration fadeOut;

  /// Playback speed: 2 plays the source twice as fast (half as long).
  final double speed;

  /// Crop and turn of the picture.
  final ClipFrame frame;

  /// Transition applied **after** this segment into the next one (or black pad
  /// when this is the last segment and the project has a picture/black seam).
  /// Null / none = hard cut.
  final AppliedTransition? transition;

  /// Legacy accessor — prefer [transition].
  String? get transitionId {
    final value = transition;
    if (value == null || value.isNone) return null;
    return value.id;
  }

  /// Legacy accessor — prefer [transition.duration].
  Duration get transitionDuration =>
      transition?.duration ?? defaultTransitionDuration;

  /// Length of media used, on the file's own clock.
  Duration get sourceDuration => end - start;

  /// Length on the timeline (whole milliseconds when [speed] is not 1).
  Duration get duration => _toTimeline(sourceDuration);

  /// Media time shown [local] into the clip on the timeline.
  Duration sourceAt(Duration local) {
    if (speed == 1) return start + local;
    return start +
        Duration(milliseconds: (local.inMicroseconds * speed / 1000).round());
  }

  /// Timeline offset into the clip at which [source] is shown.
  Duration localAt(Duration source) => _toTimeline(source - start);

  Duration _toTimeline(Duration media) {
    if (speed == 1) return media;
    return Duration(
      milliseconds: (media.inMicroseconds / speed / 1000).round(),
    );
  }

  bool get hasTransition {
    final value = transition;
    return value != null && !value.isNone;
  }

  AudioEnvelope get audioEnvelope =>
      AudioEnvelope(volume: volume, fadeIn: fadeIn, fadeOut: fadeOut);

  Duration get effectiveFadeIn => audioEnvelope.resolvedFades(duration).$1;
  Duration get effectiveFadeOut => audioEnvelope.resolvedFades(duration).$2;
  Duration get maxFadeIn => audioEnvelope.maxFadeIn(duration);
  Duration get maxFadeOut => audioEnvelope.maxFadeOut(duration);

  double volumeAt(Duration localOffset) =>
      audioEnvelope.volumeAt(localOffset, duration);

  Map<String, dynamic> toJson() {
    final applied = transition;
    return {
      'id': id,
      if (mediaId != null) 'mediaId': mediaId,
      'startMs': start.inMilliseconds,
      'endMs': end.inMilliseconds,
      'volume': volume,
      'fadeInMs': fadeIn.inMilliseconds,
      'fadeOutMs': fadeOut.inMilliseconds,
      if (speed != 1) 'speed': speed,
      if (!frame.isNone) 'frame': frame.toJson(),
      if (applied != null && !applied.isNone) 'transition': applied.toJson(),
      // Dual-write for older builds / tools still reading flat fields.
      if (applied != null && !applied.isNone) 'transitionId': applied.id,
      'transitionMs':
          (applied?.duration ?? defaultTransitionDuration).inMilliseconds,
    };
  }

  factory ClipSegment.fromJson(Map<String, dynamic> json) {
    AppliedTransition? applied;
    final nested = json['transition'];
    if (nested is Map) {
      applied = AppliedTransition.fromJson(Map<String, dynamic>.from(nested));
    } else {
      applied = AppliedTransition.fromLegacy(
        transitionId: json['transitionId'] as String?,
        transitionMs: json['transitionMs'] as int?,
      );
      if (applied.isNone) applied = null;
    }

    return ClipSegment(
      id: json['id'] as String,
      mediaId: json['mediaId'] as String?,
      start: Duration(milliseconds: json['startMs'] as int),
      end: Duration(milliseconds: json['endMs'] as int),
      volume: (json['volume'] as num?)?.toDouble() ?? 1.0,
      fadeIn: Duration(milliseconds: json['fadeInMs'] as int? ?? 0),
      fadeOut: Duration(milliseconds: json['fadeOutMs'] as int? ?? 0),
      speed: _speedFromJson(json['speed']),
      frame: ClipFrame.fromJson(json['frame']),
      transition: applied,
    );
  }

  /// Absent in projects saved before speed existed: normal speed.
  static double _speedFromJson(Object? raw) {
    if (raw is! num || raw <= 0) return 1;
    return raw.toDouble();
  }

  ClipSegment copyWith({
    String? id,
    String? mediaId,
    bool clearMediaId = false,
    Duration? start,
    Duration? end,
    double? volume,
    Duration? fadeIn,
    Duration? fadeOut,
    double? speed,
    ClipFrame? frame,
    AppliedTransition? transition,
    String? transitionId,
    Duration? transitionDuration,
    bool clearTransition = false,
  }) {
    AppliedTransition? next = transition;
    if (clearTransition) {
      next = null;
    } else if (transition == null &&
        (transitionId != null || transitionDuration != null)) {
      next = AppliedTransition(
        id: transitionId ?? this.transitionId ?? 'none',
        version: this.transition?.version ?? 1,
        duration: transitionDuration ?? this.transitionDuration,
        parameters: this.transition?.parameters ?? const {},
      );
      if (next.isNone) next = null;
    } else if (transition == null) {
      next = this.transition;
    }

    return ClipSegment(
      id: id ?? this.id,
      mediaId: clearMediaId ? null : (mediaId ?? this.mediaId),
      start: start ?? this.start,
      end: end ?? this.end,
      volume: volume ?? this.volume,
      fadeIn: fadeIn ?? this.fadeIn,
      fadeOut: fadeOut ?? this.fadeOut,
      speed: speed ?? this.speed,
      frame: frame ?? this.frame,
      transition: next,
    );
  }

  static AppliedTransition? _resolveTransition({
    AppliedTransition? transition,
    String? transitionId,
    Duration? transitionDuration,
  }) {
    if (transition != null) {
      return transition.isNone ? null : transition;
    }
    if (transitionId == null && transitionDuration == null) return null;
    final applied = AppliedTransition.fromLegacy(
      transitionId: transitionId,
      transitionMs: transitionDuration?.inMilliseconds,
    );
    return applied.isNone ? null : applied;
  }
}

import 'dart:math' as math;

import 'package:flutter/foundation.dart';

/// How the whole picture lies in the frame at one moment.
@immutable
class BeatPose {
  const BeatPose({
    required this.scale,
    required this.dx,
    required this.dy,
    required this.white,
  });

  static const still = BeatPose(scale: 1, dx: 0, dy: 0, white: 0);

  final double scale;

  /// Shift to the right and down, in frame widths and heights.
  final double dx;
  final double dy;

  /// White over the picture, 0–1.
  final double white;

  bool get isStill => scale == 1 && dx == 0 && dy == 0 && white == 0;

  /// What [hits] together do to the picture at [time]. The dashboard's preview
  /// does the same (server: lib/beat-hits.ts).
  static BeatPose at(Iterable<BeatHit> hits, Duration time) {
    var scale = 1.0;
    var dx = 0.0;
    var dy = 0.0;
    var white = 0.0;
    for (final hit in hits) {
      final pose = hit.motion._at((time - hit.at).inMicroseconds / 1000);
      if (pose == null) continue;
      scale *= 1 + (pose.scale - 1) * hit.strength;
      dx += pose.dx * hit.strength;
      dy += pose.dy * hit.strength;
      white = math.max(white, math.min(1, pose.white * hit.strength));
    }
    // Never further than the picture is closer, or an edge would show.
    scale = math.max(1, scale);
    final spare = (scale - 1) / 2;
    return BeatPose(
      scale: scale,
      dx: dx.clamp(-spare, spare),
      dy: dy.clamp(-spare, spare),
      white: white,
    );
  }
}

/// A movement of the whole picture, drawn by the server as poses over time:
/// new ones and changes need no app update.
@immutable
class BeatMotionShape {
  const BeatMotionShape._(this.kind, this._frames);

  final String kind;

  /// `ms, scale, dx, dy, white` each, in time order from 0, for strength 1;
  /// straight lines in between.
  final List<List<double>> _frames;

  /// The longest that still counts as one hit.
  static const _longestMs = 5000.0;

  Duration get length =>
      Duration(microseconds: (_frames.last.first * 1000).round());

  /// Null when anything is off, which drops only this movement.
  static BeatMotionShape? tryParse(Object? json) {
    if (json is! Map) return null;
    final kind = json['kind'];
    final rows = json['frames'];
    if (kind is! String || kind.isEmpty || rows is! List || rows.length < 2) {
      return null;
    }
    final frames = <List<double>>[];
    for (final row in rows) {
      if (row is! List || row.length != 5 || !row.every((v) => v is num)) {
        return null;
      }
      final frame = [for (final v in row) (v as num).toDouble()];
      final after = frames.isEmpty ? frame[0] == 0 : frame[0] > frames.last[0];
      if (!after || frame[1] < 1 || frame[4] < 0 || frame[4] > 1) return null;
      frames.add(frame);
    }
    if (frames.last.first > _longestMs) return null;
    return BeatMotionShape._(kind, frames);
  }

  Map<String, dynamic> toJson() => {'kind': kind, 'frames': _frames};

  BeatPose? _at(double ms) {
    if (ms < 0 || ms >= _frames.last.first) return null;
    var i = 1;
    while (_frames[i].first <= ms) {
      i++;
    }
    final [from, to] = [_frames[i - 1], _frames[i]];
    final share = (ms - from[0]) / (to[0] - from[0]);
    double value(int n) => from[n] + (to[n] - from[n]) * share;
    return BeatPose(
      scale: value(1),
      dx: value(2),
      dy: value(3),
      white: value(4),
    );
  }
}

/// Where a hand-made edit of the server has a hit.
@immutable
class BeatHitMark {
  const BeatHitMark({
    required this.at,
    required this.kind,
    required this.strength,
  });

  final Duration at;

  /// [BeatMotionShape.kind].
  final String kind;

  /// 1 = normal.
  final double strength;

  static const _strongest = 2.0;

  static BeatHitMark? _tryParse(Object? json) {
    if (json is! Map) return null;
    final atMs = json['atMs'];
    final kind = json['kind'];
    final strength = json['strength'];
    if (atMs is! num || atMs < 0 || kind is! String) return null;
    if (strength is! num || strength <= 0 || strength > _strongest) return null;
    return BeatHitMark(
      at: Duration(milliseconds: atMs.round()),
      kind: kind,
      strength: strength.toDouble(),
    );
  }

  static List<BeatHitMark> parseList(Object? json) => [
    if (json is List)
      for (final item in json) ?_tryParse(item),
  ];
}

/// One hit, at a moment of the finished video: music stays where it is when
/// clips are cut, so hits do too.
@immutable
class BeatHit {
  const BeatHit({
    required this.at,
    required this.motion,
    required this.strength,
  });

  final Duration at;
  final BeatMotionShape motion;
  final double strength;

  Duration get end => at + motion.length;

  /// For a saved project, with the movements themselves: it stays as it is
  /// when the server changes them.
  static Map<String, dynamic> listToJson(List<BeatHit> hits) => {
    'motions': [
      for (final motion in {for (final hit in hits) hit.motion})
        motion.toJson(),
    ],
    'marks': [
      for (final hit in hits)
        {
          'atMs': hit.at.inMilliseconds,
          'kind': hit.motion.kind,
          'strength': hit.strength,
        },
    ],
  };

  static List<BeatHit> listFromJson(Object? json) {
    if (json is! Map) return const [];
    final shapes = json['motions'];
    final motions = {
      if (shapes is List)
        for (final item in shapes)
          if (BeatMotionShape.tryParse(item) case final motion?)
            motion.kind: motion,
    };
    return [
      for (final mark in BeatHitMark.parseList(json['marks']))
        if (motions[mark.kind] case final motion?)
          BeatHit(at: mark.at, motion: motion, strength: mark.strength),
    ];
  }
}

/// Every pose of [hits] for the exporters, as `ms, scale, dx, dy, white` one
/// after another; they draw straight lines between them. Empty = no movement.
List<double> beatPoseTrack(List<BeatHit> hits) {
  const step = Duration(microseconds: 8333);
  final sorted = [...hits]..sort((a, b) => a.at.compareTo(b.at));
  final track = <double>[];
  void add(Duration time, BeatPose pose) => track.addAll([
    time.inMicroseconds / 1000,
    pose.scale,
    pose.dx,
    pose.dy,
    pose.white,
  ]);
  var i = 0;
  while (i < sorted.length) {
    final start = sorted[i].at;
    var end = start;
    // Hits that run into each other are one movement.
    while (i < sorted.length && sorted[i].at <= end) {
      if (sorted[i].end > end) end = sorted[i].end;
      i++;
    }
    add(start - const Duration(microseconds: 1), BeatPose.still);
    for (var time = start; time < end; time += step) {
      add(time, BeatPose.at(sorted, time));
    }
    add(end, BeatPose.still);
  }
  return track;
}

import 'dart:math' as math;

import 'package:aveditor/services/auto_cut/auto_cut_plan.dart';
import 'package:aveditor/services/video_frame_grab.dart';
import 'package:flutter/foundation.dart';
import 'package:image/image.dart' as img;

/// Reads small frames of a video on the phone and rates each moment: sharp,
/// well lit, steady camera, something moving. Nothing leaves the device.
class AutoCutAnalyzer {
  const AutoCutAnalyzer({VideoFrameGrab frames = const VideoFrameGrab()})
    : _frames = frames;

  final VideoFrameGrab _frames;

  /// Two frames this far apart show how the camera and the subject move.
  static const _pairGap = Duration(milliseconds: 120);
  static const _closest = Duration(milliseconds: 500);
  static const _frameSize = 96;

  /// Rates up to [maxSamples] moments between [start] and [end]. Empty when
  /// the phone cannot read the file's frames.
  Future<List<FootageSample>> analyze(
    String path, {
    required Duration start,
    required Duration end,
    required int maxSamples,
  }) async {
    final usable = end - start - _pairGap;
    if (usable <= Duration.zero) return const [];
    final count = math.min(
      maxSamples,
      math.max(1, usable.inMicroseconds ~/ _closest.inMicroseconds),
    );
    final times = [
      for (var i = 0; i < count; i++) start + usable * ((i + 0.5) / count),
    ];
    final frames = await _frames.nativeBatch(
      video: path,
      timesMs: [
        for (final t in times) ...[
          t.inMilliseconds,
          (t + _pairGap).inMilliseconds,
        ],
      ],
      maxWidth: _frameSize,
      maxHeight: _frameSize,
      quality: 80,
      exact: true,
    );
    if (frames == null) return const [];
    return compute(_rate, (
      times: [for (final t in times) t.inMicroseconds],
      frames: frames,
    ));
  }
}

/// Brightness of a small frame, 0–255.
@visibleForTesting
class LumaFrame {
  const LumaFrame(this.width, this.height, this.values);

  final int width;
  final int height;
  final Uint8List values;

  static LumaFrame? decode(Uint8List? jpeg) {
    if (jpeg == null) return null;
    final image = img.decodeJpg(jpeg);
    if (image == null || image.width < 24 || image.height < 24) return null;
    final values = Uint8List(image.width * image.height);
    var i = 0;
    for (final pixel in image) {
      values[i++] = pixel.luminance.round().clamp(0, 255);
    }
    return LumaFrame(image.width, image.height, values);
  }
}

List<FootageSample> _rate(({List<int> times, List<Uint8List?> frames}) input) {
  final pairs = <({int at, LumaFrame a, LumaFrame? b})>[];
  for (var i = 0; i < input.times.length; i++) {
    final a = LumaFrame.decode(input.frames[i * 2]);
    if (a == null) continue;
    pairs.add((
      at: input.times[i],
      a: a,
      b: LumaFrame.decode(input.frames[i * 2 + 1]),
    ));
  }
  return ratePairs(pairs);
}

@visibleForTesting
List<FootageSample> ratePairs(
  List<({int at, LumaFrame a, LumaFrame? b})> pairs,
) {
  final details = [for (final p in pairs) _detail(p.a)];
  final sharpest = details.fold(0.0, math.max);
  return [
    for (var i = 0; i < pairs.length; i++)
      () {
        final motion = _motion(pairs[i].a, pairs[i].b);
        return FootageSample(
          at: Duration(microseconds: pairs[i].at),
          sharpness: sharpest <= 0 ? 0 : details[i] / sharpest,
          exposure: _exposure(pairs[i].a),
          cameraMove: motion.camera,
          action: motion.action,
          sceneBreak: i > 0 && _isOtherScene(pairs[i - 1].a, pairs[i].a),
        );
      }(),
  ];
}

/// Mean strength of edges (Laplacian): drops with blur.
double _detail(LumaFrame f) {
  var sum = 0;
  for (var y = 1; y < f.height - 1; y++) {
    for (var x = 1; x < f.width - 1; x++) {
      final i = y * f.width + x;
      final v = f.values;
      sum += (4 * v[i] - v[i - 1] - v[i + 1] - v[i - f.width] - v[i + f.width])
          .abs();
    }
  }
  return sum / ((f.width - 2) * (f.height - 2));
}

/// Share of the picture that is neither black nor blown out.
double _exposure(LumaFrame f) {
  var good = 0;
  for (final v in f.values) {
    if (v > 24 && v < 245) good++;
  }
  return good / f.values.length;
}

/// Finds the shift that lines [b] up with [a] best: that shift is the camera,
/// what still differs is the subject.
({double camera, double action}) _motion(LumaFrame a, LumaFrame? b) {
  if (b == null || b.width != a.width || b.height != a.height) {
    return (camera: 0, action: 0);
  }
  const reach = 8;
  var best = double.infinity;
  var bestShift = 0.0;
  for (var dy = -reach; dy <= reach; dy++) {
    for (var dx = -reach; dx <= reach; dx++) {
      var sum = 0;
      var count = 0;
      for (var y = reach; y < a.height - reach; y += 2) {
        final row = y * a.width;
        final other = (y + dy) * a.width + dx;
        for (var x = reach; x < a.width - reach; x += 2) {
          sum += (a.values[row + x] - b.values[other + x]).abs();
          count++;
        }
      }
      final shift = math.sqrt(dx * dx + dy * dy);
      // Flat pictures match everywhere: prefer the smaller move.
      final cost = sum / count + shift * 0.05;
      if (cost >= best) continue;
      best = cost;
      bestShift = shift;
    }
  }
  return (
    camera: math.min(1, bestShift / reach),
    action: math.min(1, best / 24),
  );
}

/// A different scene has a clearly different spread of brightness.
bool _isOtherScene(LumaFrame a, LumaFrame b) {
  List<double> histogram(LumaFrame f) {
    final bins = List.filled(16, 0.0);
    for (final v in f.values) {
      bins[v >> 4] += 1 / f.values.length;
    }
    return bins;
  }

  final ha = histogram(a);
  final hb = histogram(b);
  var difference = 0.0;
  for (var i = 0; i < ha.length; i++) {
    difference += (ha[i] - hb[i]).abs();
  }
  return difference > 1.0;
}

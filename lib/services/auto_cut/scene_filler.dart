import 'dart:math' as math;

import 'package:aveditor/services/auto_cut/auto_cut_plan.dart';

/// A clip in its scene of a hand-made edit.
class FilledScene {
  const FilledScene({
    required this.scene,
    required this.clip,
    required this.speed,
  });

  /// Index of the scene in the edit; it starts over when there are more files
  /// than scenes.
  final int scene;
  final AutoCutClip clip;

  /// Under 1 when the file is shorter than its scene.
  final double speed;
}

/// Slower than this looks broken; the scene then shows another clip as well.
const _slowest = 0.5;

/// Puts [footage] into [scenes] (their lengths), which never change: they were
/// cut by hand to the music.
///
/// [picked] moments, chosen by the AI, come first and in their order.
/// Otherwise files stay in pick order, each is shown at least once (the edit
/// starts over for more files, up to [kAutoCutMaxLength]) and gives its best
/// parts. When nothing new is left, moments are shown again. [seed] 0 gives
/// the best parts, others a different selection.
List<FilledScene> fillScenes({
  required List<AutoCutFootage> footage,
  required List<Duration> scenes,
  int seed = 0,
  List<AutoCutClip> picked = const [],
}) {
  final files = [
    for (final file in footage)
      if (file.isImage || file.length >= kAutoCutMinClip) file,
  ];
  if (files.isEmpty || scenes.isEmpty) return const [];
  return _SceneFiller(files, seed).fill(scenes, picked);
}

class _Slot {
  const _Slot(this.scene, this.length);

  final int scene;

  /// In µs, like all numbers here.
  final int length;
}

class _SceneFiller {
  _SceneFiller(this.files, int seed)
    : random = math.Random(seed),
      noise = seed == 0 ? null : math.Random(seed);

  final List<AutoCutFootage> files;
  final math.Random random;
  final math.Random? noise;
  final filled = <FilledScene>[];

  /// Not yet shown again in this round.
  final _again = <AutoCutClip>[];

  List<FilledScene> fill(List<Duration> scenes, List<AutoCutClip> picked) {
    final slots = _slots(scenes, atLeast: picked.isEmpty ? files.length : 0);
    if (picked.isEmpty) {
      _fillInOrder(slots);
    } else {
      for (final (i, clip) in picked.take(slots.length).indexed) {
        final file = files.where((f) => f.mediaId == clip.mediaId).firstOrNull;
        if (file == null) continue;
        // Its middle: the moment itself, when the scene is shorter.
        final middle =
            (clip.start.inMicroseconds + clip.end.inMicroseconds) ~/ 2;
        final length = slots[i].length;
        final from = length > clip.length.inMicroseconds
            ? clip.start.inMicroseconds
            : middle - length ~/ 2;
        _put(slots[filled.length], file, from);
      }
      while (filled.length < slots.length) {
        if (!_putUnseen(slots[filled.length])) break;
      }
    }
    while (filled.length < slots.length) {
      _putAgain(slots[filled.length]);
    }
    return filled;
  }

  /// The scenes, over again until there are [atLeast], and those longer than
  /// any file can fill in equal parts.
  List<_Slot> _slots(List<Duration> scenes, {required int atLeast}) {
    final longest = files.any((file) => file.isImage)
        ? null
        : files.map((f) => f.length.inMicroseconds).reduce(math.max) / _slowest;
    final slots = <_Slot>[];
    var total = 0;
    for (var i = 0; i < math.max(scenes.length, atLeast); i++) {
      final length = scenes[i % scenes.length].inMicroseconds;
      total += length;
      if (i >= scenes.length && total > kAutoCutMaxLength.inMicroseconds) break;
      final parts = longest == null ? 1 : (length / longest).ceil();
      for (var part = 0; part < parts; part++) {
        slots.add(_Slot(i % scenes.length, length ~/ parts));
      }
    }
    return slots;
  }

  /// Every file in pick order, longer ones for several scenes, each file's
  /// parts in time order.
  void _fillInOrder(List<_Slot> slots) {
    final average =
        slots.fold(0, (sum, slot) => sum + slot.length) / slots.length;
    final counts = List.filled(files.length, 1);
    // More files than the longest video holds: every so-manieth.
    if (files.length > slots.length) {
      for (var i = 0; i < files.length; i++) {
        counts[i] =
            (i + 1) * slots.length ~/ files.length -
            i * slots.length ~/ files.length;
      }
    }
    for (
      var total = math.min(files.length, slots.length);
      total < slots.length;
      total++
    ) {
      var most = 0.0;
      var roomiest = -1;
      for (final (i, file) in files.indexed) {
        if (file.isImage) continue;
        final share = file.length.inMicroseconds / (counts[i] + 1);
        if (share >= average && share > most) {
          most = share;
          roomiest = i;
        }
      }
      if (roomiest < 0) break;
      counts[roomiest]++;
    }

    for (final (i, file) in files.indexed) {
      final first = filled.length;
      final end = file.end.inMicroseconds;
      var free = file.start.inMicroseconds;
      for (var part = 0; part < counts[i]; part++) {
        if (filled.length >= slots.length) return;
        final slot = slots[filled.length];
        if (file.isImage) {
          _put(slot, file, 0);
          break;
        }
        var rest = 0;
        for (var j = filled.length; j < first + counts[i]; j++) {
          if (j < slots.length) rest += slots[j].length;
        }
        if (part > 0 && end - free < slot.length) break;
        final spare = math.max(0, end - free - rest);
        final left = counts[i] - part;
        // Parts that touch would play on as one clip.
        final gap = part == 0 ? 0 : math.min(spare ~/ left, slot.length ~/ 4);
        final from = _best(
          file,
          slot.length,
          from: free + gap,
          to: free + math.min(spare, spare * 2 ~/ (left + 1)),
        );
        _put(slot, file, from);
        free = from + slot.length;
      }
    }
  }

  /// Best start in [file] between [from] and [to] for [length].
  int _best(
    AutoCutFootage file,
    int length, {
    required int from,
    required int to,
  }) {
    if (to <= from) return from;
    final step = math.max(100000, (to - from) ~/ 60);
    var best = from;
    var bestScore = double.negativeInfinity;
    for (var start = from; start <= to; start += step) {
      // Close calls go to the middle, which spreads the parts evenly.
      final score =
          _scoreOf(file, start, length) -
          0.1 * (start - (from + to) / 2).abs() / (to - from);
      if (score <= bestScore) continue;
      bestScore = score;
      best = start;
    }
    return best;
  }

  double _scoreOf(AutoCutFootage file, int start, int length) =>
      footageScore(file, start, start + length) +
      (noise == null ? 0 : noise!.nextDouble() * 0.4);

  /// The best part of all files not shown yet. False when there is none.
  bool _putUnseen(_Slot slot) {
    AutoCutFootage? bestFile;
    var best = 0;
    var bestScore = double.negativeInfinity;
    for (final file in files) {
      final shown = [
        for (final scene in filled)
          if (scene.clip.mediaId == file.mediaId) scene.clip,
      ];
      if (file.isImage) {
        // Good enough, but videos go first.
        if (shown.isEmpty && bestFile == null) bestFile = file;
        continue;
      }
      final last = file.end.inMicroseconds - slot.length;
      final step = math.max(200000, (last - file.start.inMicroseconds) ~/ 200);
      for (
        var start = file.start.inMicroseconds;
        start <= last;
        start += step
      ) {
        final seen = shown.any(
          (clip) =>
              start < clip.end.inMicroseconds &&
              clip.start.inMicroseconds < start + slot.length,
        );
        if (seen) continue;
        final score = _scoreOf(file, start, slot.length);
        if (score <= bestScore) continue;
        bestScore = score;
        bestFile = file;
        best = start;
      }
    }
    if (bestFile == null) return false;
    _put(slot, bestFile, best);
    return true;
  }

  /// A moment shown before, never the one just seen while there is another.
  void _putAgain(_Slot slot) {
    final last = filled.last.clip;
    int another() => _again.indexWhere((clip) {
      if (clip.mediaId != last.mediaId) return true;
      // Near the file's end, two moments can come out as the same one.
      final start = _startIn(_fileOf(clip), clip.start.inMicroseconds, slot);
      return start ~/ 1000 != last.start.inMilliseconds;
    });
    var other = another();
    if (other < 0) {
      _again
        ..clear()
        ..addAll({for (final scene in filled) scene.clip})
        ..shuffle(random);
      other = another();
    }
    final clip = _again.removeAt(math.max(0, other));
    _put(slot, _fileOf(clip), clip.start.inMicroseconds);
  }

  AutoCutFootage _fileOf(AutoCutClip clip) =>
      files.firstWhere((file) => file.mediaId == clip.mediaId);

  /// [from], or as much earlier as [slot] needs to end within [file].
  static int _startIn(AutoCutFootage file, int from, _Slot slot) {
    if (file.isImage) return 0;
    final first = file.start.inMicroseconds;
    final last = file.end.inMicroseconds;
    return from.clamp(first, last - math.min(slot.length, last - first));
  }

  /// [file] from [from] on in [slot], earlier when it would run out, and
  /// slower when all of it is too short.
  void _put(_Slot slot, AutoCutFootage file, int from) {
    final start = _startIn(file, from, slot);
    final length = file.isImage
        ? slot.length
        : math.min(slot.length, file.length.inMicroseconds);
    filled.add(
      FilledScene(
        scene: slot.scene,
        clip: AutoCutClip(
          mediaId: file.mediaId,
          start: Duration(milliseconds: start ~/ 1000),
          end: Duration(milliseconds: start ~/ 1000 + length ~/ 1000),
        ),
        speed: length == slot.length ? 1 : length / slot.length,
      ),
    );
  }
}

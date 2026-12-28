import 'dart:math' as math;

import 'package:aveditor/services/auto_cut/auto_cut_plan.dart';

/// A part of one picked file, as it lies in the video the AI gets.
class AiCutPiece {
  const AiCutPiece({
    required this.file,
    required this.start,
    required this.end,
  });

  final AutoCutFootage file;

  /// In the file.
  final Duration start;
  final Duration end;

  Duration get length => end - start;
}

/// Longest part taken from one place of a file that does not fit whole.
const _chunk = Duration(seconds: 10);

/// What the AI gets to see of [footage], in pick order and together at most
/// [limit] however much was picked. Everything, if it fits. Otherwise short
/// videos stay whole and the longer ones give parts from all over, so
/// neither the last file nor the end of a long one is left out.
/// A photo takes [photoLength].
List<AiCutPiece> aiCutPieces(
  List<AutoCutFootage> footage, {
  required Duration limit,
  required Duration photoLength,
}) {
  final photos = footage.where((file) => file.isImage).length;
  final videos = [
    for (final file in footage)
      if (!file.isImage) file.length.inMicroseconds,
  ];
  // Photos may take it all only when there is nothing else.
  final photoRoom = videos.isEmpty ? limit : limit ~/ 2;
  final shownPhotos = math.min(
    photos,
    photoRoom.inMicroseconds ~/ photoLength.inMicroseconds,
  );
  final perVideo = _evenShare(
    videos,
    (limit - photoLength * shownPhotos).inMicroseconds,
  );

  final pieces = <AiCutPiece>[];
  var photo = 0;
  for (final file in footage) {
    if (file.isImage) {
      // Too many photos: every so-manieth, over the whole selection.
      final taken = photo * shownPhotos ~/ photos;
      photo++;
      if (photo * shownPhotos ~/ photos == taken) continue;
      pieces.add(
        AiCutPiece(file: file, start: Duration.zero, end: photoLength),
      );
      continue;
    }
    final whole = file.length.inMicroseconds;
    final share = math.min(whole, perVideo);
    if (share <= 0) continue;
    if (share == whole) {
      pieces.add(AiCutPiece(file: file, start: file.start, end: file.end));
      continue;
    }
    final count = math.max(1, (share / _chunk.inMicroseconds).round());
    final length = share ~/ count;
    final stride = whole ~/ count;
    for (var i = 0; i < count; i++) {
      final start =
          file.start +
          Duration(microseconds: stride * i + (stride - length) ~/ 2);
      pieces.add(
        AiCutPiece(
          file: file,
          start: start,
          end: start + Duration(microseconds: length),
        ),
      );
    }
  }
  return pieces;
}

/// The most each of [lengths] may take so that together they fill [room]:
/// what the short ones leave over goes to the long ones.
int _evenShare(List<int> lengths, int room) {
  final sorted = [...lengths]..sort();
  var left = room;
  for (final (i, length) in sorted.indexed) {
    final share = left ~/ (sorted.length - i);
    if (length > share) return share;
    left -= length;
  }
  return sorted.isEmpty ? 0 : sorted.last;
}

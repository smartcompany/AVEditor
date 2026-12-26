import 'package:photo_manager/photo_manager.dart';

/// What [pickRecentClips] has to know about a video in the library.
class LibraryClip {
  const LibraryClip({
    required this.takenAt,
    required this.length,
    required this.subtype,
    required this.fileName,
  });

  LibraryClip.of(AssetEntity asset, {required this.fileName})
    : takenAt = asset.createDateTime,
      length = asset.videoDuration,
      subtype = asset.subtype;

  final DateTime takenAt;
  final Duration length;

  /// iOS `PHAssetMediaSubtype` bits.
  final int subtype;
  final String fileName;

  static const _screenRecording = 1 << 19;

  /// Names of screen recordings (older iOS sets no bit) and of videos this
  /// app saved.
  static const _notFilmed = ['RPReplay', 'ScreenRecording', 'aveditor_'];

  bool get filmed =>
      subtype & _screenRecording == 0 &&
      !_notFilmed.any(fileName.startsWith);
}

/// Fewer do not make a video worth showing.
const kSuggestMinClips = 3;
const kSuggestMaxClips = 5;

/// Shorter ones are slips of the finger, longer ones take long to look through.
const _shortest = Duration(seconds: 3);
const _longest = Duration(minutes: 3);

/// Clips of one outing or trip, not of half a year.
const _span = Duration(days: 7);

/// Indexes into [clips] (newest first) for a cut nobody asked for: the latest
/// filmed ones that are close together in time, oldest first.
/// Empty when there are not enough.
List<int> pickRecentClips(List<LibraryClip> clips) {
  final picked = <int>[];
  for (final (index, clip) in clips.indexed) {
    if (clip.length < _shortest || clip.length > _longest) continue;
    if (!clip.filmed) continue;
    if (picked.isNotEmpty &&
        clips[picked.first].takenAt.difference(clip.takenAt) > _span) {
      continue;
    }
    picked.add(index);
    if (picked.length == kSuggestMaxClips) break;
  }
  if (picked.length < kSuggestMinClips) return const [];
  return picked.reversed.toList();
}

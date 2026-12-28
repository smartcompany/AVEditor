import 'package:aveditor/models/export_quality_profile.dart';

/// One stretch of the timeline and the file it comes from.
typedef ExportBitrateSource = ({
  /// Time it takes on the timeline.
  Duration duration,

  /// Average bits per second of the file; null for photos.
  double? bitsPerSecond,
  int width,
  int height,
  double speed,
});

/// H.264 needs more bits than the HEVC phones record in, and editing decodes
/// and encodes once more.
const _sourceHeadroom = 1.25;

/// Bits per pixel and frame. At 1080p and 30 fps: 4 and 8 Mbit/s.
const _lowest = 0.0643;
const _highest = 0.1286;

/// Video bits per second to encode a [width]×[height] export with, so the
/// result is about as large as its sources instead of several times larger.
///
/// Null leaves it to the encoder's best quality.
int? exportVideoBitrate({
  required ExportQualityProfile quality,

  /// Frame rate of the export; null: the one [quality] writes.
  int? fps,
  required int width,
  required int height,
  required List<ExportBitrateSource> sources,
}) {
  if (quality == ExportQualityProfile.high) return null;
  final pixels = width * height;
  final frameRate = fps ?? quality.fps;
  // Text, stickers and transitions are drawn on top: never starve them, even
  // when the source is a very light file.
  final lowest = pixels * frameRate * _lowest;
  final highest = pixels * frameRate * _highest;

  var bits = 0.0;
  var seconds = 0.0;
  for (final source in sources) {
    final length = source.duration.inMilliseconds / 1000;
    if (length <= 0) continue;
    seconds += length;
    final rate = source.bitsPerSecond;
    final sourcePixels = source.width * source.height;
    if (rate == null || sourcePixels <= 0) {
      bits += lowest * length;
      continue;
    }
    // A shrunk picture needs fewer bits; an enlarged one no more than it had.
    final shrink = pixels < sourcePixels ? pixels / sourcePixels : 1.0;
    final wanted = rate * shrink * source.speed * _sourceHeadroom;
    bits += wanted.clamp(lowest, highest) * length;
  }
  if (seconds <= 0) return highest.round();
  return (bits / seconds).round();
}

/// Export quality presets (Settings → export quality), in the order shown.
///
/// Size, frame rate and bitrate are decided here and in
/// `utils/export_bitrate.dart`, then sent to the native encoders, so iOS and
/// Android follow the same rule.
enum ExportQualityProfile {
  /// 720p · 30 fps, small files.
  smaller(shortSideCap: 720, fps: 30),

  /// Default. 1080p · 30 fps, file size close to the source's.
  recommended(shortSideCap: 1080, fps: 30),

  /// 1080p · 60 fps at the encoder's best quality, always re-encodes.
  high(shortSideCap: 1080, fps: 60);

  const ExportQualityProfile({required this.shortSideCap, required this.fps});

  /// Longest allowed short side of the picture, in pixels. Smaller sources
  /// are never enlarged.
  final int shortSideCap;

  final int fps;

  /// Whether trim-only exports can skip re-encoding entirely.
  bool get allowsStreamCopy => this != high;

  bool get allowUpscale => false;

  /// "1080p · 30fps".
  String get spec => '${shortSideCap}p · ${fps}fps';
}

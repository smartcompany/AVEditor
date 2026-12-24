/// Short-form export targets (YouTube Shorts first).
enum ExportPreset { youtubeShorts, instagramReels, tiktok }

extension ExportPresetX on ExportPreset {
  int get width => 1080;

  int get height => 1920;

  double get aspectRatio => 9 / 16;

  /// Longest vertical or square video YouTube still counts as a Short
  /// (3 minutes since October 2024); longer ones become regular videos.
  Duration get maxDuration => const Duration(minutes: 3);

  /// What to keep a video to so it surely stays a Short.
  Duration get safeDuration => const Duration(minutes: 2, seconds: 59);
}

/// True when YouTube would post a video of [length] and frame [aspect]
/// (width / height) as a regular video although it looks like a Short:
/// vertical or square and longer than [ExportPresetX.maxDuration].
bool postsAsRegularYouTubeVideo({
  required ExportPreset preset,
  required Duration length,
  required double aspect,
}) => aspect <= 1 && length > preset.maxDuration;

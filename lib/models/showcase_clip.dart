/// One caption of the bundled clip, on the clip's own clock.
class ShowcaseCue {
  const ShowcaseCue(this.start, this.end, this.text);

  final Duration start;
  final Duration end;
  final String text;
}

/// The bundled travel clip that plays on the first-run home card, with
/// captions written ahead of time.
abstract final class ShowcaseClip {
  static const assetPath = 'assets/showcase/garni.mp4';

  /// A frame of it (3:4), while its first caption shows.
  static const stillPath = 'assets/showcase/garni_still.jpg';

  /// Portrait clip (width / height).
  static const frameAspect = 9 / 16;

  /// When each caption shows; texts come from the localised strings.
  /// Texts are the app's own AI scene captions for this clip (2026-12-20).
  static const _times = [
    (Duration.zero, Duration(seconds: 4)),
    (Duration(seconds: 4), Duration(seconds: 8)),
    (Duration(seconds: 8), Duration(seconds: 12)),
  ];

  static int get cueCount => _times.length;

  /// Pairs [texts] (one per slot, in order) with the caption times.
  static List<ShowcaseCue> cues(List<String> texts) => [
    for (var i = 0; i < _times.length && i < texts.length; i++)
      ShowcaseCue(_times[i].$1, _times[i].$2, texts[i]),
  ];

  /// Caption showing at [position], if any.
  static String? textAt(List<ShowcaseCue> cues, Duration position) {
    for (final cue in cues) {
      if (position >= cue.start && position < cue.end) return cue.text;
    }
    return null;
  }
}

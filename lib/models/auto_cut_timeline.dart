import 'package:aveditor/models/beat_hit.dart';
import 'package:aveditor/models/royalty_free_track.dart';

/// One place in an [AutoCutTimeline] that a part of the footage fills.
class AutoCutScene {
  const AutoCutScene({
    required this.length,
    this.transitionId,
    this.transitionLength,
  });

  final Duration length;

  /// Into the next scene; null = none.
  final String? transitionId;
  final Duration? transitionLength;
}

/// An effect over a stretch of an [AutoCutTimeline].
class AutoCutEffectSpan {
  const AutoCutEffectSpan({
    required this.effectId,
    required this.start,
    required this.end,
  });

  final String effectId;
  final Duration start;
  final Duration end;
}

/// An edit made by hand to one song, on the server's dashboard: where it cuts,
/// what joins the scenes, when effects come and go. Only the footage is the
/// user's.
class AutoCutTimeline {
  const AutoCutTimeline({
    required this.music,
    required this.musicStart,
    required this.scenes,
    required this.effects,
    required this.hits,
  });

  final RoyaltyFreeTrack music;

  /// Where in the song the video begins.
  final Duration musicStart;
  final List<AutoCutScene> scenes;
  final List<AutoCutEffectSpan> effects;
  final List<BeatHitMark> hits;

  Duration get length =>
      scenes.fold(Duration.zero, (sum, scene) => sum + scene.length);

  /// Null when anything is missing, so the theme falls back to its automatic
  /// cut.
  static AutoCutTimeline? tryParse(Object? json) {
    if (json is! Map) return null;
    final music = json['music'];
    final sceneList = json['scenes'];
    final effectList = json['effects'];
    if (music is! Map || sceneList is! List || effectList is! List) return null;
    final id = music['id'];
    final title = music['title'];
    final artist = music['artist'];
    final startMs = music['startMs'];
    if (id is! String ||
        id.isEmpty ||
        title is! String ||
        artist is! String ||
        startMs is! num ||
        startMs < 0) {
      return null;
    }
    final scenes = <AutoCutScene>[];
    for (final scene in sceneList) {
      if (scene is! Map) return null;
      final ms = scene['ms'];
      final transitionId = scene['transitionId'];
      final transitionMs = scene['transitionMs'];
      if (ms is! num || ms <= 0) return null;
      final joined = transitionId is String && transitionMs is num;
      scenes.add(
        AutoCutScene(
          length: _ms(ms),
          transitionId: joined ? transitionId : null,
          transitionLength: joined ? _ms(transitionMs) : null,
        ),
      );
    }
    if (scenes.isEmpty) return null;
    return AutoCutTimeline(
      music: RoyaltyFreeTrack(
        id: id,
        title: title,
        artist: artist,
        // Read from the file.
        duration: Duration.zero,
        previewUrl: '',
        downloadAllowed: true,
        source: catalogSourceFrom(null, id),
      ),
      musicStart: _ms(startMs),
      scenes: scenes,
      effects: [
        for (final span in effectList)
          if (span case {
            'effectId': final String effectId,
            'startMs': final num from,
            'endMs': final num to,
          } when to > from)
            AutoCutEffectSpan(
              effectId: effectId,
              start: _ms(from),
              end: _ms(to),
            ),
      ],
      hits: BeatHitMark.parseList(json['hits']),
    );
  }

  static Duration _ms(num value) => Duration(milliseconds: value.round());
}

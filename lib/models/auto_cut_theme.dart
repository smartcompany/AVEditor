import 'package:aveditor/models/auto_cut_timeline.dart';
import 'package:aveditor/models/video_effect.dart';
import 'package:flutter/painting.dart';

/// Look of an auto cut, from the server: how long clips stay, which
/// transitions join them and which catalog music goes with it.
class AutoCutTheme {
  const AutoCutTheme({
    required this.id,
    required this.titles,
    required this.emoji,
    required this.colors,
    required this.musicGenre,
    required this.clipLength,
    required this.transitionIds,
    required this.transitionLength,
    required this.transitionEvery,
    required this.repeatTo,
    required this.lookId,
    required this.effectId,
    required this.timeline,
  });

  final String id;

  /// Name per language code.
  final Map<String, String> titles;
  final String emoji;

  /// Tile gradient.
  final List<Color> colors;

  /// Genre query of the music catalog (see `CatalogGenre.query`).
  final String musicGenre;

  /// Wanted time on screen per clip; snapped to whole beats of the music.
  final Duration clipLength;

  final List<String> transitionIds;
  final Duration transitionLength;

  /// Every Nth cut gets a transition, the others are hard cuts.
  final int transitionEvery;

  /// Short footage is shown again until the video is this long; null = never.
  final Duration? repeatTo;

  /// Colour grade and effect that come with the theme, from the same server
  /// list; null = none.
  final String? lookId;
  final String? effectId;

  /// Edit made by hand. With it, music, clip length, transitions, repeating
  /// and effect above are not used.
  final AutoCutTimeline? timeline;

  /// Null when the server has a name in neither [languageCode] nor English.
  String? title(String languageCode) => titles[languageCode] ?? titles['en'];

  /// Null when anything is missing or out of range, so one bad entry (or one
  /// made for a newer app) only drops that theme.
  static AutoCutTheme? tryParse(Object? json) {
    if (json is! Map) return null;
    final id = json['id'];
    final emoji = json['emoji'];
    final musicGenre = json['musicGenre'];
    final clipMs = json['clipMs'];
    final transitionMs = json['transitionMs'];
    final transitionEvery = json['transitionEvery'];
    final repeatToMs = json['repeatToMs'];
    final lookId = json['lookId'];
    final effectId = json['effectId'];
    final titles = json['titles'];
    final transitionIds = json['transitionIds'];
    final colors = parseHexColors(json['colors'], atLeast: 2);
    if (id is! String ||
        id.isEmpty ||
        emoji is! String ||
        musicGenre is! String ||
        musicGenre.isEmpty ||
        clipMs is! num ||
        clipMs < 1000 ||
        transitionMs is! num ||
        transitionMs <= 0 ||
        transitionEvery is! int ||
        transitionEvery < 1 ||
        repeatToMs is! num? ||
        lookId is! String? ||
        effectId is! String? ||
        titles is! Map ||
        transitionIds is! List ||
        colors == null) {
      return null;
    }
    return AutoCutTheme(
      id: id,
      titles: parseTitles(titles),
      emoji: emoji,
      colors: colors,
      musicGenre: musicGenre,
      clipLength: Duration(milliseconds: clipMs.round()),
      transitionIds: transitionIds.whereType<String>().toList(),
      transitionLength: Duration(milliseconds: transitionMs.round()),
      transitionEvery: transitionEvery,
      repeatTo: repeatToMs == null
          ? null
          : Duration(milliseconds: repeatToMs.round()),
      lookId: lookId,
      effectId: effectId,
      timeline: AutoCutTimeline.tryParse(json['timeline']),
    );
  }
}

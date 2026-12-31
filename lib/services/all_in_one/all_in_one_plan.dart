import 'dart:ui';

import 'package:aveditor/models/auto_cut_theme.dart';
import 'package:aveditor/models/text_entrance_animation.dart';
import 'package:aveditor/models/video_effect.dart';
import 'package:aveditor/services/auto_caption_service.dart';
import 'package:aveditor/widgets/overlay_fonts.dart';

/// A part of one sent clip that stays.
class AllInOneShot {
  const AllInOneShot({
    required this.clip,
    required this.start,
    required this.end,
    required this.newScene,
    this.transition,
  });

  /// Index into the sent clips.
  final int clip;

  /// In the sent video.
  final Duration start;
  final Duration end;

  /// Another place or moment begins here.
  final bool newScene;

  /// Transition that leads into it, one of the theme's; null = any of them.
  final String? transition;
}

/// A sound or movement as a word on the picture.
class SoundWord {
  const SoundWord({
    required this.text,
    required this.at,
    required this.onLeft,
    this.look,
  });

  final String text;

  /// In the sent video.
  final Duration at;
  final bool onLeft;

  /// Null: like all others ([AllInOnePlan.soundPackId]).
  final SoundWordLook? look;
}

/// How one sound word looks and moves, by what it feels like.
class SoundWordLook {
  const SoundWordLook({
    required this.packId,
    required this.fontId,
    required this.animationId,
    required this.animation,
    required this.size,
    required this.y,
    required this.tilt,
  });

  final String packId;

  /// Null = the default font.
  final String? fontId;

  /// [TextEntranceIds], and how long it takes.
  final String animationId;
  final Duration animation;

  /// 1 = normal.
  final double size;

  /// Middle of it, -1 (top) to 1 (bottom).
  final double y;

  /// Radians, leaning towards its side.
  final double tilt;

  /// Null when this app can not draw it.
  static SoundWordLook? tryParse(Object? json) => switch (json) {
    {
      'pack': final String pack,
      'animation': final String animation,
      'animationMs': final num ms,
      'size': final num size,
      'y': final num y,
      'tilt': final num tilt,
    }
        when TextEntranceIds.isKnown(animation) && ms > 0 && size > 0 =>
      SoundWordLook(
        packId: pack,
        fontId: _font(json['font']),
        animationId: animation,
        animation: Duration(milliseconds: ms.round()),
        size: size.toDouble(),
        y: y.toDouble(),
        tilt: tilt.toDouble(),
      ),
    _ => null,
  };
}

/// One this app has, else null.
String? _font(Object? id) =>
    OverlayFonts.all.any((f) => f.id == id) ? id as String : null;

/// A moving effect over a stretch of the sent video.
class PlannedEffect {
  const PlannedEffect({
    required this.effectId,
    required this.start,
    required this.end,
  });

  final String effectId;
  final Duration start;
  final Duration end;
}

/// A movement of the whole picture ([BeatMotionShape.kind]) at a moment of the
/// sent video.
class PlannedHit {
  const PlannedHit({
    required this.kind,
    required this.at,
    required this.strength,
  });

  final String kind;
  final Duration at;

  /// 1 = normal.
  final double strength;
}

/// Words on a background after the last shot.
class PlannedClosing {
  const PlannedClosing({
    required this.text,
    required this.backgroundId,
    required this.transitionId,
    this.color,
  });

  final String text;

  /// In the catalog of backgrounds.
  final String backgroundId;

  /// Leads into it from the last shot.
  final String? transitionId;

  /// Of the text, where white would not show.
  final Color? color;
}

/// What the AI makes of the sent video; all times are that video's.
class AllInOnePlan {
  const AllInOnePlan({
    required this.theme,
    required this.title,
    required this.titlePackId,
    required this.soundPackId,
    required this.fontId,
    required this.shots,
    required this.captions,
    required this.soundWords,
    required this.effects,
    required this.hits,
    required this.closing,
    required this.narrationToken,
  });

  final AutoCutTheme theme;

  /// Null = none.
  final String? title;

  /// Text templates; null = plain.
  final String? titlePackId;
  final String? soundPackId;

  /// Font of the texts ([OverlayFonts]); null = the default one.
  final String? fontId;
  final List<AllInOneShot> shots;
  final List<CaptionCue> captions;
  final List<SoundWord> soundWords;
  final List<PlannedEffect> effects;
  final List<PlannedHit> hits;

  /// Null = none.
  final PlannedClosing? closing;

  /// Pays for the voice of [captions] and [closing].
  final String? narrationToken;

  /// Null when [json] has no shot, or a theme that is not one of [themes].
  static AllInOnePlan? tryParse(
    Map<String, dynamic> json, {
    required List<AutoCutTheme> themes,
  }) {
    final theme = themes.where((t) => t.id == json['theme']).firstOrNull;
    final shots = [
      for (final shot in _list(json['shots']))
        if (shot case {
          'clip': final int clip,
          'start': final num start,
          'end': final num end,
        } when end > start)
          AllInOneShot(
            clip: clip,
            start: _seconds(start),
            end: _seconds(end),
            newScene: shot['newScene'] == true,
            transition: _text(shot['transition']),
          ),
    ];
    if (theme == null || shots.isEmpty) return null;
    final closing = json['closing'];
    return AllInOnePlan(
      theme: theme,
      title: _text(json['title']),
      titlePackId: _text(json['titlePack']),
      soundPackId: _text(json['soundPack']),
      fontId: _font(json['font']),
      shots: shots,
      captions: [
        for (final caption in _list(json['captions']))
          if (caption case {
            'start': final num start,
            'end': final num end,
          } when end > start)
            if (_text(caption['text']) case final text?)
              CaptionCue(
                start: _seconds(start),
                end: _seconds(end),
                text: text,
              ),
      ],
      soundWords: [
        for (final word in _list(json['soundWords']))
          if (word case {'at': final num at})
            if (_text(word['text']) case final text?)
              SoundWord(
                text: text,
                at: _seconds(at),
                onLeft: word['side'] == 'left',
                look: SoundWordLook.tryParse(word['look']),
              ),
      ],
      effects: [
        for (final effect in _list(json['effects']))
          if (effect case {
            'effect': final String id,
            'start': final num start,
            'end': final num end,
          } when end > start)
            PlannedEffect(
              effectId: id,
              start: _seconds(start),
              end: _seconds(end),
            ),
      ],
      hits: [
        for (final hit in _list(json['hits']))
          if (hit case {
            'kind': final String kind,
            'at': final num at,
            'strength': final num strength,
          } when strength > 0)
            PlannedHit(
              kind: kind,
              at: _seconds(at),
              strength: strength.toDouble(),
            ),
      ],
      closing: switch (closing) {
        {'background': final String background} => switch (_text(
          closing['text'],
        )) {
          final text? => PlannedClosing(
            text: text,
            backgroundId: background,
            transitionId: _text(closing['transition']),
            color: parseHexColors([closing['color']], atLeast: 1)?.first,
          ),
          null => null,
        },
        _ => null,
      },
      narrationToken: _text(json['narrationToken']),
    );
  }

  static Iterable<Map<dynamic, dynamic>> _list(Object? raw) =>
      raw is List ? raw.whereType<Map<dynamic, dynamic>>() : const [];

  static Duration _seconds(num value) =>
      Duration(milliseconds: (value * 1000).round());

  static String? _text(Object? raw) {
    if (raw is! String) return null;
    final text = raw.trim();
    return text.isEmpty ? null : text;
  }
}

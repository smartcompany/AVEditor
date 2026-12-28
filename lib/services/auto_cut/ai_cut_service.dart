import 'dart:ui';

import 'package:aveditor/models/auto_cut_theme.dart';
import 'package:aveditor/models/clip_segment.dart';
import 'package:aveditor/models/video_project.dart';
import 'package:aveditor/services/auto_caption_service.dart';
import 'package:aveditor/services/auto_cut/ai_cut_footage.dart';
import 'package:aveditor/services/auto_cut/auto_cut_plan.dart';
import 'package:aveditor/services/scene_clip_service.dart';
import 'package:aveditor/widgets/overlay_fonts.dart';
import 'package:http/http.dart' as http;

/// Where on the picture a text covers nothing that matters.
enum AiTextPlace { top, center, bottom }

/// One moment the AI picked.
class AiCutShot {
  const AiCutShot({
    required this.clip,
    required this.text,
    required this.textAt,
  });

  final AutoCutClip clip;

  /// Null = none.
  final String? text;
  final AiTextPlace textAt;
}

/// The video the AI has in mind for the picked files.
class AiCutPlan {
  const AiCutPlan({
    required this.theme,
    required this.title,
    required this.titleAt,
    required this.titlePackId,
    required this.fontId,
    required this.shots,
  });

  final AutoCutTheme theme;

  /// Null = none.
  final String? title;
  final AiTextPlace titleAt;

  /// Text template that goes with the theme; null = plain.
  final String? titlePackId;

  /// Font of all texts ([OverlayFonts]); null = the default one.
  final String? fontId;
  final List<AiCutShot> shots;

  /// Null when [json] has no usable shot of [pieces], or a theme that is not
  /// one of [themes].
  static AiCutPlan? tryParse(
    Map<String, dynamic> json, {
    required List<AiCutPiece> pieces,
    required List<AutoCutTheme> themes,
  }) {
    final theme = themes.where((t) => t.id == json['theme']).firstOrNull;
    final list = json['shots'];
    if (theme == null || list is! List) return null;
    final offsets = <Duration>[];
    var at = Duration.zero;
    for (final piece in pieces) {
      offsets.add(at);
      at += piece.length;
    }
    final shots = <AiCutShot>[];
    for (final shot in list) {
      if (shot is! Map) continue;
      final index = shot['clip'];
      final from = shot['start'];
      final to = shot['end'];
      if (index is! int || index < 0 || index >= pieces.length) continue;
      if (from is! num || to is! num) continue;
      final piece = pieces[index];
      final still = piece.file.isImage;
      var start = still
          ? Duration.zero
          : piece.start + _seconds(from) - offsets[index];
      var end = still
          ? _seconds(to) - _seconds(from)
          : piece.start + _seconds(to) - offsets[index];
      if (start < piece.start) start = piece.start;
      if (end > piece.end) end = piece.end;
      if (end - start < kAutoCutMinClip) {
        // Rounding on the way here; the piece may still have room for it.
        start = end - kAutoCutMinClip;
        if (start < piece.start) continue;
      }
      shots.add(
        AiCutShot(
          clip: AutoCutClip(
            mediaId: piece.file.mediaId,
            start: start,
            end: end,
          ),
          text: _line(shot['text']),
          textAt: shot['textAt'] == AiTextPlace.top.name
              ? AiTextPlace.top
              : AiTextPlace.bottom,
        ),
      );
    }
    if (shots.isEmpty) return null;
    final pack = json['titlePack'];
    final font = json['font'];
    return AiCutPlan(
      theme: theme,
      title: _line(json['title']),
      titleAt:
          AiTextPlace.values.asNameMap()[json['titleAt']] ?? AiTextPlace.center,
      titlePackId: pack is String ? pack : null,
      fontId: font is String && OverlayFonts.all.any((f) => f.id == font)
          ? font
          : null,
      shots: shots,
    );
  }

  static Duration _seconds(num value) =>
      Duration(microseconds: (value * 1e6).round());

  static String? _line(Object? raw) {
    if (raw is! String) return null;
    final line = raw.trim();
    return line.isEmpty ? null : line;
  }
}

/// Asks the server's AI how to cut the picked files. It gets one tiny silent
/// video of them, never more than [SceneClipService.maxDuration].
class AiCutService {
  http.Client? _client;
  bool _cancelled = false;

  /// Stops a running [plan]; its result is not wanted any more.
  void cancel() {
    _cancelled = true;
    _client?.close();
  }

  void _checkCancel() {
    if (_cancelled) throw const AutoCaptionCancelled();
  }

  /// [project] is only read, for its files. [previous] is the version the
  /// user wants another one instead of. [locale] is the language to write
  /// in. Throws [AutoCaptionException] or [AutoCaptionCancelled].
  Future<AiCutPlan> plan(
    VideoProject project,
    List<AutoCutFootage> footage, {
    required List<AutoCutTheme> themes,
    required Locale locale,
    required String paidWith,
    required AiCutPlan? previous,
  }) async {
    _cancelled = false;
    const spacing = SceneClipService.frameSpacing;
    final pieces = aiCutPieces(
      footage,
      limit: SceneClipService.maxDuration,
      // One picture each.
      photoLength: spacing,
    );
    final clip = await SceneClipService.instance.build(
      _joined(project, pieces),
      cancelled: () => _cancelled,
    );
    _checkCancel();
    if (clip == null) throw const AutoCaptionException('scene_unreadable');

    final client = AutoCaptionService.newClient();
    _client = client;
    try {
      final data = await AutoCaptionService.instance.postMedia(
        client,
        'auto-cut',
        clip.bytes,
        query: {
          'lang': locale.languageCode,
          'clips': [
            for (final piece in pieces)
              '${piece.file.isImage ? 'p' : 'v'}'
                  '${_inSeconds(piece.length, 3)}',
          ].join(','),
          'themes': themes.map((theme) => theme.id).join(','),
          if (previous != null) ...{
            'previous_theme': previous.theme.id,
            'previous_title': ?previous.title,
          },
        },
        headers: {
          'Content-Type': 'video/mp4',
          'x-video-seconds': _inSeconds(clip.duration, 2),
          'x-frame-seconds': '${spacing.inSeconds}',
          'x-pay': paidWith,
        },
      );
      _checkCancel();
      final plan = AiCutPlan.tryParse(data, pieces: pieces, themes: themes);
      if (plan == null) throw const AutoCaptionException('transcribe_failed');
      return plan;
    } on AutoCaptionException {
      // [cancel] closes the client under a running request.
      _checkCancel();
      rethrow;
    } finally {
      _client = null;
      client.close();
    }
  }

  static String _inSeconds(Duration value, int digits) =>
      (value.inMicroseconds / 1e6).toStringAsFixed(digits);

  static VideoProject _joined(VideoProject project, List<AiCutPiece> pieces) =>
      VideoProject(
        id: project.id,
        sourcePath: project.sourcePath,
        duration: pieces.fold(Duration.zero, (sum, p) => sum + p.length),
        mediaAssets: project.mediaAssets,
        segments: [
          for (final piece in pieces)
            ClipSegment(
              mediaId: piece.file.mediaId,
              start: piece.start,
              end: piece.end,
            ),
        ],
      );
}

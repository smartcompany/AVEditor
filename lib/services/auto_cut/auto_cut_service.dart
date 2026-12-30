import 'dart:io';

import 'package:aveditor/models/applied_transition.dart';
import 'package:aveditor/models/auto_cut_theme.dart';
import 'package:aveditor/models/auto_cut_timeline.dart';
import 'package:aveditor/models/beat_hit.dart';
import 'package:aveditor/models/clip_segment.dart';
import 'package:aveditor/models/project_music.dart';
import 'package:aveditor/models/royalty_free_track.dart';
import 'package:aveditor/models/text_overlay.dart';
import 'package:aveditor/models/text_template_pack.dart';
import 'package:aveditor/models/video_effect.dart';
import 'package:aveditor/models/video_project.dart';
import 'package:aveditor/services/audio_waveform_service.dart';
import 'package:aveditor/services/auto_cut/ai_cut_service.dart';
import 'package:aveditor/services/auto_cut/ai_cut_texts.dart';
import 'package:aveditor/services/auto_cut/auto_cut_analyzer.dart';
import 'package:aveditor/services/auto_cut/auto_cut_plan.dart';
import 'package:aveditor/services/auto_cut/auto_cut_theme_service.dart';
import 'package:aveditor/services/auto_cut/beat_grid.dart';
import 'package:aveditor/services/auto_cut/scene_filler.dart';
import 'package:aveditor/services/media_pick_batch.dart';
import 'package:aveditor/services/music_storage_service.dart';
import 'package:aveditor/services/native_video_engine.dart';
import 'package:aveditor/services/project_storage_service.dart';
import 'package:aveditor/services/text_template_pack_service.dart';
import 'package:aveditor/services/transition_catalog_service.dart';
import 'package:aveditor/services/video_frame_grab.dart';
import 'package:aveditor/utils/clip_segment_ops.dart';
import 'package:aveditor/widgets/overlay_fonts.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/painting.dart';

/// An effect and when it shows.
typedef AutoCutEffect = ({VideoEffect effect, Duration start, Duration end});

/// The timeline one theme makes of the picked files. The project itself is
/// left alone, so several of these can be tried on it.
class AutoCut {
  const AutoCut({
    required this.themeId,
    required this.seed,
    required this.segments,
    required this.music,
    required this.look,
    required this.effects,
    this.hits = const [],
    this.texts = const [],
    this.aiPlan,
  });

  /// [themeId] of the cut the AI made: its tile stands next to the themes.
  static const aiId = 'ai_pick';

  /// Tile this cut belongs to: a theme's id or [aiId].
  final String themeId;

  /// 0 = best-scoring parts; each "make again" uses the next one.
  final int seed;
  final List<ClipSegment> segments;

  /// Null when no music could be fetched (offline): the clips keep their own
  /// sound and the cuts follow no beat.
  final ProjectMusic? music;

  final VideoLook? look;
  final List<AutoCutEffect> effects;
  final List<BeatHit> hits;

  /// Title and lines on the video; only the AI writes any.
  final List<TextOverlay> texts;

  /// What the AI answered, when it made this cut.
  final AiCutPlan? aiPlan;

  Duration get length => exportTimelineDuration(segments);

  /// Puts this cut on [project]'s timeline in place of what is there.
  void applyTo(VideoProject project) {
    project.segments
      ..clear()
      ..addAll(segments.map((segment) => segment.copyWith()));
    project.look = look;
    project.overlays
      ..clear()
      ..addAll([
        ...placeOnNewOverlayLanes(const [], [
          for (final (:effect, :start, :end) in effects)
            effectOverlay(effect, start: start, end: end),
          if (hits.isNotEmpty) beatHitsOverlay(hits, length),
          for (final text in texts) text.duplicate(),
        ]),
      ]);
    project.musicTracks
      ..clear()
      ..addAll([?music?.copyWith()]);
    project.duration = length;
    project.touch();
  }
}

/// A new project with the first theme on it, and what is needed to try the
/// other [themes] without reading the files again.
class AutoCutResult {
  const AutoCutResult({
    required this.projectId,
    required this.themes,
    required this.footage,
    required this.first,
    required this.lengths,
    required this.pictures,
  });

  final String projectId;
  final List<AutoCutTheme> themes;
  final List<AutoCutFootage> footage;
  final AutoCut first;

  /// About how long each theme's video gets, by theme id. The music's beat
  /// moves it a little once the cut is made.
  final Map<String, Duration> lengths;

  /// A moment of the picked files to show each theme on, by theme id. A theme
  /// is missing when its file gave no picture.
  final Map<String, ImageProvider> pictures;
}

/// None of the picked files has a second of usable picture.
class AutoCutNoFootage implements Exception {
  const AutoCutNoFootage();
}

/// Builds an ordinary, fully editable project from picked files: the good
/// parts, cut on the beat of catalog music, joined with free transitions.
/// Runs on the phone. Only [cutWithAi] follows a plan an AI service made.
class AutoCutService {
  AutoCutService({
    ProjectStorageService storage = const ProjectStorageService(),
    MusicStorageService? music,
    AutoCutAnalyzer analyzer = const AutoCutAnalyzer(),
    TransitionCatalogService? transitions,
    AutoCutThemeService? catalog,
  }) : _storage = storage,
       _music = music ?? MusicStorageService(),
       _analyzer = analyzer,
       _transitions = transitions ?? TransitionCatalogService.instance,
       _catalog = catalog ?? AutoCutThemeService.shared;

  final ProjectStorageService _storage;
  final MusicStorageService _music;
  final AutoCutAnalyzer _analyzer;
  final TransitionCatalogService _transitions;
  final AutoCutThemeService _catalog;

  /// Moments looked at over all videos together, so many picks do not take
  /// many times longer.
  static const _sampleBudget = 90;
  static const _minSamplesPerVideo = 4;
  static const _maxSamplesPerVideo = 24;

  static const _tracksPerTheme = 8;
  static const _musicFadeOut = Duration(milliseconds: 1500);

  /// Imports [batch] as a project cut in the theme [themeId], or in the first
  /// of [themes] when that is none of them.
  Future<AutoCutResult> create(
    MediaPickBatch batch,
    List<AutoCutTheme> themes, {
    String? themeId,
    void Function(double progress)? onProgress,
  }) async {
    final id = await _storage.createFromImports(
      batch,
      onProgress: (p) => onProgress?.call(p * 0.3),
    );
    try {
      final project = await _load(id);
      final footage = await _readFootage(
        project,
        onProgress: (p) => onProgress?.call(0.3 + p * 0.5),
      );
      final first = await cut(
        project,
        footage,
        themes.firstWhere(
          (theme) => theme.id == themeId,
          orElse: () => themes.first,
        ),
      );
      first.applyTo(project);
      project.canvasMediaId =
          await canvasMedia(project) ?? project.canvasMediaId;
      await _storage.save(project);
      onProgress?.call(1);
      return AutoCutResult(
        projectId: id,
        themes: themes,
        footage: footage,
        first: first,
        lengths: {
          for (final theme in themes) theme.id: expectedLength(footage, theme),
        },
        pictures: await _pictures(project, footage, themes),
      );
    } catch (_) {
      // Never leave the uncut import behind as a project of its own.
      await _storage.delete(id);
      rethrow;
    }
  }

  /// Length of a cut of [footage] in [theme] before its music is known.
  static Duration expectedLength(
    List<AutoCutFootage> footage,
    AutoCutTheme theme,
  ) {
    final timeline = theme.timeline;
    final clips = timeline == null
        ? planAutoCut(
            footage: footage,
            clipLength: theme.clipLength,
            beat: null,
            repeatTo: theme.repeatTo,
          ).map((clip) => clip.length)
        : fillScenes(
            footage: footage,
            scenes: [for (final scene in timeline.scenes) scene.length],
          ).map((filled) => filled.clip.length * (1 / filled.speed));
    return clips.fold(Duration.zero, (total, length) => total + length);
  }

  static const _pictureWidth = 240;

  /// Goes round the files, and further into each video every round, so
  /// neighbouring themes show different moments.
  Future<Map<String, ImageProvider>> _pictures(
    VideoProject project,
    List<AutoCutFootage> footage,
    List<AutoCutTheme> themes,
  ) async {
    final rounds = (themes.length / footage.length).ceil();
    final perFile = await Future.wait([
      for (final (index, file) in footage.indexed)
        if (index < themes.length) _picturesOf(project, file, rounds),
    ]);
    return {
      for (final (index, theme) in themes.indexed)
        if (perFile[index % footage.length][index ~/ footage.length]
            case final picture?)
          theme.id: picture,
    };
  }

  /// [count] moments of [file], evenly spread and away from both ends.
  Future<List<ImageProvider?>> _picturesOf(
    VideoProject project,
    AutoCutFootage file,
    int count,
  ) async {
    final asset = project.assetById(file.mediaId);
    if (asset == null) return List.filled(count, null);
    final path = project.absoluteMediaPath(asset);
    if (file.isImage) {
      return List.filled(
        count,
        ResizeImage(FileImage(File(path)), width: _pictureWidth),
      );
    }
    final frames = await const VideoFrameGrab().nativeBatch(
      video: path,
      timesMs: [
        for (var i = 0; i < count; i++)
          (file.start + file.length * ((i + 0.5) / count)).inMilliseconds,
      ],
      maxWidth: _pictureWidth,
      // Key frames can be seconds apart: neighbours would look the same.
      exact: true,
    );
    return [
      for (var i = 0; i < count; i++)
        if (frames?[i] case final bytes?) MemoryImage(bytes) else null,
    ];
  }

  Future<VideoProject> _load(String id) async {
    final project = await _storage.load(id);
    if (project == null) throw StateError('project_not_found');
    return project;
  }

  Future<List<AutoCutFootage>> _readFootage(
    VideoProject project, {
    required void Function(double progress) onProgress,
  }) async {
    final videos = project.segments
        .where((s) => project.assetById(s.mediaId)?.isVideo ?? false)
        .length;
    final perVideo = videos == 0
        ? 0
        : (_sampleBudget ~/ videos).clamp(
            _minSamplesPerVideo,
            _maxSamplesPerVideo,
          );
    final footage = <AutoCutFootage>[];
    for (final segment in project.segments) {
      final asset = project.assetById(segment.mediaId);
      if (asset == null) continue;
      footage.add(
        AutoCutFootage(
          mediaId: asset.id,
          isImage: asset.isImage,
          start: segment.start,
          end: segment.end,
          samples: asset.isImage
              ? const []
              : await _analyzer.analyze(
                  project.absoluteMediaPath(asset),
                  start: segment.start,
                  end: segment.end,
                  maxSamples: perVideo,
                ),
        ),
      );
      onProgress(footage.length / project.segments.length);
    }
    return footage;
  }

  /// Makes a cut of [footage] in [theme]. Only downloads music into the
  /// project folder. [heard] are catalog tracks to avoid while the theme has
  /// others: the user has just listened to them.
  Future<AutoCut> cut(
    VideoProject project,
    List<AutoCutFootage> footage,
    AutoCutTheme theme, {
    int seed = 0,
    Set<String> heard = const {},
  }) async {
    if (theme.timeline case final timeline?) {
      final edit = await _followTimeline(
        project,
        footage,
        timeline,
        seed: seed,
      );
      return AutoCut(
        themeId: theme.id,
        seed: seed,
        segments: edit.segments,
        music: edit.music,
        look: _catalog.lookOf(theme),
        effects: edit.effects,
        hits: edit.hits,
      );
    }
    final music = await _findMusic(project.projectDir, theme, heard);
    final clips = planAutoCut(
      footage: footage,
      clipLength: theme.clipLength,
      beat: music?.beats?.period,
      seed: seed,
      repeatTo: theme.repeatTo,
    );
    if (clips.isEmpty) throw const AutoCutNoFootage();

    final transitions = await _freeTransitions(theme);
    final segments = _join(
      clips,
      muted: music != null,
      transitionAfter: (i) =>
          transitions.isNotEmpty && (i + 1) % theme.transitionEvery == 0
          ? transitions[(i ~/ theme.transitionEvery + seed) %
                transitions.length]
          : null,
    );
    return AutoCut(
      themeId: theme.id,
      seed: seed,
      segments: segments,
      music: music == null
          ? null
          : _fit(
              music.track,
              exportTimelineDuration(segments),
              from: music.beats?.first ?? Duration.zero,
            ),
      look: _catalog.lookOf(theme),
      effects: _wholeEffect(theme, segments),
    );
  }

  /// The theme's effect from start to end, if it has one.
  List<AutoCutEffect> _wholeEffect(
    AutoCutTheme theme,
    List<ClipSegment> segments,
  ) => [
    if (_catalog.effectOf(theme) case final effect?)
      (
        effect: effect,
        start: Duration.zero,
        end: exportTimelineDuration(segments),
      ),
  ];

  /// [timeline] with [footage] in its scenes, [picked] moments first. Cuts,
  /// transitions, effects and music are all where they were put by hand.
  Future<_MadeEdit> _followTimeline(
    VideoProject project,
    List<AutoCutFootage> footage,
    AutoCutTimeline timeline, {
    int seed = 0,
    List<AutoCutClip> picked = const [],
  }) async {
    final filled = fillScenes(
      footage: footage,
      scenes: [for (final scene in timeline.scenes) scene.length],
      seed: seed,
      picked: picked,
    );
    if (filled.isEmpty) throw const AutoCutNoFootage();
    final music = await _import(project.projectDir, timeline.music);
    await _transitions.ensureInitialized();
    final segments = [
      for (final (i, part) in filled.indexed)
        ClipSegment(
          mediaId: part.clip.mediaId,
          start: part.clip.start,
          end: part.clip.end,
          speed: part.speed,
          volume: music == null ? 1 : 0,
          // A scene of several clips is joined to the next by its last one.
          transition:
              i == filled.length - 1 || filled[i + 1].scene == part.scene
              ? null
              : _freeTransition(
                  timeline.scenes[part.scene].transitionId,
                  timeline.scenes[part.scene].transitionLength,
                ),
        ),
    ];
    final length = exportTimelineDuration(segments);
    // The edit starts over when there are more files than scenes.
    final rounds = [
      for (var round = Duration.zero; round < length; round += timeline.length)
        round,
    ];
    return _MadeEdit(
      segments: segments,
      music: music == null
          ? null
          : _fit(music, length, from: timeline.musicStart),
      effects: [
        for (final round in rounds)
          for (final span in timeline.effects)
            if (_catalog.effectById(span.effectId) case final effect?
                when round + span.start < length)
              (
                effect: effect,
                start: round + span.start,
                end: round + span.end < length ? round + span.end : length,
              ),
      ],
      hits: [
        for (final round in rounds)
          for (final hit in timeline.hits)
            if (_catalog.motionByKind(hit.kind) case final motion?
                when round + hit.at < length)
              BeatHit(
                at: round + hit.at,
                motion: motion,
                strength: hit.strength,
              ),
      ],
    );
  }

  /// Makes the cut the AI planned: its moments in its order, with its title
  /// and lines, in the music, colours and effect of the theme it chose.
  /// [frameHeight] is that of the video in overlay units. [heard] as in [cut].
  Future<AutoCut> cutWithAi(
    VideoProject project,
    List<AutoCutFootage> footage,
    AiCutPlan plan, {
    required double frameHeight,
    required Set<String> heard,
  }) async {
    final theme = plan.theme;
    final shots = [for (final shot in plan.shots) shot.clip];
    final timeline = theme.timeline;
    final edit = timeline == null
        ? await _joinShots(project, footage, theme, shots, heard)
        : await _followTimeline(project, footage, timeline, picked: shots);
    final segments = edit.segments;
    final titlePack = await freeTextPack(plan.titlePackId);
    await OverlayFonts.waitFor(
      OverlayFonts.ensureLoaded(plan.fontId ?? OverlayFonts.defaultId),
    );
    return AutoCut(
      themeId: AutoCut.aiId,
      seed: 0,
      segments: segments,
      music: edit.music,
      look: _catalog.lookOf(theme),
      effects: edit.effects,
      hits: edit.hits,
      texts: aiCutTexts(
        plan,
        segments,
        titlePack: titlePack,
        frameHeight: frameHeight,
      ),
      aiPlan: plan,
    );
  }

  /// [shots] on the beat of a song of [theme]'s genre, for a theme without an
  /// edit made by hand. Every cut gets a transition: there are few, and bare
  /// ones look unfinished.
  Future<_MadeEdit> _joinShots(
    VideoProject project,
    List<AutoCutFootage> footage,
    AutoCutTheme theme,
    List<AutoCutClip> shots,
    Set<String> heard,
  ) async {
    final music = await _findMusic(project.projectDir, theme, heard);
    final clips = fitToBeat(
      shots,
      footage: footage,
      clipLength: theme.clipLength,
      beat: music?.beats?.period,
      repeatTo: theme.repeatTo,
    );
    final transitions = await _freeTransitions(theme);
    final segments = _join(
      clips,
      muted: music != null,
      transitionAfter: (i) =>
          transitions.isEmpty ? null : transitions[i % transitions.length],
    );
    return _MadeEdit(
      segments: segments,
      music: music == null
          ? null
          : _fit(
              music.track,
              exportTimelineDuration(segments),
              from: music.beats?.first ?? Duration.zero,
            ),
      effects: _wholeEffect(theme, segments),
    );
  }

  /// Null for one this phone does not have or that needs a plan: a text the
  /// app put there must not ask for anything when the video is saved.
  Future<TextTemplatePackItem?> freeTextPack(String? id) async {
    if (id == null) return null;
    final packs = TextTemplatePackService.instance;
    await packs.ensureInitialized();
    final pack = packs.itemById(id);
    if (pack == null || pack.premium || !packs.isInstalled(pack)) return null;
    return pack;
  }

  static List<ClipSegment> _join(
    List<AutoCutClip> clips, {
    required bool muted,
    required AppliedTransition? Function(int clip) transitionAfter,
  }) => [
    for (var i = 0; i < clips.length; i++)
      ClipSegment(
        mediaId: clips[i].mediaId,
        start: clips[i].start,
        end: clips[i].end,
        // Wind and chatter under music sound broken at every cut. The user
        // can turn a clip back up in the editor.
        volume: muted ? 0 : 1,
        transition: i < clips.length - 1 ? transitionAfter(i) : null,
      ),
  ];

  /// [track] under a video of [length], starting [from] into the song.
  ProjectMusic _fit(
    ProjectMusic track,
    Duration length, {
    required Duration from,
  }) {
    final left = (track.fileDuration ?? length + from) - from;
    return track.copyWith(
      sourceOffset: from,
      clipDuration: left < length ? left : length,
      timelineStart: Duration.zero,
      fadeOut: _musicFadeOut,
    );
  }

  /// Null when it cannot be downloaded.
  Future<ProjectMusic?> _import(
    String projectDir,
    RoyaltyFreeTrack track,
  ) async {
    try {
      return await _music.importCatalogTrack(
        projectDir: projectDir,
        track: track,
      );
    } catch (error) {
      debugPrint('[AutoCut] music download failed: $error');
      return null;
    }
  }

  /// A song that goes with [theme], and where in it a video begins. For a
  /// video that is not cut on its beat. Null when offline.
  Future<({ProjectMusic track, Duration start})?> musicFor(
    VideoProject project,
    AutoCutTheme theme,
  ) async {
    final timeline = theme.timeline;
    final track = timeline == null
        ? await _findTrack(project.projectDir, theme, const {})
        : await _import(project.projectDir, timeline.music);
    if (track == null) return null;
    return (track: track, start: timeline?.musicStart ?? Duration.zero);
  }

  /// The transitions of [theme], each once, as far as they are free.
  Future<List<AppliedTransition>> transitionsOf(AutoCutTheme theme) async {
    final timeline = theme.timeline;
    if (timeline == null) return _freeTransitions(theme);
    await _transitions.ensureInitialized();
    final seen = <String>{};
    return [
      for (final scene in timeline.scenes)
        if (scene.transitionId case final id? when seen.add(id))
          ?_freeTransition(id, scene.transitionLength),
    ];
  }

  /// Null for one this app does not have for free.
  Future<AppliedTransition?> transitionById(String? id) async {
    await _transitions.ensureInitialized();
    return _freeTransition(id, null);
  }

  Future<_CutMusic?> _findMusic(
    String projectDir,
    AutoCutTheme theme,
    Set<String> heard,
  ) async {
    final track = await _findTrack(projectDir, theme, heard);
    if (track == null) return null;
    final path = MusicStorageService.musicPath(projectDir, track);
    return _CutMusic(track, await _beatsOf(path));
  }

  /// A random track of the theme's genre. Tracks in [heard] (genres share
  /// some) come last. Null when offline.
  Future<ProjectMusic?> _findTrack(
    String projectDir,
    AutoCutTheme theme,
    Set<String> heard,
  ) async {
    final List<RoyaltyFreeTrack> tracks;
    try {
      final page = await _music.catalog.search(
        query: '',
        genre: theme.musicGenre,
        limit: _tracksPerTheme,
      );
      final shuffled = [...page.tracks]..shuffle();
      tracks = [
        ...shuffled.where((track) => !heard.contains(track.id)),
        ...shuffled.where((track) => heard.contains(track.id)),
      ];
    } catch (error) {
      debugPrint('[AutoCut] music list failed: $error');
      return null;
    }
    // A single dead download link must not cost the video its music.
    for (final candidate in tracks.take(2)) {
      final track = await _import(projectDir, candidate);
      if (track != null) return track;
    }
    return null;
  }

  Future<BeatGrid?> _beatsOf(String path) async {
    final engine = NativeVideoEngine.instance;
    // The length the peaks are spread over first: with it, one value covers
    // exactly [BeatGrid.hop]. A rounded value would drift off the beat in a
    // minute.
    final length = await engine.waveformLength(path);
    if (length == null) return null;
    final count = length.inMicroseconds ~/ BeatGrid.hop.inMicroseconds;
    if (count <= 0) return null;
    final envelope = await engine.decodeWaveform(path, peakCount: count);
    if (envelope == null ||
        !AudioWaveformService.looksLikeRealAudio(envelope.peaks)) {
      return null;
    }
    return compute(BeatGrid.detect, envelope.peaks);
  }

  Future<List<AppliedTransition>> _freeTransitions(AutoCutTheme theme) async {
    await _transitions.ensureInitialized();
    return [
      for (final id in theme.transitionIds)
        ?_freeTransition(id, theme.transitionLength),
    ];
  }

  /// Null for one this app does not know or that needs a plan: an auto cut
  /// must not ask for an ad by itself.
  AppliedTransition? _freeTransition(String? id, Duration? length) {
    final item = _transitions.itemById(id);
    if (item == null || item.accessTier.isPaid) return null;
    return AppliedTransition.fromDefinition(item, duration: length);
  }

  /// First file in the orientation most files have: one sideways clip at the
  /// start must not put bars around all the others.
  static Future<String?> canvasMedia(VideoProject project) async {
    final upright = <String>[];
    final wide = <String>[];
    for (final asset in project.mediaAssets) {
      try {
        final info = await NativeVideoEngine.instance.probe(
          project.absoluteMediaPath(asset),
        );
        if (info.width <= 0 || info.height <= 0) continue;
        (info.height >= info.width ? upright : wide).add(asset.id);
      } catch (error) {
        debugPrint('[AutoCut] size probe failed: $error');
      }
    }
    final most = upright.length >= wide.length ? upright : wide;
    return most.isEmpty ? null : most.first;
  }

  /// Deletes the music of [cuts] that [project] did not end up with.
  static Future<void> deleteUnusedMusic(
    VideoProject project,
    Iterable<AutoCut> cuts,
  ) async {
    final used = {for (final track in project.musicTracks) track.fileName};
    final unused = {
      for (final cut in cuts)
        if (cut.music case final music? when !used.contains(music.fileName))
          MusicStorageService.musicPath(project.projectDir, music),
    };
    for (final path in unused) {
      final file = File(path);
      if (await file.exists()) await file.delete();
    }
  }
}

class _MadeEdit {
  const _MadeEdit({
    required this.segments,
    required this.music,
    required this.effects,
    this.hits = const [],
  });

  final List<ClipSegment> segments;
  final ProjectMusic? music;
  final List<AutoCutEffect> effects;
  final List<BeatHit> hits;
}

class _CutMusic {
  const _CutMusic(this.track, this.beats);

  final ProjectMusic track;
  final BeatGrid? beats;
}

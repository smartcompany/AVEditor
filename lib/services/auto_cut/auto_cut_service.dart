import 'dart:io';

import 'package:aveditor/models/applied_transition.dart';
import 'package:aveditor/models/auto_cut_theme.dart';
import 'package:aveditor/models/clip_segment.dart';
import 'package:aveditor/models/project_music.dart';
import 'package:aveditor/models/royalty_free_track.dart';
import 'package:aveditor/models/text_overlay.dart';
import 'package:aveditor/models/video_effect.dart';
import 'package:aveditor/models/video_project.dart';
import 'package:aveditor/services/audio_waveform_service.dart';
import 'package:aveditor/services/auto_cut/auto_cut_analyzer.dart';
import 'package:aveditor/services/auto_cut/auto_cut_plan.dart';
import 'package:aveditor/services/auto_cut/auto_cut_theme_service.dart';
import 'package:aveditor/services/auto_cut/beat_grid.dart';
import 'package:aveditor/services/media_pick_batch.dart';
import 'package:aveditor/services/music_storage_service.dart';
import 'package:aveditor/services/native_video_engine.dart';
import 'package:aveditor/services/project_storage_service.dart';
import 'package:aveditor/services/transition_catalog_service.dart';
import 'package:aveditor/services/video_frame_grab.dart';
import 'package:aveditor/utils/clip_segment_ops.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/painting.dart';

/// The timeline one theme makes of the picked files. The project itself is
/// left alone, so several of these can be tried on it.
class AutoCut {
  const AutoCut({
    required this.themeId,
    required this.seed,
    required this.segments,
    required this.music,
    required this.look,
    required this.effect,
  });

  final String themeId;

  /// 0 = best-scoring parts; each "make again" uses the next one.
  final int seed;
  final List<ClipSegment> segments;

  /// Null when no music could be fetched (offline): the clips keep their own
  /// sound and the cuts follow no beat.
  final ProjectMusic? music;

  final VideoLook? look;
  final VideoEffect? effect;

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
        if (effect case final effect?)
          TextOverlay(
            text: '',
            kind: OverlayKind.effect,
            effect: effect,
            start: Duration.zero,
            end: length,
          ),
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
/// Runs on the phone; no AI service is involved.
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

  /// Imports [batch] as a project cut in the first of [themes].
  Future<AutoCutResult> create(
    MediaPickBatch batch,
    List<AutoCutTheme> themes, {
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
      final first = await cut(project, footage, themes.first);
      first.applyTo(project);
      project.canvasMediaId =
          await _canvasMedia(project) ?? project.canvasMediaId;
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
  ) => planAutoCut(
    footage: footage,
    clipLength: theme.clipLength,
    beat: null,
    repeatTo: theme.repeatTo,
  ).fold(Duration.zero, (total, clip) => total + clip.length);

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
    final segments = [
      for (var i = 0; i < clips.length; i++)
        ClipSegment(
          mediaId: clips[i].mediaId,
          start: clips[i].start,
          end: clips[i].end,
          // Wind and chatter under music sound broken at every cut. The user
          // can turn a clip back up in the editor.
          volume: music == null ? 1 : 0,
          transition:
              i < clips.length - 1 &&
                  transitions.isNotEmpty &&
                  (i + 1) % theme.transitionEvery == 0
              ? transitions[(i ~/ theme.transitionEvery + seed) %
                    transitions.length]
              : null,
        ),
    ];
    return AutoCut(
      themeId: theme.id,
      seed: seed,
      segments: segments,
      music: music == null
          ? null
          : _fit(music, exportTimelineDuration(segments)),
      look: _catalog.lookOf(theme),
      effect: _catalog.effectOf(theme),
    );
  }

  ProjectMusic _fit(_CutMusic music, Duration length) {
    final offset = music.beats?.first ?? Duration.zero;
    final left = (music.track.fileDuration ?? length + offset) - offset;
    return music.track.copyWith(
      sourceOffset: offset,
      clipDuration: left < length ? left : length,
      timelineStart: Duration.zero,
      fadeOut: _musicFadeOut,
    );
  }

  /// A random track of the theme's genre and its beat. Tracks in [heard]
  /// (genres share some) come last. Null when offline.
  Future<_CutMusic?> _findMusic(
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
      try {
        final track = await _music.importCatalogTrack(
          projectDir: projectDir,
          track: candidate,
        );
        final path = MusicStorageService.musicPath(projectDir, track);
        return _CutMusic(track, await _beatsOf(path));
      } catch (error) {
        debugPrint('[AutoCut] music download failed: $error');
      }
    }
    return null;
  }

  Future<BeatGrid?> _beatsOf(String path) async {
    final engine = NativeVideoEngine.instance;
    // The decoder's own length first: with it, one value covers exactly
    // [BeatGrid.hop]. A rounded value would drift off the beat in a minute.
    final whole = await engine.decodeWaveform(path, peakCount: 1);
    if (whole == null) return null;
    final count = whole.duration.inMicroseconds ~/ BeatGrid.hop.inMicroseconds;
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
        if (_transitions.itemById(id) case final item?
            when !item.accessTier.isPaid)
          AppliedTransition.fromDefinition(
            item,
            duration: theme.transitionLength,
          ),
    ];
  }

  /// First file in the orientation most files have: one sideways clip at the
  /// start must not put bars around all the others.
  Future<String?> _canvasMedia(VideoProject project) async {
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

class _CutMusic {
  const _CutMusic(this.track, this.beats);

  final ProjectMusic track;
  final BeatGrid? beats;
}

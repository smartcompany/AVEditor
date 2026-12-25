import 'dart:io';

import 'package:aveditor/models/applied_transition.dart';
import 'package:aveditor/models/clip_segment.dart';
import 'package:aveditor/models/project_music.dart';
import 'package:aveditor/models/royalty_free_track.dart';
import 'package:aveditor/models/video_project.dart';
import 'package:aveditor/services/audio_waveform_service.dart';
import 'package:aveditor/services/auto_cut/auto_cut_analyzer.dart';
import 'package:aveditor/services/auto_cut/auto_cut_plan.dart';
import 'package:aveditor/services/auto_cut/auto_cut_style.dart';
import 'package:aveditor/services/auto_cut/beat_grid.dart';
import 'package:aveditor/services/media_pick_batch.dart';
import 'package:aveditor/services/music_storage_service.dart';
import 'package:aveditor/services/native_video_engine.dart';
import 'package:aveditor/services/project_storage_service.dart';
import 'package:aveditor/services/transition_catalog_service.dart';
import 'package:aveditor/utils/clip_segment_ops.dart';
import 'package:flutter/foundation.dart';

/// A finished auto cut, with what is needed to make another one from the same
/// files without reading them again.
class AutoCutResult {
  const AutoCutResult({
    required this.projectId,
    required this.style,
    required this.seed,
    required this.footage,
    required this.hasMusic,
  });

  final String projectId;
  final AutoCutStyle style;

  /// 0 = best-scoring parts; each "make again" uses the next one.
  final int seed;
  final List<AutoCutFootage> footage;

  /// False when no music could be fetched (offline): the clips keep their own
  /// sound and the cuts follow no beat.
  final bool hasMusic;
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
  }) : _storage = storage,
       _music = music ?? MusicStorageService(),
       _analyzer = analyzer,
       _transitions = transitions ?? TransitionCatalogService.instance;

  final ProjectStorageService _storage;
  final MusicStorageService _music;
  final AutoCutAnalyzer _analyzer;
  final TransitionCatalogService _transitions;

  /// Moments looked at over all videos together, so many picks do not take
  /// many times longer.
  static const _sampleBudget = 90;
  static const _minSamplesPerVideo = 4;
  static const _maxSamplesPerVideo = 24;

  static const _tracksPerStyle = 8;
  static const _musicFadeOut = Duration(milliseconds: 1500);

  Future<AutoCutResult> create(
    MediaPickBatch batch,
    AutoCutStyle style, {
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
      final result = await _build(project, style, footage, seed: 0);
      onProgress?.call(1);
      return result;
    } catch (_) {
      // Never leave the uncut import behind as a project of its own.
      await _storage.delete(id);
      rethrow;
    }
  }

  /// Replaces the timeline of [previous] with a new cut: another [style], or
  /// other parts and music when the style stays.
  Future<AutoCutResult> remake(
    AutoCutResult previous, {
    required AutoCutStyle style,
  }) async {
    final project = await _load(previous.projectId);
    return _build(project, style, [
      for (final file in previous.footage)
        if (project.assetById(file.mediaId) != null) file,
    ], seed: style == previous.style ? previous.seed + 1 : previous.seed);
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

  Future<AutoCutResult> _build(
    VideoProject project,
    AutoCutStyle style,
    List<AutoCutFootage> footage, {
    required int seed,
  }) async {
    final music = await _findMusic(project, style);
    final clips = planAutoCut(
      footage: footage,
      clipLength: style.clipLength,
      beat: music?.beats?.period,
      seed: seed,
    );
    if (clips.isEmpty) throw const AutoCutNoFootage();

    final transitions = await _freeTransitions(style);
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
                  (i + 1) % style.transitionEvery == 0
              ? transitions[(i ~/ style.transitionEvery + seed) %
                    transitions.length]
              : null,
        ),
    ];
    final length = exportTimelineDuration(segments);
    final cut = project.copyWith(
      duration: length,
      segments: segments,
      overlays: [],
      musicTracks: [if (music != null) _fit(music, length)],
    );
    cut.canvasMediaId = await _canvasMedia(project) ?? cut.canvasMediaId;
    await _storage.save(cut);
    await _deleteUnusedMusic(project, keep: cut);
    return AutoCutResult(
      projectId: project.id,
      style: style,
      seed: seed,
      footage: footage,
      hasMusic: music != null,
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

  /// A random track of the style's genre and its beat, never the one the
  /// project already has (genres share tracks). Null when offline.
  Future<_CutMusic?> _findMusic(
    VideoProject project,
    AutoCutStyle style,
  ) async {
    final playing = {for (final m in project.musicTracks) m.externalId};
    final List<RoyaltyFreeTrack> tracks;
    try {
      final page = await _music.catalog.search(
        query: '',
        genre: style.musicGenre,
        limit: _tracksPerStyle,
      );
      tracks = [
        for (final track in page.tracks)
          if (!playing.contains(track.id)) track,
      ]..shuffle();
    } catch (error) {
      debugPrint('[AutoCut] music list failed: $error');
      return null;
    }
    // A single dead download link must not cost the video its music.
    for (final candidate in tracks.take(2)) {
      try {
        final track = await _music.importCatalogTrack(
          projectDir: project.projectDir,
          track: candidate,
        );
        final path = MusicStorageService.musicPath(project.projectDir, track);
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

  Future<List<AppliedTransition>> _freeTransitions(AutoCutStyle style) async {
    await _transitions.ensureInitialized();
    return [
      for (final id in style.transitionIds)
        if (_transitions.itemById(id) case final item?
            when !item.accessTier.isPaid)
          AppliedTransition.fromDefinition(
            item,
            duration: style.transitionLength,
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

  Future<void> _deleteUnusedMusic(
    VideoProject before, {
    required VideoProject keep,
  }) async {
    final used = {for (final track in keep.musicTracks) track.fileName};
    for (final track in before.musicTracks) {
      if (used.contains(track.fileName)) continue;
      // Only what the catalog can give back; never the user's own recording.
      if (track.externalId == null) continue;
      final file = File(
        MusicStorageService.musicPath(before.projectDir, track),
      );
      if (await file.exists()) await file.delete();
    }
  }
}

class _CutMusic {
  const _CutMusic(this.track, this.beats);

  final ProjectMusic track;
  final BeatGrid? beats;
}

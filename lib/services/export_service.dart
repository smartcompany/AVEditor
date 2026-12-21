import 'dart:io';

import 'package:aveditor/models/canvas_ratio.dart';
import 'package:aveditor/models/export_preset.dart';
import 'package:aveditor/models/export_quality_profile.dart';
import 'package:aveditor/models/clip_segment.dart';
import 'package:aveditor/models/text_entrance_animation.dart';
import 'package:aveditor/models/text_overlay.dart';
import 'package:aveditor/models/video_project.dart';
import 'package:aveditor/models/applied_transition.dart';
import 'package:aveditor/models/transition_item.dart';
import 'package:aveditor/services/composition_segments.dart';
import 'package:aveditor/services/export_audio_mixdown.dart';
import 'package:aveditor/services/export_save_service.dart';
import 'package:aveditor/services/music_storage_service.dart';
import 'package:aveditor/services/native_video_engine.dart';
import 'package:aveditor/services/overlay_raster_service.dart';
import 'package:aveditor/models/transition_role_effect.dart';
import 'package:aveditor/services/text_template_pack_service.dart';
import 'package:aveditor/services/transition_catalog_service.dart';
import 'package:aveditor/services/video_probe_service.dart';
import 'package:aveditor/utils/clip_rotation.dart';
import 'package:aveditor/utils/clip_segment_ops.dart';
import 'package:aveditor/utils/export_dimensions.dart';
import 'package:aveditor/utils/music_timeline_ops.dart';
import 'package:flutter/foundation.dart';
import 'package:path/path.dart' as p;
import 'package:path_provider/path_provider.dart';

/// Exports the project frame with burned-in text overlays via the
/// native OS encoder (VideoToolbox / MediaCodec).
///
/// When the edit is trim-only, [ExportQualityProfile.allowsStreamCopy] profiles
/// copy the source streams without re-encoding.
class ExportService {
  const ExportService({
    this.rasterService = const OverlayRasterService(),
    this.probeService = const VideoProbeService(),
    this.audioMixdown = const ExportAudioMixdown(),
  });

  final OverlayRasterService rasterService;
  final VideoProbeService probeService;

  /// Android only: its native engine writes picture without sound, so the
  /// clip audio and music are mixed in afterwards.
  final ExportAudioMixdown audioMixdown;

  Future<String> exportForPreset(
    VideoProject project, {
    ExportPreset preset = ExportPreset.youtubeShorts,
    ExportQualityProfile quality = ExportQualityProfile.recommended,
    void Function(double progress)? onProgress,
  }) {
    return exportToFile(
      project.copyWith(preset: preset),
      quality: quality,
      onProgress: onProgress,
    );
  }

  Future<String> exportToFile(
    VideoProject project, {
    ExportQualityProfile quality = ExportQualityProfile.recommended,
    void Function(double progress)? onProgress,
  }) async {
    onProgress?.call(0.05);

    await TransitionCatalogService.instance.ensureInitialized();
    // Pack styles / crawl geometry resolve from the catalog during raster.
    await TextTemplatePackService.instance.ensureInitialized();

    final primaryPath = project.primaryVideoPath;
    final sourceFile = File(primaryPath);
    if (!await sourceFile.exists()) {
      throw StateError('Source video not found');
    }

    // Same canvas basis as the editor preview: the first timeline clip.
    final sourceSize = await probeService.readFrameSize(
      project.canvasSourcePath,
    );
    final frame = computeCanvasFrameSize(
      sourceWidth: sourceSize.width,
      sourceHeight: sourceSize.height,
      canvasAspect: project.canvas.frameAspect(
        sourceSize.width / sourceSize.height,
      ),
      allowUpscale: quality.allowUpscale,
    );

    final outputDir = await getTemporaryDirectory();
    final stamp = DateTime.now().millisecondsSinceEpoch;
    final workDir = Directory(
      p.join(outputDir.path, 'aveditor_overlays_$stamp'),
    );
    await workDir.create(recursive: true);

    final visibleOverlays = project.overlays
        .where((overlay) => overlay.isSticker || overlay.text.trim().isNotEmpty)
        .toList(growable: false);
    final rasters = await rasterService.renderAll(
      visibleOverlays,
      width: frame.width,
      height: frame.height,
      outputDir: workDir,
      projectDir: project.projectDir,
    );
    onProgress?.call(0.15);

    final outputPath = p.join(outputDir.path, 'aveditor_export_$stamp.mp4');
    final musicPath = _musicPathForProject(project);
    final hasVideoAudio = await probeService.hasAudioStream(primaryPath);

    final streamCopy = canStreamCopy(
      project: project,
      rasters: rasters,
      quality: quality,
      musicPath: musicPath,
    );

    final request = _buildNativeExportRequest(
      project: project,
      rasters: rasters,
      quality: quality,
      frame: frame,
      outputPath: outputPath,
      musicPath: musicPath,
      hasVideoAudio: hasVideoAudio,
      streamCopy: streamCopy,
    );

    onProgress?.call(0.25);

    final totalMs = request['durationMs'] as int;
    final audioInputs = Platform.isAndroid
        ? await audioMixdown.inputsFor(project, totalMs: totalMs)
        : const <AudioMixInput>[];
    // Share of the bar left for the audio pass (Android with sound only).
    final nativeShare = audioInputs.isEmpty ? 0.74 : 0.64;

    try {
      // Native 1.0 used to map to UI 0.95, so hard-cut (strip-premium) exports
      // raced to 95% then sat there through mux/finalize with no updates.
      var exportedPath = await NativeVideoEngine.instance.export(
        request: request,
        onProgress: (p) {
          final native = p.clamp(0.0, 1.0);
          // Leave a thin tail for file checks → 1.0 after return.
          onProgress?.call(0.25 + native * nativeShare);
        },
      );

      if (audioInputs.isNotEmpty) {
        final pictureOnly = exportedPath;
        exportedPath = p.join(
          outputDir.path,
          'aveditor_export_${stamp}_av.mp4',
        );
        await audioMixdown.mux(
          videoPath: pictureOnly,
          outputPath: exportedPath,
          inputs: audioInputs,
          totalMs: totalMs,
          onProgress: (p) => onProgress?.call(0.25 + nativeShare + p * 0.1),
        );
        await File(pictureOnly).delete().catchError((_) => File(pictureOnly));
      }

      final exported = File(exportedPath);
      if (!await exported.exists()) {
        throw StateError('Export file was not created');
      }
      if (await exported.length() < ExportSaveService.minExportBytes) {
        throw StateError('Export file is empty');
      }

      onProgress?.call(1.0);
      return exportedPath;
    } finally {
      await workDir.delete(recursive: true).catchError((_) => workDir);
    }
  }

  Map<String, dynamic> _buildNativeExportRequest({
    required VideoProject project,
    required List<OverlayRaster> rasters,
    required ExportQualityProfile quality,
    required ExportFrameSize frame,
    required String outputPath,
    required String? musicPath,
    required bool hasVideoAudio,
    required bool streamCopy,
  }) {
    final visual = encodeCompositionSegments(
      project.segments,
      project: project,
      fallbackSourcePath: project.primaryVideoPath,
    );
    final segments = <Map<String, dynamic>>[];
    for (var i = 0; i < project.segments.length; i++) {
      final segment = project.segments[i];
      segments.add({
        ...visual[i],
        'volume': segment.volume,
        'fadeInMs': segment.fadeIn.inMilliseconds,
        'fadeOutMs': segment.fadeOut.inMilliseconds,
      });
    }

    final overlays = <Map<String, dynamic>>[];
    for (final raster in rasters) {
      final spans = visibleSpans(raster.overlay, segments: project.segments);
      if (spans.isEmpty) continue;
      // Same rules as timeline playback: show the title on frames where
      // isOverlayVisibleAt is true, and run entrance from the title's own start.
      final animation = resolveOverlayAnimation(raster.overlay);
      final entranceMs =
          raster.sequenceDurationMs ??
          resolvedEntranceDuration(
            overlay: raster.overlay,
            animation: animation,
          ).inMilliseconds;
      overlays.add({
        'overlayStartMs': raster.overlay.start.inMilliseconds,
        if (raster.isAnimated) ...{
          'sequenceDir': raster.sequenceDir!.path,
          'frameCount': raster.frameCount,
          'frameRate': raster.frameRate,
          'entranceDurationMs': entranceMs,
          if (raster.loop) 'loop': true,
        } else
          'path': raster.file!.path,
        'spans': [
          for (final span in spans)
            {
              'startMs': (span.start * 1000).round(),
              'endMs': (span.end * 1000).round(),
              'sourceStartMs': span.sourceStartMs,
            },
        ],
      });
    }

    final music = <Map<String, dynamic>>[];
    for (final clip in project.musicTracks) {
      final path = MusicStorageService.musicPath(project.projectDir, clip);
      music.add({
        'path': path,
        'timelineStartMs': clip.timelineStart.inMilliseconds,
        'sourceOffsetMs': clip.sourceOffset.inMilliseconds,
        'durationMs': clip.clipDuration.inMilliseconds,
        'volume': clip.volume,
        'fadeInMs': clip.effectiveFadeIn.inMilliseconds,
        'fadeOutMs': clip.effectiveFadeOut.inMilliseconds,
      });
    }

    return {
      'sourcePath': project.primaryVideoPath,
      'outputPath': outputPath,
      'width': frame.width,
      'height': frame.height,
      'scaleWidth': frame.scaleWidth,
      'scaleHeight': frame.scaleHeight,
      'rotationDegrees': normalizeClipRotation(project.rotation),
      // Final length = farthest of video / music / text. Past picture → black.
      'durationMs': projectSequenceDuration(
        segments: project.segments,
        sourceDuration: project.duration,
        musicTracks: project.musicTracks,
        overlays: project.overlays,
      ).inMilliseconds,
      'streamCopy': streamCopy,
      'hasVideoAudio': hasVideoAudio,
      'quality': quality.name,
      'segments': segments,
      'overlays': overlays,
      'music': music,
    };
  }

  static String? _musicPathForProject(VideoProject project) {
    if (project.musicTracks.isEmpty) return null;
    final music = project.musicTracks.first;
    return MusicStorageService.musicPath(project.projectDir, music);
  }

  @visibleForTesting
  static bool canStreamCopy({
    required VideoProject project,
    required List<OverlayRaster> rasters,
    required ExportQualityProfile quality,
    String? musicPath,
  }) {
    if (!quality.allowsStreamCopy) return false;
    if (project.canvas != CanvasRatio.original) return false;
    if (project.rotation != 0) return false;
    if (rasters.isNotEmpty) return false;
    if (musicPath != null) return false;
    if (project.segments.length != 1) return false;
    if (!project.segments.first.audioEnvelope.isDefault) return false;
    if (project.segments.first.speed != 1) return false;
    return true;
  }

  /// Native compositor / GPU effect id (slideleft, dissolve, …).
  @visibleForTesting
  static String transitionEffectNameFor(AppliedTransition? applied) {
    return compositionEffectName(applied);
  }

  /// Catalog motion the exporter replays. Not limited to scale/rotation —
  /// translate, opacity, blur and brightness are part of the saved look.
  @visibleForTesting
  static List<Map<String, Object>> transitionMotionFor(
    AppliedTransition? applied,
  ) {
    return compositionMotion(applied);
  }

  /// How album export should draw [item]. Empty means the effect would be dropped.
  @visibleForTesting
  static String? exportVisualFor(TransitionItem item) {
    if (item.roleEffect != null) return 'kind:${item.roleEffect!.kind}';
    if (item.layers.isNotEmpty) return 'layers';
    const named = {
      'fade',
      'dissolve',
      'fadeblack',
      'fadewhite',
      'circleopen',
      'circleclose',
      'radial',
      'slideleft',
      'slideright',
      'slideup',
      'slidedown',
    };
    if (named.contains(item.effectName)) return 'name:${item.effectName}';
    return null;
  }

  /// Visible spans of [overlay] on the packed export timeline.
  @visibleForTesting
  static List<({double start, double end, int sourceStartMs})> visibleSpans(
    TextOverlay overlay, {
    required List<ClipSegment> segments,
  }) {
    return overlayExportSpans(overlay, segments);
  }

  /// Builds the map sent to [NativeVideoEngine.export] (test helper).
  @visibleForTesting
  Map<String, dynamic> buildNativeExportRequestForTest({
    required VideoProject project,
    required List<OverlayRaster> rasters,
    required ExportQualityProfile quality,
    required ExportFrameSize frame,
    required String outputPath,
    String? musicPath,
    bool hasVideoAudio = true,
  }) {
    return _buildNativeExportRequest(
      project: project,
      rasters: rasters,
      quality: quality,
      frame: frame,
      outputPath: outputPath,
      musicPath: musicPath,
      hasVideoAudio: hasVideoAudio,
      streamCopy: canStreamCopy(
        project: project,
        rasters: rasters,
        quality: quality,
        musicPath: musicPath,
      ),
    );
  }
}

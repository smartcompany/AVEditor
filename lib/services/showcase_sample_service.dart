import 'dart:io';

import 'package:aveditor/models/text_overlay.dart';
import 'package:aveditor/services/media_pick_batch.dart';
import 'package:aveditor/services/project_storage_service.dart';
import 'package:aveditor/widgets/overlay_fonts.dart';
import 'package:aveditor/widgets/overlay_text_layout.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:path/path.dart' as p;
import 'package:path_provider/path_provider.dart';

/// One caption of the bundled sample, on the clip's own clock.
class ShowcaseCue {
  const ShowcaseCue(this.start, this.end, this.text);

  final Duration start;
  final Duration end;
  final String text;
}

/// The bundled travel clip shown on the first-run home and used for the
/// "try with the sample" project. Its captions are written ahead of time
/// (no ad, no AI call) so a new user sees the result at once.
abstract final class ShowcaseSample {
  static const assetPath = 'assets/showcase/garni.mp4';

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

class ShowcaseSampleService {
  const ShowcaseSampleService({
    this.storage = const ProjectStorageService(),
  });

  final ProjectStorageService storage;

  /// Copies the bundled clip to a file the importer can read.
  Future<String> materialize() async {
    final dir = await getTemporaryDirectory();
    final file = File(p.join(dir.path, 'showcase_garni.mp4'));
    final data = await rootBundle.load(ShowcaseSample.assetPath);
    // Re-copy when an app update ships a different clip.
    if (!file.existsSync() || file.lengthSync() != data.lengthInBytes) {
      await file.writeAsBytes(
        data.buffer.asUint8List(data.offsetInBytes, data.lengthInBytes),
        flush: true,
      );
    }
    return file.path;
  }

  /// New project from the sample clip with its captions already placed.
  Future<String> createProject({
    required List<ShowcaseCue> cues,
    required String name,
  }) async {
    final path = await materialize();
    final id = await storage.createFromImports(MediaPickBatch.paths([path]));
    final project = await storage.load(id);
    if (project == null) throw StateError('sample project missing');

    // Fit with the real face loaded, or Hangul measures too narrow.
    await OverlayFonts.ensureLoaded(OverlayFonts.defaultId);
    final frameH = kOverlayFrameWidth / ShowcaseSample.frameAspect;
    final placed = <TextOverlay>[];
    for (final cue in cues) {
      final fitted = fitOverlayBoxToText(
        TextOverlay(
          text: cue.text,
          start: cue.start,
          end: cue.end,
          fontSize: 64,
          color: Colors.white,
        ),
      );
      // Same spot as AI captions: box bottom ~8% above the frame bottom.
      final dy = (0.84 - fitted.boxHeight / frameH).clamp(0.0, 0.9);
      placed.add(fitted.copyWith(offset: Offset(0, dy)));
    }
    for (final overlay in placed) {
      project.overlays.add(assignOverlayLane(project.overlays, overlay));
    }
    final compacted = compactOverlayLanes(project.overlays);
    project.overlays
      ..clear()
      ..addAll(compacted);
    project.name = name;
    await storage.save(project);
    return id;
  }
}

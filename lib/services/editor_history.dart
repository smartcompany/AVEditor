import 'package:aveditor/models/canvas_ratio.dart';
import 'package:aveditor/models/clip_frame.dart';
import 'package:aveditor/models/clip_segment.dart';
import 'package:aveditor/models/project_music.dart';
import 'package:aveditor/models/text_overlay.dart';
import 'package:aveditor/models/video_effect.dart';
import 'package:aveditor/models/video_project.dart';

/// Immutable editor state used for undo/redo.
class EditorSnapshot {
  const EditorSnapshot({
    required this.segments,
    required this.overlays,
    required this.rotation,
    required this.canvas,
    required this.canvasMediaId,
    required this.canvasFrame,
    required this.musicTracks,
    required this.look,
    this.selectedSegmentId,
    this.selectedOverlayId,
    this.selectedMusicId,
  });

  final List<ClipSegment> segments;
  final List<TextOverlay> overlays;
  final double rotation;
  final CanvasRatio canvas;
  final String? canvasMediaId;
  final ClipFrame canvasFrame;
  final List<ProjectMusic> musicTracks;
  final VideoLook? look;
  final String? selectedSegmentId;
  final String? selectedOverlayId;
  final String? selectedMusicId;

  factory EditorSnapshot.fromProject(
    VideoProject project, {
    String? selectedSegmentId,
    String? selectedOverlayId,
    String? selectedMusicId,
  }) {
    return EditorSnapshot(
      segments: project.segments
          .map((segment) => segment.copyWith())
          .toList(growable: false),
      overlays: _cloneOverlays(project.overlays),
      rotation: project.rotation,
      canvas: project.canvas,
      canvasMediaId: project.canvasMediaId,
      canvasFrame: project.canvasFrame,
      musicTracks: project.musicTracks
          .map((m) => m.copyWith())
          .toList(growable: false),
      look: project.look,
      selectedSegmentId: selectedSegmentId,
      selectedOverlayId: selectedOverlayId,
      selectedMusicId: selectedMusicId,
    );
  }

  void applyTo(VideoProject project) {
    project.segments
      ..clear()
      ..addAll(segments.map((segment) => segment.copyWith()));
    project.overlays
      ..clear()
      ..addAll(_cloneOverlays(overlays));
    project.musicTracks
      ..clear()
      ..addAll(musicTracks.map((m) => m.copyWith()));
    project.rotation = rotation;
    project.canvas = canvas;
    project.canvasMediaId = canvasMediaId;
    project.canvasFrame = canvasFrame;
    project.look = look;
    project.touch();
  }

  static List<TextOverlay> _cloneOverlays(List<TextOverlay> overlays) {
    return overlays
        .map(
          (overlay) => overlay.copyWith(
            text: overlay.text,
            start: overlay.start,
            end: overlay.end,
            fontSize: overlay.fontSize,
            color: overlay.color,
            style: overlay.style,
            templateId: overlay.templateId,
            packItemId: overlay.packItemId,
            fontFamily: overlay.fontFamily,
            textAlign: overlay.textAlign,
            animationId: overlay.animationId,
            animationDurationMs: overlay.animationDurationMs,
            alignment: overlay.alignment,
            offset: overlay.offset,
            boxWidth: overlay.boxWidth,
            boxHeight: overlay.boxHeight,
            rotation: overlay.rotation,
            lane: overlay.lane,
          ),
        )
        .toList(growable: false);
  }
}

/// Stores undo/redo stacks for the editor.
class EditorHistory {
  static const _maxDepth = 50;

  final List<EditorSnapshot> _undo = [];
  final List<EditorSnapshot> _redo = [];

  bool get canUndo => _undo.isNotEmpty;
  bool get canRedo => _redo.isNotEmpty;

  void record(EditorSnapshot snapshot) {
    _undo.add(snapshot);
    if (_undo.length > _maxDepth) {
      _undo.removeAt(0);
    }
    _redo.clear();
  }

  EditorSnapshot? undo(EditorSnapshot current) {
    if (_undo.isEmpty) return null;
    _redo.add(current);
    return _undo.removeLast();
  }

  EditorSnapshot? redo(EditorSnapshot current) {
    if (_redo.isEmpty) return null;
    _undo.add(current);
    return _redo.removeLast();
  }

  void clear() {
    _undo.clear();
    _redo.clear();
  }
}

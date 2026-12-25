import 'package:aveditor/screens/editor_screen.dart';
import 'package:aveditor/services/auto_cut/auto_cut_service.dart';
import 'package:flutter/material.dart';

/// Opens the editor without covering the previous screen until it is ready.
///
/// While [EditorScreen] loads, the route is transparent so Home stays visible.
///
/// Pops with an [AutoCutResult] when the user had an auto cut made again: the
/// project on disk is a new one then, so the caller opens the editor afresh.
Route<AutoCutResult> editorRoute(
  String projectId, {
  VoidCallback? onReady,
  bool startWithCaptions = false,
  AutoCutResult? autoCut,
}) {
  return PageRouteBuilder<AutoCutResult>(
    opaque: false,
    barrierDismissible: false,
    pageBuilder: (context, animation, secondaryAnimation) {
      return EditorScreen(
        projectId: projectId,
        onReady: onReady,
        startWithCaptions: startWithCaptions,
        autoCut: autoCut,
      );
    },
    transitionsBuilder: (context, animation, secondaryAnimation, child) {
      // Instant once ready — no blank interstitial page.
      return child;
    },
  );
}

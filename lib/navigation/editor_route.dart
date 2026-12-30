import 'package:aveditor/screens/auto_cut_editor.dart';
import 'package:aveditor/screens/editor_screen.dart';
import 'package:aveditor/services/auto_cut/auto_cut_service.dart';
import 'package:flutter/material.dart';

/// Opens the editor without covering the previous screen until it is ready.
///
/// While [EditorScreen] loads, the route is transparent so Home stays visible.
Route<void> editorRoute(
  String projectId, {
  VoidCallback? onReady,
  bool startWithCaptions = false,
  bool startWithAllInOne = false,
  AutoCutResult? autoCut,
  bool startWithAiCut = false,
  bool startEmpty = false,
  bool isNew = false,
}) {
  return PageRouteBuilder<void>(
    opaque: false,
    barrierDismissible: false,
    pageBuilder: (context, animation, secondaryAnimation) {
      if (autoCut != null) {
        return AutoCutEditor(
          autoCut: autoCut,
          startWithAiCut: startWithAiCut,
          onReady: onReady,
        );
      }
      return EditorScreen(
        projectId: projectId,
        onReady: onReady,
        startWithCaptions: startWithCaptions,
        startWithAllInOne: startWithAllInOne,
        startEmpty: startEmpty,
        isNew: isNew,
      );
    },
    transitionsBuilder: (context, animation, secondaryAnimation, child) {
      // Instant once ready — no blank interstitial page.
      return child;
    },
  );
}

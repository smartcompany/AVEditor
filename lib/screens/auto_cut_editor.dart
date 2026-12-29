import 'package:aveditor/l10n/l10n_extensions.dart';
import 'package:aveditor/screens/editor_screen.dart';
import 'package:aveditor/services/auto_cut/auto_cut_service.dart';
import 'package:aveditor/services/video_import_service.dart';
import 'package:aveditor/theme/app_theme.dart';
import 'package:aveditor/widgets/convert_progress_view.dart';
import 'package:flutter/material.dart';

/// The editor with a fresh auto cut. Choosing other files makes another
/// project: its editor takes the place of this one on the same page.
class AutoCutEditor extends StatefulWidget {
  const AutoCutEditor({
    super.key,
    required this.autoCut,
    this.startWithAiCut = false,
    this.onReady,
    this.importService,
  });

  final AutoCutResult autoCut;
  final bool startWithAiCut;
  final VoidCallback? onReady;

  @visibleForTesting
  final VideoImportService? importService;

  @override
  State<AutoCutEditor> createState() => _AutoCutEditorState();
}

class _AutoCutEditorState extends State<AutoCutEditor> {
  late var _autoCut = widget.autoCut;

  /// The new editor is still opening its video.
  var _opening = false;

  void _replace(AutoCutResult next) => setState(() {
    _autoCut = next;
    _opening = true;
  });

  @override
  Widget build(BuildContext context) {
    return Stack(
      fit: StackFit.expand,
      children: [
        EditorScreen(
          key: ValueKey(_autoCut.projectId),
          projectId: _autoCut.projectId,
          autoCut: _autoCut,
          isNew: true,
          // Chosen for the first files only: it may cost something.
          startWithAiCut:
              widget.startWithAiCut && identical(_autoCut, widget.autoCut),
          importService: widget.importService,
          onAutoCutReplaced: _replace,
          onReady: () {
            widget.onReady?.call();
            if (_opening) setState(() => _opening = false);
          },
        ),
        if (_opening) const AutoCutMakingCover(progress: 1),
      ],
    );
  }
}

/// Over the whole editor while other files are being cut.
class AutoCutMakingCover extends StatelessWidget {
  const AutoCutMakingCover({super.key, required this.progress});

  final double? progress;

  @override
  Widget build(BuildContext context) {
    return Material(
      color: AppTheme.background,
      child: Center(
        child: ConvertProgressView(
          label: context.l10n.autoCutMaking,
          progress: progress,
        ),
      ),
    );
  }
}

import 'dart:typed_data';

import 'package:aveditor/l10n/l10n_extensions.dart';
import 'package:aveditor/screens/photo/photo_share_screen.dart';
import 'package:aveditor/services/analytics_service.dart';
import 'package:aveditor/services/photo_tool_service.dart';
import 'package:aveditor/theme/app_theme.dart';
import 'package:aveditor/utils/error_props.dart';
import 'package:aveditor/utils/logged_snackbar.dart';
import 'package:aveditor/widgets/photo_save_gate.dart';
import 'package:flutter/material.dart';

/// Frame of a photo tool: close, title, save; the preview fills the middle
/// and the controls sit under it.
class PhotoToolScaffold extends StatelessWidget {
  const PhotoToolScaffold({
    super.key,
    required this.title,
    required this.preview,
    required this.controls,
    required this.onSave,
    this.saving = false,
    this.savingLabel,
  });

  final String title;
  final Widget preview;
  final List<Widget> controls;
  final VoidCallback? onSave;
  final bool saving;

  /// Shown on the save button while saving ("저장 중 3/12").
  final String? savingLabel;

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    return Scaffold(
      appBar: AppBar(
        leading: IconButton(
          icon: const Icon(Icons.close),
          tooltip: l10n.cancel,
          onPressed: saving ? null : () => Navigator.of(context).maybePop(),
        ),
        title: Text(title),
        actions: [
          Padding(
            padding: const EdgeInsets.only(right: AppSpace.m),
            child: FilledButton(
              key: const Key('photo-tool-save'),
              onPressed: saving ? null : onSave,
              child: saving
                  ? Row(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        const SizedBox(
                          width: 14,
                          height: 14,
                          child: CircularProgressIndicator(strokeWidth: 2),
                        ),
                        const SizedBox(width: AppSpace.s),
                        Text(savingLabel ?? l10n.photoSaving),
                      ],
                    )
                  : Text(l10n.save),
            ),
          ),
        ],
      ),
      body: SafeArea(
        top: false,
        child: Column(
          children: [
            Expanded(
              child: Padding(
                padding: const EdgeInsets.all(AppSpace.l),
                child: Center(child: preview),
              ),
            ),
            Padding(
              padding: const EdgeInsets.only(bottom: AppSpace.m),
              child: Column(mainAxisSize: MainAxisSize.min, children: controls),
            ),
          ],
        ),
      ),
    );
  }
}

/// Labelled row of choice chips.
class PhotoOptionRow<T> extends StatelessWidget {
  const PhotoOptionRow({
    super.key,
    required this.label,
    required this.values,
    required this.selected,
    required this.labelOf,
    required this.onSelected,
  });

  final String label;
  final List<T> values;
  final T selected;
  final String Function(T) labelOf;
  final ValueChanged<T> onSelected;

  @override
  Widget build(BuildContext context) {
    return SizedBox(
      height: 48,
      child: Row(
        children: [
          SizedBox(
            width: 64,
            child: Padding(
              padding: const EdgeInsets.only(left: AppSpace.l),
              child: Text(label, style: AppType.caption),
            ),
          ),
          Expanded(
            child: ListView.separated(
              scrollDirection: Axis.horizontal,
              padding: const EdgeInsets.symmetric(horizontal: AppSpace.s),
              itemCount: values.length,
              separatorBuilder: (_, _) => const SizedBox(width: AppSpace.s),
              itemBuilder: (context, i) {
                final value = values[i];
                return Center(
                  child: ChoiceChip(
                    label: Text(labelOf(value)),
                    selected: value == selected,
                    showCheckmark: false,
                    onSelected: (_) => onSelected(value),
                  ),
                );
              },
            ),
          ),
        ],
      ),
    );
  }
}

/// Labelled slider row.
class PhotoSliderRow extends StatelessWidget {
  const PhotoSliderRow({
    super.key,
    required this.label,
    required this.value,
    required this.min,
    required this.max,
    required this.onChanged,
  });

  final String label;
  final double value;
  final double min;
  final double max;
  final ValueChanged<double> onChanged;

  @override
  Widget build(BuildContext context) {
    return SizedBox(
      height: 44,
      child: Row(
        children: [
          SizedBox(
            width: 64,
            child: Padding(
              padding: const EdgeInsets.only(left: AppSpace.l),
              child: Text(label, style: AppType.caption),
            ),
          ),
          Expanded(
            child: Slider(
              value: value.clamp(min, max),
              min: min,
              max: max,
              onChanged: onChanged,
            ),
          ),
        ],
      ),
    );
  }
}

/// Save flow every photo tool shares: render → camera roll → share page.
mixin PhotoSaveFlow<T extends StatefulWidget> on State<T> {
  bool saving = false;
  String? savingLabel;

  /// Photo-tool name for analytics and file names ("collage" …).
  String get photoTool;

  Future<void> saveAndShare(
    Future<List<Uint8List>> Function(void Function(int done, int total)) render,
  ) async {
    if (saving) return;
    if (!await PhotoSaveGate.pass(context, tool: photoTool)) return;
    if (!mounted) return;
    final l10n = context.l10n;
    final analytics = AnalyticsService.instance;
    final started = DateTime.now();
    setState(() {
      saving = true;
      savingLabel = null;
    });
    try {
      final jpegs = await render((done, total) {
        if (!mounted || total <= 1) return;
        setState(() => savingLabel = l10n.photoSavingProgress(done, total));
      });
      final saved = await PhotoToolService.instance.save(
        jpegs,
        tool: photoTool,
      );
      final paths = saved.paths;
      analytics.log('photo_saved', {
        'tool': photoTool,
        'count': paths.length,
        'ms': DateTime.now().difference(started).inMilliseconds,
      });
      if (!mounted) return;
      // Push (not replace): back returns here with every setting kept, so
      // another ratio or look can be saved and shared without starting over.
      setState(() {
        saving = false;
        savingLabel = null;
      });
      await Navigator.of(context).push(
        MaterialPageRoute<void>(
          builder: (_) => PhotoShareScreen(
            paths: paths,
            assetIds: saved.assetIds,
            tool: photoTool,
          ),
        ),
      );
    } catch (e, st) {
      analytics.log('photo_save_failed', {'tool': photoTool, ...errorProps(e)});
      if (!mounted) return;
      setState(() {
        saving = false;
        savingLabel = null;
      });
      showLoggedSnackBar(
        context,
        e.toString().contains('photos_permission_denied')
            ? l10n.permissionPhotosDenied
            : l10n.photoSaveFailed,
        error: e,
        stackTrace: st,
      );
    }
  }
}

/// Paints a tool's preview with the same code its save uses; repaints when
/// [version] (a hash of the settings) changes.
class PhotoPreviewPainter extends CustomPainter {
  PhotoPreviewPainter({required this.draw, required this.version});

  final void Function(Canvas canvas, Size size) draw;
  final int version;

  @override
  void paint(Canvas canvas, Size size) => draw(canvas, size);

  @override
  bool shouldRepaint(PhotoPreviewPainter old) => old.version != version;
}

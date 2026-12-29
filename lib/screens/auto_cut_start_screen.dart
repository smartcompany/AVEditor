import 'dart:async';

import 'package:aveditor/l10n/l10n_extensions.dart';
import 'package:aveditor/models/auto_cut_theme.dart';
import 'package:aveditor/services/ai_retry_pass.dart';
import 'package:aveditor/services/analytics_service.dart';
import 'package:aveditor/services/auto_cut/auto_cut_service.dart';
import 'package:aveditor/services/auto_cut/auto_cut_theme_service.dart';
import 'package:aveditor/services/first_free_run.dart';
import 'package:aveditor/services/media_pick_batch.dart';
import 'package:aveditor/services/video_import_service.dart';
import 'package:aveditor/utils/error_props.dart';
import 'package:aveditor/utils/logged_snackbar.dart';
import 'package:aveditor/utils/pick_error_message.dart';
import 'package:aveditor/widgets/add_media_card.dart';
import 'package:aveditor/widgets/auto_cut_controls.dart';
import 'package:aveditor/widgets/auto_cut_example_card.dart';
import 'package:aveditor/widgets/convert_progress_view.dart';
import 'package:flutter/material.dart';

/// Files to cut, and the theme (or [AutoCut.aiId]) to start with; null when
/// none was chosen.
typedef AutoCutStart = ({MediaPickBatch batch, String? themeId});

/// The auto cut page before there is a video: an example plays above the same
/// themes, so what it does is seen before anything is picked. Once files are
/// added it stays until the editor with the user's own video is in its place.
class AutoCutStartScreen extends StatefulWidget {
  const AutoCutStartScreen({super.key, required this.make, this.pick});

  /// Makes the video, tells how far it is (0–1), and takes this page away once
  /// the video is shown. Returning with the page still here: it did not work.
  final Future<void> Function(
    AutoCutStart start,
    ValueChanged<double> onProgress,
  )
  make;

  /// Asks for the files; null = the gallery. Tests pass their own.
  final Future<MediaPickBatch> Function(BuildContext context)? pick;

  /// Asks for the files; null when none were picked. [onOpening] runs when
  /// they may take a while to arrive. [changing]: in place of files that are
  /// already cut.
  static Future<MediaPickBatch?> pickMedia(
    BuildContext context, {
    Future<MediaPickBatch> Function(BuildContext context)? pick,
    VoidCallback? onOpening,
    bool changing = false,
  }) async {
    final analytics = AnalyticsService.instance;
    final from = {'source': 'auto_cut', if (changing) 'from': 'change'};
    analytics.log('media_pick_open', from);
    final batch = pick != null
        ? await pick(context)
        : await VideoImportService().pickFromGallery(
            context,
            onPicked: onOpening,
            onSystemPicker: onOpening,
          );
    if (batch.isEmpty) {
      analytics.log('media_pick_cancel', from);
      return null;
    }
    analytics.log('media_pick_done', {...from, 'count': batch.items.length});
    return batch;
  }

  @override
  State<AutoCutStartScreen> createState() => _AutoCutStartScreenState();
}

class _AutoCutStartScreenState extends State<AutoCutStartScreen>
    with AnalyticsScreen {
  @override
  String get analyticsScreen => 'auto_cut_start';

  final _themes = AutoCutThemeService.shared.themes;
  final _example = AutoCutThemeService.shared.example;
  late String? _themeId = _themes.firstOrNull?.id;
  var _adding = false;
  var _making = false;
  double? _progress;
  var _aiFree = false;

  @override
  void initState() {
    super.initState();
    unawaited(_readAiFree());
  }

  Future<void> _readAiFree() async {
    final run = await FreeAiRun.next(FirstFreeRun.autoCut, AiRetryPass.autoCut);
    if (mounted) setState(() => _aiFree = run != null);
  }

  void _select(String id) {
    if (_making) return;
    AnalyticsService.instance.log('auto_cut_theme', {
      'theme': id,
      'before_pick': true,
    });
    setState(() => _themeId = id);
  }

  Future<void> _add() async {
    if (_adding) return;
    setState(() => _adding = true);
    try {
      final batch = await AutoCutStartScreen.pickMedia(
        context,
        pick: widget.pick,
      );
      if (batch == null || !mounted) return;
      setState(() {
        _making = true;
        _progress = null;
      });
      await widget.make((batch: batch, themeId: _themeId), _onProgress);
    } catch (error, stack) {
      AnalyticsService.instance.log('media_pick_failed', {
        'source': 'auto_cut',
        ...errorProps(error),
      });
      if (!mounted) return;
      showLoggedSnackBar(
        context,
        pickErrorMessage(context.l10n, error),
        error: error,
        stackTrace: stack,
      );
    } finally {
      if (mounted) {
        setState(() {
          _adding = false;
          _making = false;
        });
      }
    }
  }

  void _onProgress(double value) {
    if (mounted) setState(() => _progress = value);
  }

  /// The example's moments, for the tiles: the user's own come later.
  late final Map<String, ImageProvider> _pictures = {
    if (_example?.pictures case final pictures? when pictures.isNotEmpty)
      for (final (index, theme) in _themes.indexed)
        theme.id: NetworkImage('${pictures[index % pictures.length]}'),
  };

  Widget _buildPicture() {
    final l10n = context.l10n;
    if (_making) {
      return Center(
        child: FittedBox(
          fit: BoxFit.scaleDown,
          child: ConvertProgressView(
            label: l10n.autoCutMaking,
            progress: _progress,
          ),
        ),
      );
    }
    final example = _example;
    if (example == null) {
      return AddMediaCard(
        key: const Key('auto-cut-add'),
        label: l10n.videoCutAdd,
        busy: _adding,
        onTap: _add,
      );
    }
    // None for the AI: it picks one itself.
    final theme = _themes.where((theme) => theme.id == _themeId).firstOrNull;
    final catalog = AutoCutThemeService.shared;
    return AutoCutExampleCard(
      example: example,
      look: theme == null ? null : catalog.lookOf(theme),
      effect: theme == null ? null : catalog.effectOf(theme),
      busy: _adding,
      onAdd: _add,
    );
  }

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    final catalog = AutoCutThemeService.shared;
    return PopScope(
      canPop: !_making,
      child: Scaffold(
        appBar: AppBar(
          leading: _making ? const SizedBox.shrink() : const CloseButton(),
          title: Text(l10n.autoCut),
        ),
        body: Column(
          children: [
            Expanded(child: _buildPicture()),
            AutoCutThemePanel(
              themes: _themes,
              selectedId: _themeId,
              loadingId: _making ? _themeId : null,
              expected: const {},
              made: const {},
              pictures: _pictures,
              lookOf: catalog.lookOf,
              effectOf: catalog.effectOf,
              playing: false,
              position: Duration.zero,
              duration: Duration.zero,
              onSelect: (AutoCutTheme theme) => _select(theme.id),
              aiRunning: false,
              aiFree: _aiFree,
              onAi: () => _select(AutoCut.aiId),
              // Nothing to play, edit or save yet.
              video: null,
            ),
          ],
        ),
      ),
    );
  }
}

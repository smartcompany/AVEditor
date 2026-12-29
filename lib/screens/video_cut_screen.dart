import 'dart:async';
import 'dart:io';

import 'package:aveditor/l10n/l10n_extensions.dart';
import 'package:aveditor/services/analytics_service.dart';
import 'package:aveditor/services/background_task_service.dart';
import 'package:aveditor/services/export_save_service.dart';
import 'package:aveditor/services/export_share_service.dart';
import 'package:aveditor/services/save_to_file_service.dart';
import 'package:aveditor/services/sound_save_service.dart';
import 'package:aveditor/services/video_cut_service.dart';
import 'package:aveditor/services/video_import_service.dart';
import 'package:aveditor/services/video_probe_service.dart';
import 'package:aveditor/theme/app_theme.dart';
import 'package:aveditor/utils/duration_format.dart';
import 'package:aveditor/utils/error_props.dart';
import 'package:aveditor/utils/logged_snackbar.dart';
import 'package:aveditor/utils/pick_error_message.dart';
import 'package:aveditor/utils/video_cut_plan.dart';
import 'package:aveditor/widgets/add_media_card.dart';
import 'package:aveditor/widgets/app_ui.dart';
import 'package:aveditor/widgets/repeat_icon_button.dart';
import 'package:aveditor/widgets/video_cut_demo.dart';
import 'package:aveditor/widgets/video_split_panel.dart';
import 'package:aveditor/widgets/video_trim_bar.dart';
import 'package:flutter/material.dart';
import 'package:video_player/video_player.dart';

/// Home "cut video": keep a part of one video, take a part out of it, or
/// split it into several. Opens without a video, so what it can do is seen
/// before anything is picked. Saves videos, or only the sound, as files of their
/// own and stays open, so the same video can be cut again.
class VideoCutScreen extends StatefulWidget {
  const VideoCutScreen({super.key, this.path, this.pick, this.service});

  /// Video picked before the page opened; null = it is added here.
  final String? path;

  /// Asks for the video; null = the gallery. Tests pass their own.
  final Future<String?> Function(BuildContext context)? pick;

  /// Tests pass their own.
  final VideoCutService? service;

  /// Asks for one video ([pick], else the gallery) and says so when that
  /// fails; null when none was picked.
  static Future<String?> pickVideo(
    BuildContext context, {
    Future<String?> Function(BuildContext context)? pick,
  }) async {
    final analytics = AnalyticsService.instance;
    analytics.log('media_pick_open', {'source': 'cut'});
    try {
      final path = await (pick ?? _pickFromGallery)(context);
      if (path == null) {
        analytics.log('media_pick_cancel', {'source': 'cut'});
        return null;
      }
      analytics.log('media_pick_done', {
        'source': 'cut',
        'count': 1,
        'kind': 'video',
      });
      return path;
    } catch (error, stack) {
      analytics.log('media_pick_failed', {
        'source': 'cut',
        ...errorProps(error),
      });
      if (!context.mounted) return null;
      showLoggedSnackBar(
        context,
        pickErrorMessage(context.l10n, error),
        error: error,
        stackTrace: stack,
      );
      return null;
    }
  }

  static Future<String?> _pickFromGallery(BuildContext context) async {
    final picked = await VideoImportService().pickSingleVideoFromGallery(
      context,
    );
    return picked?.path;
  }

  @override
  State<VideoCutScreen> createState() => _VideoCutScreenState();
}

class _VideoCutScreenState extends State<VideoCutScreen> with AnalyticsScreen {
  @override
  String get analyticsScreen => 'video_cut';

  static const _step = Duration(milliseconds: 100);

  late final VideoCutService _service = widget.service ?? VideoCutService();
  final _progress = ValueNotifier<double>(0);

  VideoPlayerController? _player;

  /// Of the video in [_player].
  var _path = '';

  /// The gallery is open, or the picked video is still on its way.
  var _adding = false;
  var _hasSound = false;
  var _playing = false;
  var _trimming = false;
  var _mode = VideoCutMode.keep;

  /// Picked range of each mode that has one.
  CutPart _kept = (start: Duration.zero, end: Duration.zero);
  CutPart _removed = (start: Duration.zero, end: Duration.zero);

  /// Where the video is split, in order.
  List<Duration> _points = const [];

  /// A jump over the removed part is under way.
  var _jumping = false;

  /// What is being written now; null while idle.
  VideoCutKind? _saving;

  /// Which of the split's videos is being written, from 0.
  var _savingPart = 0;

  /// For `video_cut_closed`: what the visit came to, saved or not.
  final _triedModes = {VideoCutMode.keep};
  var _changed = false;
  final _savedCounts = <VideoCutKind, int>{};

  /// Last written file, kept while the message about it can still share it.
  String? _written;

  @override
  void dispose() {
    _logClosed();
    if (_saving != null) unawaited(_service.cancel());
    _player?.removeListener(_onTick);
    unawaited(_player?.dispose());
    _progress.dispose();
    unawaited(_dropWritten());
    super.dispose();
  }

  void _logClosed() {
    final player = _player;
    if (player == null) return;
    AnalyticsService.instance.log('video_cut_closed', {
      'source_s': player.value.duration.inSeconds,
      'modes': [for (final mode in _triedModes) mode.name],
      'changed': _changed,
      'videos': _savedCounts[VideoCutKind.video] ?? 0,
      'sounds': _savedCounts[VideoCutKind.sound] ?? 0,
    });
  }

  @override
  void initState() {
    super.initState();
    final path = widget.path;
    if (path == null) return;
    _adding = true;
    unawaited(_load(path).whenComplete(_added));
  }

  void _added() {
    if (mounted) setState(() => _adding = false);
  }

  Future<void> _add() async {
    if (_adding) return;
    setState(() => _adding = true);
    final path = await VideoCutScreen.pickVideo(context, pick: widget.pick);
    if (path != null && mounted) await _load(path);
    _added();
  }

  Future<void> _load(String path) async {
    final player = VideoPlayerController.file(File(path));
    try {
      await player.initialize();
      final hasSound = await const VideoProbeService().hasAudioStream(path);
      if (!mounted) return unawaited(player.dispose());
      player.addListener(_onTick);
      setState(() {
        _player = player;
        _path = path;
        _hasSound = hasSound;
        final whole = player.value.duration;
        _kept = (start: Duration.zero, end: whole);
        // The middle, to show what this mode is for.
        _removed = (start: whole * (1 / 3), end: whole * (2 / 3));
      });
    } catch (error, stack) {
      unawaited(player.dispose());
      if (!mounted) return;
      showLoggedSnackBar(
        context,
        context.l10n.videoLoadError,
        error: error,
        stackTrace: stack,
      );
    }
  }

  void _onTick() {
    final player = _player;
    if (player == null || !mounted) return;
    final value = player.value;
    if (!_trimming && value.isPlaying) _playAsSaved(player, value.position);
    if (value.isPlaying != _playing) setState(() => _playing = value.isPlaying);
  }

  /// Playing shows what the saved file will: stops where the kept part ends,
  /// jumps over the removed one.
  void _playAsSaved(VideoPlayerController player, Duration at) {
    switch (_mode) {
      case VideoCutMode.keep when at >= _kept.end:
        unawaited(player.pause());
        unawaited(player.seekTo(_kept.start));
      case VideoCutMode.remove
          when !_jumping && at >= _removed.start && at < _removed.end:
        _jumping = true;
        unawaited(
          player.seekTo(_removed.end).whenComplete(() => _jumping = false),
        );
      case _:
    }
  }

  CutPart get _range => _mode == VideoCutMode.remove ? _removed : _kept;

  void _setRange(Duration start, Duration end) => setState(() {
    _changed = true;
    final range = (start: start, end: end);
    if (_mode == VideoCutMode.remove) {
      _removed = range;
    } else {
      _kept = range;
    }
  });

  /// The videos to write: each entry is one file made of its parts.
  List<List<CutPart>> _files(Duration duration) => switch (_mode) {
    VideoCutMode.keep => [
      [_kept],
    ],
    VideoCutMode.remove => [partsWithout(_removed, duration)],
    VideoCutMode.split => [
      for (final piece in piecesAt(_points, duration)) [piece],
    ],
  };

  void _togglePlay() {
    final player = _player;
    if (player == null || _saving != null) return;
    if (player.value.isPlaying) return unawaited(player.pause());
    final at = player.value.position;
    unawaited(() async {
      if (_mode == VideoCutMode.keep &&
          (at < _kept.start || at >= _kept.end - _step)) {
        await player.seekTo(_kept.start);
      }
      await player.play();
    }());
  }

  /// Moves one end by [by]; the picture follows, to see the exact cut.
  void _nudge(Duration by, {required bool start}) {
    final player = _player;
    if (player == null) return;
    final range = VideoTrimBar.clampRange(
      start ? _range.start + by : _range.start,
      start ? _range.end : _range.end + by,
      player.value.duration,
      movedStart: start,
    );
    _setRange(range.start, range.end);
    unawaited(player.pause());
    unawaited(player.seekTo(start ? range.start : range.end));
  }

  /// "EasyCut_20261228_1530_0012-0034": the part is in the name, so several
  /// from one video stay apart.
  String _nameOf(CutPart part) {
    String clock(Duration d) => formatDuration(d).replaceAll(':', '');
    return '${SaveToFileService.baseNameFor(DateTime.now())}'
        '_${clock(part.start)}-${clock(part.end)}';
  }

  Future<void> _dropWritten() async {
    final path = _written;
    _written = null;
    if (path == null) return;
    final file = File(path);
    await file.delete().catchError((_) => file);
  }

  Future<void> _save(VideoCutKind kind) async {
    final l10n = context.l10n;
    final player = _player;
    if (player == null || _saving != null) return;
    if (kind == VideoCutKind.sound && !_hasSound) {
      return showLoggedSnackBar(context, l10n.videoCutNoSound);
    }
    final files = _files(player.value.duration);
    if (files.every((parts) => cutLength(parts) < VideoTrimBar.minLength)) {
      return showLoggedSnackBar(context, l10n.splitTooShort);
    }
    final tasks = BackgroundTaskService.instance;
    if (tasks.isBusy) {
      return showLoggedSnackBar(context, l10n.backgroundTaskBusy);
    }
    await player.pause();
    // In the name: the kept or removed range, or the split's own piece.
    final names = [
      for (final parts in files)
        _nameOf(_mode == VideoCutMode.split ? parts.single : _range),
    ];
    String? place;
    if (Platform.isMacOS) {
      // Asked first, like an export: no waiting before the panel.
      const save = SaveToFileService();
      place = files.length > 1
          ? await save.pickFolder()
          : await save.pickPlace(
              baseName: names.single,
              extension: switch (kind) {
                VideoCutKind.video => VideoCutService.videoExtension,
                VideoCutKind.sound => VideoCutService.soundExtension,
              },
            );
      if (place == null) return;
    }
    if (!mounted) return;
    setState(() {
      _saving = kind;
      _savingPart = 0;
    });
    _progress.value = 0;
    final props = {
      'kind': kind.name,
      'mode': _mode.name,
      'files': files.length,
      'source_s': player.value.duration.inSeconds,
      'seconds': files
          .fold(Duration.zero, (sum, parts) => sum + cutLength(parts))
          .inSeconds,
    };
    final task = tasks.start(BackgroundTaskKind.export);
    var saved = 0;
    try {
      String? message;
      for (final (i, parts) in files.indexed) {
        await _dropWritten();
        if (!mounted) throw const VideoCutCancelled();
        setState(() => _savingPart = i);
        final path = await _service.cut(
          kind,
          path: _path,
          parts: parts,
          baseName: names[i],
          onProgress: (value) {
            final whole = (i + value) / files.length;
            tasks.progress(task, whole);
            if (mounted) _progress.value = whole;
          },
        );
        _written = path;
        if (!mounted) throw const VideoCutCancelled();
        message = await _deliver(kind, path, place, one: files.length == 1);
        saved++;
        _savedCounts.update(kind, (n) => n + 1, ifAbsent: () => 1);
      }
      tasks.finish(task);
      AnalyticsService.instance.log('video_cut_saved', props);
      if (!mounted) return;
      if (files.length > 1) {
        return showLoggedSnackBar(
          context,
          place == null
              ? l10n.videoCutPartsSaved(saved)
              : l10n.videoCutPartsSavedFiles(saved),
        );
      }
      final path = _written;
      if (message == null || path == null) return;
      showLoggedSnackBar(
        context,
        message,
        action: (
          label: l10n.share,
          onPressed: () => unawaited(ExportShareService().shareFile(path)),
        ),
      );
    } on VideoCutCancelled {
      tasks.fail(task);
      AnalyticsService.instance.log('video_cut_cancelled', {
        ...props,
        'saved': saved,
      });
      if (!mounted) return unawaited(_dropWritten());
      // Those already in the album stay there: say how many.
      if (saved > 0) {
        showLoggedSnackBar(
          context,
          l10n.videoCutPartsStopped(saved, files.length),
        );
      }
    } catch (error, stack) {
      tasks.fail(task);
      AnalyticsService.instance.log('video_cut_failed', {
        ...props,
        'saved': saved,
        ...errorProps(error),
      });
      if (!mounted) return;
      final reason = '$error'.contains('photos_permission_denied')
          ? l10n.permissionPhotosDenied
          : l10n.videoCutFailed;
      showLoggedSnackBar(
        context,
        saved == 0
            ? reason
            : '${l10n.videoCutPartsStopped(saved, files.length)} $reason',
        error: error,
        stackTrace: stack,
      );
    } finally {
      if (mounted) setState(() => _saving = null);
    }
  }

  /// Puts the file where the person finds it again. Returns what to tell
  /// them; null when the system's own sheet has asked where to put it.
  Future<String?> _deliver(
    VideoCutKind kind,
    String path,
    String? place, {
    required bool one,
  }) async {
    final l10n = context.l10n;
    if (place != null) {
      if (!one) {
        await const SaveToFileService().copyInto(place, path);
        return null;
      }
      await File(path).copy(place);
      return l10n.savedToFile;
    }
    switch (kind) {
      case VideoCutKind.video:
        await ExportSaveService().saveExportedVideo(path);
        return l10n.videoCutSaved;
      case VideoCutKind.sound:
        if (await SoundSaveService.shared.saveToMusicFolder(path)) {
          return l10n.videoCutSoundSaved;
        }
        // iPhone has no folder for sounds: the sheet offers "Save to Files".
        await ExportShareService().shareFile(path);
        return null;
    }
  }

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    final player = _player;
    return Scaffold(
      appBar: AppBar(
        leading: const CloseButton(),
        title: Text(l10n.homeCutVideo),
      ),
      body: SafeArea(
        child: Column(
          children: [
            Expanded(
              child: player == null
                  ? AddMediaCard(
                      key: const Key('video-cut-add'),
                      label: l10n.videoCutAdd,
                      busy: _adding,
                      onTap: _add,
                    )
                  : _buildPicture(player),
            ),
            Padding(
              padding: const EdgeInsets.all(AppSpace.l),
              child: _saving == null
                  ? _buildControls(player)
                  : _buildProgress(),
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildPicture(VideoPlayerController player) {
    return GestureDetector(
      onTap: _togglePlay,
      behavior: HitTestBehavior.opaque,
      child: Stack(
        alignment: Alignment.center,
        children: [
          Center(
            child: AspectRatio(
              aspectRatio: player.value.aspectRatio,
              child: VideoPlayer(player),
            ),
          ),
          if (!_playing && _saving == null)
            const DecoratedBox(
              decoration: BoxDecoration(
                color: Colors.black45,
                shape: BoxShape.circle,
              ),
              child: Padding(
                padding: EdgeInsets.all(AppSpace.m),
                child: Icon(
                  Icons.play_arrow_rounded,
                  color: Colors.white,
                  size: 40,
                ),
              ),
            ),
        ],
      ),
    );
  }

  /// Without a video the ways to cut can be looked through, each with an
  /// example, nothing else.
  Widget _buildControls(VideoPlayerController? player) {
    final l10n = context.l10n;
    final split = _mode == VideoCutMode.split;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        SegmentedButton<VideoCutMode>(
          showSelectedIcon: false,
          segments: [
            for (final (mode, label) in [
              (VideoCutMode.keep, l10n.videoCutKeep),
              (VideoCutMode.remove, l10n.videoCutRemove),
              (VideoCutMode.split, l10n.videoCutSplit),
            ])
              ButtonSegment(value: mode, label: OneLineText(label)),
          ],
          selected: {_mode},
          onSelectionChanged: (picked) {
            unawaited(player?.pause());
            setState(() => _mode = picked.single);
            _triedModes.add(_mode);
            // Right away: closing the whole app skips `video_cut_closed`.
            AnalyticsService.instance.log('video_cut_mode', {
              'mode': _mode.name,
            });
          },
        ),
        const SizedBox(height: AppSpace.s),
        Text(
          switch (_mode) {
            VideoCutMode.keep => l10n.videoCutKeepHint,
            VideoCutMode.remove => l10n.videoCutRemoveHint,
            VideoCutMode.split => l10n.videoCutSplitHint,
          },
          textAlign: TextAlign.center,
          style: AppType.caption,
        ),
        const SizedBox(height: AppSpace.m),
        if (player == null)
          // A video picked before is about to be here.
          _adding && widget.path != null
              ? _buildEmptyBar()
              : VideoCutDemo(mode: _mode)
        else if (split)
          VideoSplitPanel(
            player: player,
            videoPath: _path,
            points: _points,
            onChanged: (points) => setState(() {
              _changed = true;
              _points = points;
            }),
          )
        else
          ..._buildRange(player),
        const SizedBox(height: AppSpace.l),
        Row(
          children: [
            // One sound per piece would be a share sheet per piece.
            if (!split) ...[
              Expanded(
                child: OutlinedButton.icon(
                  key: const Key('video-cut-sound'),
                  onPressed: player == null
                      ? null
                      : () => _save(VideoCutKind.sound),
                  icon: const Icon(Icons.music_note_rounded, size: 20),
                  label: OneLineText(l10n.videoCutSound),
                ),
              ),
              const SizedBox(width: AppSpace.m),
            ],
            Expanded(
              child: FilledButton.icon(
                key: const Key('video-cut-save'),
                onPressed: player == null || (split && _points.isEmpty)
                    ? null
                    : () => _save(VideoCutKind.video),
                icon: const Icon(Icons.content_cut_rounded, size: 20),
                label: OneLineText(
                  split && _points.isNotEmpty
                      ? l10n.videoCutSaveParts(_points.length + 1)
                      : l10n.videoCutSave,
                ),
              ),
            ),
          ],
        ),
      ],
    );
  }

  /// Place of the bar until the video is loaded.
  Widget _buildEmptyBar() => Container(
    height: 56,
    decoration: BoxDecoration(
      color: AppTheme.surface,
      borderRadius: BorderRadius.circular(AppRadius.s),
    ),
  );

  /// The bar with the picked range, and its ends to the tenth of a second.
  List<Widget> _buildRange(VideoPlayerController player) {
    final l10n = context.l10n;
    final result = _files(player.value.duration).single;
    return [
      VideoTrimBar(
        key: const Key('video-cut-trim'),
        player: player,
        videoPath: _path,
        start: _range.start,
        end: _range.end,
        removes: _mode == VideoCutMode.remove,
        onChanged: _setRange,
        onHandleDragStart: () {
          _trimming = true;
          unawaited(player.pause());
        },
        onHandleDragEnd: ({required startHandle}) => _trimming = false,
      ),
      const SizedBox(height: AppSpace.m),
      Row(
        children: [
          Expanded(child: _buildEnd(l10n.videoCutStart, start: true)),
          // Length of the video this makes.
          Text(
            formatDurationTenths(cutLength(result)),
            key: const Key('video-cut-length'),
            style: AppType.headline,
          ),
          Expanded(child: _buildEnd(l10n.videoCutEnd, start: false)),
        ],
      ),
    ];
  }

  /// One end of the part: its time, and steps finer than a finger on the bar.
  Widget _buildEnd(String label, {required bool start}) {
    final l10n = context.l10n;
    return Column(
      children: [
        Text(label, style: AppType.caption),
        Row(
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            RepeatIconButton(
              icon: Icons.remove_rounded,
              tooltip: l10n.videoCutEarlier,
              onPressed: () => _nudge(-_step, start: start),
            ),
            Flexible(
              child: OneLineText(
                formatDurationTenths(start ? _range.start : _range.end),
                style: AppType.body,
              ),
            ),
            RepeatIconButton(
              icon: Icons.add_rounded,
              tooltip: l10n.videoCutLater,
              onPressed: () => _nudge(_step, start: start),
            ),
          ],
        ),
      ],
    );
  }

  Widget _buildProgress() {
    final l10n = context.l10n;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Text(
          _saving == VideoCutKind.sound
              ? l10n.videoCutSoundBusy
              : _mode == VideoCutMode.split
              ? l10n.videoCutPartBusy(_savingPart + 1, _points.length + 1)
              : l10n.videoCutVideoBusy,
          textAlign: TextAlign.center,
          style: AppType.body,
        ),
        const SizedBox(height: AppSpace.m),
        ValueListenableBuilder(
          valueListenable: _progress,
          builder: (_, value, _) => LinearProgressIndicator(value: value),
        ),
        const SizedBox(height: AppSpace.s),
        TextButton(
          onPressed: () => unawaited(_service.cancel()),
          child: Text(l10n.cancel),
        ),
      ],
    );
  }
}

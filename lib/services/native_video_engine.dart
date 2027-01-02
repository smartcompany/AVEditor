import 'dart:async';
import 'dart:io';

import 'package:aveditor/models/applied_transition.dart';
import 'package:aveditor/models/clip_segment.dart';
import 'package:aveditor/models/video_project.dart';
import 'package:aveditor/services/composition_segments.dart';
import 'package:aveditor/utils/clip_segment_ops.dart';
import 'package:aveditor/utils/music_timeline_ops.dart';
import 'package:aveditor/services/export_service.dart';
import 'package:aveditor/services/transition_engine.dart';
import 'package:aveditor/utils/debug_agent_log.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/scheduler.dart';
import 'package:flutter/services.dart';
import 'package:flutter/widgets.dart';

/// Flutter ↔ platform video engine.
///
/// Timeline playback and album export share one packed segment plan.
/// iOS draws it with AVVideoCompositing; Android with libaveditor_engine
/// (MediaCodec + GLES + own clock). No second transition model per platform.
class NativeVideoEngine {
  NativeVideoEngine._();

  static final NativeVideoEngine instance = NativeVideoEngine._();

  static const _channel = MethodChannel(
    'com.smartcompany.aveditor/native_video_engine',
  );
  static const _events = EventChannel(
    'com.smartcompany.aveditor/native_video_engine/events',
  );

  static const _opacityOnlyXfades = {
    'fade',
    'dissolve',
    'fadeblack',
    'fadewhite',
  };

  /// Slide / push / cover conveyor effects in the native GPU path.
  static const supportedEffects = {
    'slideleft',
    'slideright',
    'slideup',
    'slidedown',
    'coverleft',
    'coverright',
    'coverup',
    'coverdown',
    'pushleft',
    'pushright',
    'pushup',
    'pushdown',
  };

  int? _textureId;
  StreamSubscription<dynamic>? _eventSub;
  int _generation = 0;
  Future<void> _gate = Future<void>.value();
  final _positionController = StreamController<Duration>.broadcast();
  final _playingController = StreamController<bool>.broadcast();
  var _active = false;
  var _timelineActive = false;
  var _playing = false;
  var _hasFrame = false;
  var _previewWidth = 720;
  var _previewHeight = 1280;
  double? _sourceAspect;
  Duration _position = Duration.zero;
  Duration _duration = Duration.zero;

  int? get textureId => _textureId;
  int get generation => _generation;

  /// Invalidates any editor that still holds the previous generation.
  int claim() {
    _generation += 1;
    return _generation;
  }

  Future<T> _exclusive<T>(Future<T> Function() action) {
    final run = _gate.then((_) => action());
    _gate = run.then((_) {}, onError: (_, _) {});
    return run;
  }

  /// Drops the current player only when [generation] is still the owner.
  Future<void> release(int generation) {
    return _exclusive(() async {
      if (generation != _generation) return;
      await _disposePlayer();
    });
  }

  bool get isActive => _active;
  bool get isTimelineActive => _timelineActive && _active;
  bool get isPlaying => _playing;
  bool get hasFrame => _hasFrame;
  int get previewWidth => _previewWidth;
  int get previewHeight => _previewHeight;

  /// Width / height of the clip the Original canvas follows, while a timeline
  /// is prepared. The preview has another shape when the user chose a ratio.
  double? get sourceAspect => _sourceAspect;
  Duration get position => _position;
  Duration get duration => _duration;
  Stream<Duration> get positionStream => _positionController.stream;
  Stream<bool> get playingStream => _playingController.stream;

  bool get isPlatformSupported =>
      !kIsWeb && (Platform.isIOS || Platform.isMacOS || Platform.isAndroid);

  /// Non-opacity transition (candidate for native engine).
  static bool isSpatialPreview(AppliedTransition? applied) {
    if (applied == null || applied.isNone) return false;
    final name = TransitionEngine.instance
        .effectNameFor(applied)
        ?.toLowerCase();
    if (name == null || name.isEmpty) return false;
    return !_opacityOnlyXfades.contains(name);
  }

  /// True when the shared composition plan can draw [applied].
  /// Same rule on iOS and Android. Playback uses [prepareTimeline].
  static bool supports(AppliedTransition? applied) {
    if (!instance.isPlatformSupported) return false;
    if (applied == null || applied.isNone) return false;
    final item = TransitionEngine.instance.plan(applied).definition;
    return item != null && ExportService.exportVisualFor(item) != null;
  }

  Future<int?> prepareTimeline({
    required String sourcePath,
    required List<ClipSegment> segments,
    VideoProject? project,
    bool ffmpegPlayer = false,
  }) {
    return _exclusive(
      () => _prepareTimeline(
        sourcePath: sourcePath,
        segments: segments,
        project: project,
        ffmpegPlayer: ffmpegPlayer,
      ),
    );
  }

  Future<int?> _prepareTimeline({
    required String sourcePath,
    required List<ClipSegment> segments,
    VideoProject? project,
    bool ffmpegPlayer = false,
  }) async {
    if (!isPlatformSupported) return null;
    if (segments.isEmpty) {
      // Empty picture track — drop any leftover texture instead of calling
      // native with a missing timeline.
      await _disposePlayer();
      return null;
    }
    final encoded = encodeCompositionSegments(
      segments,
      project: project,
      fallbackSourcePath: sourcePath,
    );
    if (encoded.isEmpty) {
      await _disposePlayer();
      return null;
    }
    if (kDebugMode) {
      final brief = encoded
          .map(
            (s) =>
                '${s['startMs']}-${s['endMs']} td=${s['transitionDurationMs']} ${s['transitionEffect']}',
          )
          .join(' | ');
      debugPrint('prepareTimeline segments: $brief');
    }
    // Video ∪ music ∪ text. Past picture is black on native (same as export).
    final requestedDuration = project == null
        ? exportTimelineDuration(segments)
        : projectSequenceDuration(
            segments: segments,
            sourceDuration: project.duration,
            musicTracks: project.musicTracks,
            overlays: project.overlays,
          );
    final keepPlayer = _timelineActive && _textureId != null;
    if (!keepPlayer) await _disposePlayer();
    try {
      final result = await _channel
          .invokeMapMethod<String, dynamic>('prepareTimeline', {
            'sourcePath': sourcePath,
            'segments': encoded,
            'ffmpegPlayer': ffmpegPlayer,
            'durationMs': requestedDuration.inMilliseconds,
          });
      final textureId = result?['textureId'] as int?;
      if (textureId == null) return null;
      _previewWidth = result?['width'] as int? ?? _previewWidth;
      _previewHeight = result?['height'] as int? ?? _previewHeight;
      _sourceAspect = (result?['sourceAspect'] as num?)?.toDouble();
      final durationMs = result?['durationMs'] as int?;
      if (durationMs != null && durationMs > 0) {
        final platform = Duration(milliseconds: durationMs);
        _duration = platform > requestedDuration ? platform : requestedDuration;
      } else {
        _duration = requestedDuration;
      }
      _active = true;
      _timelineActive = true;
      _ensureEventListening();
      if (keepPlayer && textureId == _textureId) return _textureId;
      _textureId = textureId;
      _position = Duration.zero;
      _playing = false;
      _hasFrame = false;
      return textureId;
    } on PlatformException catch (e, st) {
      if (kDebugMode) {
        debugPrint('NativeVideoEngine.prepareTimeline failed: $e\n$st');
      }
      if (!keepPlayer) await _disposePlayer();
      return null;
    }
  }

  Future<void> play() async {
    if (!_active) {
      debugPrint('NativeVideoEngine.play skipped inactive');
      return;
    }
    // Optimistic so the transport icon flips before the platform round-trip.
    _playing = true;
    if (!_playingController.isClosed) _playingController.add(true);
    try {
      // Dual-seq CompositionPlayer on emulator can sit in BUFFERING >4s after scrub.
      final result = await _channel
          .invokeMapMethod<String, dynamic>('play')
          .timeout(const Duration(seconds: 8));
      debugPrint('NativeVideoEngine.play result $result');
      // #region agent log
      debugAgentLog(
        'native_video_engine.dart:play',
        'play.snapshot',
        hypothesisId: 'F,G',
        data: {
          'state': result?['state'],
          'pos': result?['pos'],
          'playWhenReady': result?['playWhenReady'],
          'isPlaying': result?['isPlaying'],
          'error': result?['error'],
        },
      );
      // #endregion
    } on PlatformException catch (e, st) {
      _playing = false;
      if (!_playingController.isClosed) _playingController.add(false);
      debugPrint('NativeVideoEngine.play failed: ${e.code} ${e.message}\n$st');
      // #region agent log
      debugAgentLog(
        'native_video_engine.dart:play',
        'play.fail',
        hypothesisId: 'B',
        data: {'kind': 'platform', 'detail': '${e.code} ${e.message}'},
      );
      // #endregion
    } on TimeoutException catch (e, st) {
      debugPrint('NativeVideoEngine.play timeout: $e\n$st');
      // #region agent log
      debugAgentLog(
        'native_video_engine.dart:play',
        'play.fail',
        hypothesisId: 'B',
        data: {'kind': 'timeout', 'detail': e.toString()},
      );
      // #endregion
      // Keep optimistic playing; native may still have started.
    }
  }

  /// Closes the timeline preview (no decoders, no sound; its last frame stays
  /// on screen) during an export, or while a screen on top of the editor
  /// (share, YouTube/TikTok upload) plays video with its own players: phones
  /// have only a few decoders. False opens it again, paused at the same place.
  Future<void> holdPreviewDecoders(bool hold) async {
    if (!isPlatformSupported) return;
    try {
      await _channel.invokeMethod<void>('holdPreviewDecoders', {'hold': hold});
    } catch (e) {
      debugPrint('NativeVideoEngine.holdPreviewDecoders failed: $e');
    }
  }

  Future<void> pause() async {
    if (!_active) return;
    _playing = false;
    if (!_playingController.isClosed) _playingController.add(false);
    await _channel.invokeMethod<void>('pause');
  }

  /// Timeline preview master volume (0..1). Source-clip envelope is applied
  /// in Flutter and pushed here while the native player owns audible audio.
  Future<void> setVolume(double volume) async {
    if (!_active) return;
    final v = volume.clamp(0.0, 1.0);
    try {
      await _channel.invokeMethod<void>('setVolume', {'volume': v});
    } catch (e) {
      debugPrint('NativeVideoEngine.setVolume failed: $e');
    }
  }

  Future<void> seek(Duration position, {bool resume = false}) async {
    if (!_active) return;
    final ms = _clampPositionMs(position.inMilliseconds);
    await _seekLatest(ms);
    if (resume) await play();
  }

  int? _queuedSeekMs;
  Completer<void>? _queuedSeek;
  bool _seekInFlight = false;

  /// A drag sends a seek per frame. Only one goes over the channel at a time;
  /// while it is in flight newer targets replace each other and the last one
  /// is sent next, so the decoder is never handed a backlog of stale seeks.
  Future<void> _seekLatest(int ms) {
    if (_seekInFlight) {
      _queuedSeekMs = ms;
      return (_queuedSeek ??= Completer<void>()).future;
    }
    _seekInFlight = true;
    return _sendSeek(ms);
  }

  Future<void> _sendSeek(int ms) async {
    try {
      await _channel.invokeMethod<void>('seek', {'positionMs': ms});
      _position = Duration(milliseconds: ms);
      if (!_positionController.isClosed) _positionController.add(_position);
    } finally {
      final next = _queuedSeekMs;
      final waiter = _queuedSeek;
      _queuedSeekMs = null;
      _queuedSeek = null;
      if (next == null || !_active) {
        _seekInFlight = false;
        waiter?.complete();
      } else {
        unawaited(
          _sendSeek(next).then(
            (_) => waiter?.complete(),
            onError: (Object e, StackTrace st) => waiter?.completeError(e, st),
          ),
        );
      }
    }
  }

  /// Decode and publish one composited frame before showing the Texture.
  Future<bool> preroll(Duration position) async {
    if (!_active) return false;
    final ms = _clampPositionMs(position.inMilliseconds);
    try {
      final ready = await _channel.invokeMethod<bool>('preroll', {
        'positionMs': ms,
      });
      if (ready == true) {
        _hasFrame = true;
        _position = Duration(milliseconds: ms);
        if (!_positionController.isClosed) _positionController.add(_position);
      }
      return _hasFrame;
    } on PlatformException catch (e, st) {
      if (kDebugMode) {
        debugPrint('NativeVideoEngine.preroll failed: $e\n$st');
      }
      return _hasFrame;
    }
  }

  int _clampPositionMs(int ms) {
    if (_duration <= Duration.zero) {
      // Duration not reported yet — never clamp the target down to 0.
      return ms < 0 ? 0 : ms;
    }
    return ms.clamp(0, _duration.inMilliseconds);
  }

  Future<void> dispose() {
    return _exclusive(_disposePlayer);
  }

  Future<void> _disposePlayer() async {
    if (_active || _textureId != null) {
      try {
        await _channel.invokeMethod<void>('dispose');
      } catch (_) {}
    }
    _textureId = null;
    _active = false;
    _timelineActive = false;
    _playing = false;
    _hasFrame = false;
    _previewWidth = 720;
    _previewHeight = 1280;
    _sourceAspect = null;
    _position = Duration.zero;
    _duration = Duration.zero;
  }

  bool _positionFlushScheduled = false;

  /// Native sends a position every frame; each one rebuilds the editor. On a
  /// busy device (first load: thumbnails, waveforms) they queue up, the
  /// timeline lags the picture and keeps moving after pause while the queue
  /// drains. Hand listeners at most the latest position once per frame.
  void _schedulePositionFlush() {
    if (_positionFlushScheduled) return;
    _positionFlushScheduled = true;
    SchedulerBinding.instance.scheduleFrameCallback((_) {
      _positionFlushScheduled = false;
      if (!_positionController.isClosed) _positionController.add(_position);
    });
    SchedulerBinding.instance.scheduleFrame();
  }

  void _onEvent(dynamic event) {
    if (event is! Map) return;
    final map = Map<String, dynamic>.from(event);
    final type = map['type'] as String?;
    // #region agent log
    if (type == 'debugAgent') {
      final data = map['data'];
      debugAgentLog(
        map['location'] as String? ?? 'native',
        map['message'] as String? ?? 'event',
        hypothesisId: map['hypothesisId'] as String? ?? '',
        runId: map['runId'] as String? ?? 'pre',
        data: data is Map
            ? Map<String, Object?>.from(
                data.map((k, v) => MapEntry(k.toString(), v)),
              )
            : const {},
      );
      return;
    }
    // #endregion
    if (type == 'position') {
      final ms = map['positionMs'] as int? ?? 0;
      _position = Duration(milliseconds: ms);
      _schedulePositionFlush();
      return;
    }
    if (type == 'playing') {
      _playing = map['playing'] as bool? ?? false;
      if (!_playingController.isClosed) _playingController.add(_playing);
      return;
    }
    if (type == 'completed') {
      _playing = false;
      _position = _duration;
      if (!_playingController.isClosed) _playingController.add(false);
      if (!_positionController.isClosed) _positionController.add(_position);
      return;
    }
    if (type == 'exportProgress') {
      final p = (map['progress'] as num?)?.toDouble() ?? 0;
      _exportProgress?.call(p.clamp(0.0, 1.0));
    }
  }

  void Function(double progress)? _exportProgress;

  void _ensureEventListening() {
    if (_eventSub != null) return;
    _eventSub = _events.receiveBroadcastStream().listen(_onEvent);
  }

  /// Probe duration / size / audio via AVFoundation or Media3 — not FFprobe.
  /// [format] (iOS, Mac): files with the same one share a decoder in an export.
  Future<
    ({
      bool hasAudio,
      Duration? duration,
      int width,
      int height,
      double? fps,
      String? format,
    })
  >
  probe(String path) async {
    final result = await _channel.invokeMapMethod<String, dynamic>('probe', {
      'path': path,
    });
    if (result == null) {
      return (
        hasAudio: false,
        duration: null,
        width: 1080,
        height: 1920,
        fps: null,
        format: null,
      );
    }
    final durationMs = result['durationMs'] as int?;
    final fps = result['fps'] as double?;
    return (
      hasAudio: result['hasAudio'] as bool? ?? false,
      duration: durationMs == null ? null : Duration(milliseconds: durationMs),
      width: result['width'] as int? ?? 1080,
      height: result['height'] as int? ?? 1920,
      fps: fps == null || fps <= 0 ? null : fps,
      format: result['format'] as String?,
    );
  }

  /// Decode mono PCM peaks on-device (ExtAudioFile / MediaCodec).
  Future<({List<double> peaks, Duration duration})?> decodeWaveform(
    String path, {
    int peakCount = 240,
  }) async {
    final result = await _channel.invokeMapMethod<String, dynamic>(
      'decodeWaveform',
      {'path': path, 'peakCount': peakCount},
    );
    if (result == null) return null;
    final raw = result['peaks'];
    if (raw is! List || raw.isEmpty) return null;
    final peaks = raw.map((e) => (e as num).toDouble()).toList(growable: false);
    if (peaks.isEmpty) return null;
    final durationMs = result['durationMs'] as int? ?? 0;
    return (peaks: peaks, duration: Duration(milliseconds: durationMs));
  }

  /// Length that [decodeWaveform] spreads its peaks over. Android takes it
  /// from the file; elsewhere only the decoder knows it.
  Future<Duration?> waveformLength(String path) async => Platform.isAndroid
      ? (await probe(path)).duration
      : (await decodeWaveform(path, peakCount: 1))?.duration;

  /// JPEG stills for many [timesMs] from one native decoder session.
  ///
  /// [exact] false snaps each time to the keyframe at/before it (filmstrips:
  /// one keyframe decode per tile). Entries are null where a tile failed;
  /// the whole call returns null when the platform path is unavailable.
  Future<List<Uint8List?>?> grabFrames(
    String path,
    List<int> timesMs, {
    int maxWidth = 0,
    int maxHeight = 0,
    int quality = 70,
    bool exact = false,
  }) async {
    if (!isPlatformSupported || timesMs.isEmpty) return null;
    try {
      final raw = await _channel.invokeListMethod<Object?>('grabFrames', {
        'path': path,
        'timesMs': timesMs,
        'maxWidth': maxWidth,
        'maxHeight': maxHeight,
        'quality': quality,
        'exact': exact,
      });
      if (raw == null || raw.length != timesMs.length) return null;
      return [
        for (final item in raw)
          item is Uint8List && item.isNotEmpty ? item : null,
      ];
    } catch (error) {
      debugPrint('[NativeVideoEngine] grabFrames failed: $error');
      return null;
    }
  }

  /// Counts [cancelExport] calls: one may come while no export runs natively,
  /// between two tries.
  var exportCancels = 0;

  /// Stops the in-flight encode. The pending [export] future then fails.
  Future<void> cancelExport() async {
    exportCancels++;
    if (!isPlatformSupported) return;
    try {
      await _channel.invokeMethod<void>('cancelExport');
    } catch (error, stack) {
      debugPrint('NativeVideoEngine.cancelExport failed: $error\n$stack');
    }
  }

  /// Export with the OS encoder (VideoToolbox / MediaCodec via Media3).
  Future<String> export({
    required Map<String, dynamic> request,
    void Function(double progress)? onProgress,
  }) async {
    if (!isPlatformSupported) {
      throw StateError('Native export requires iOS or Android');
    }
    _exportProgress = onProgress;
    _ensureEventListening();
    final watch = Stopwatch()..start();
    final mode = request['streamCopy'] == true ? 'passthrough' : 'reencode';
    final overlays = (request['overlays'] as List?)?.length ?? 0;
    try {
      debugPrint(
        'NativeVideoEngine.export start segments='
        '${(request['segments'] as List?)?.length ?? 0} '
        'durationMs=${request['durationMs']} '
        'mode=$mode overlays=$overlays '
        '${request['width']}x${request['height']}',
      );
      final result = await _channel.invokeMapMethod<String, dynamic>(
        'export',
        request,
      );
      final path = result?['outputPath'] as String?;
      if (path == null || path.isEmpty) {
        throw StateError('Native export returned no output');
      }
      debugPrint('NativeVideoEngine.export done ${_elapsed(watch)} path=$path');
      return path;
    } catch (error, stack) {
      if ('$error'.contains('export_cancelled')) {
        debugPrint('NativeVideoEngine.export cancelled ${_elapsed(watch)}');
      } else {
        debugPrint(
          'NativeVideoEngine.export failed ${_elapsed(watch)}: $error\n$stack',
        );
      }
      rethrow;
    } finally {
      _exportProgress = null;
    }
  }

  Widget buildPreview({BoxFit fit = BoxFit.contain}) {
    final id = _textureId;
    if (!_active || id == null) {
      return const ColoredBox(color: Color(0xFF000000));
    }
    return FittedBox(
      fit: fit,
      child: SizedBox(
        width: _previewWidth.toDouble(),
        height: _previewHeight.toDouble(),
        child: Texture(textureId: id),
      ),
    );
  }

  String _elapsed(Stopwatch watch) {
    final ms = watch.elapsedMilliseconds;
    if (ms < 1000) return '${ms}ms';
    return '${(ms / 1000).toStringAsFixed(1)}s';
  }
}

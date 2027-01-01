import 'package:aveditor/models/canvas_ratio.dart';
import 'dart:async';
import 'dart:convert';
import 'dart:io';
import 'dart:ui';

import 'package:aveditor/models/auto_cut_theme.dart';
import 'package:aveditor/models/beat_hit.dart';
import 'package:aveditor/models/clip_segment.dart';
import 'package:aveditor/models/media_asset.dart';
import 'package:aveditor/models/project_music.dart';
import 'package:aveditor/models/text_overlay.dart';
import 'package:aveditor/models/video_effect.dart';
import 'package:aveditor/models/video_project.dart';
import 'package:aveditor/models/voice_ducking.dart';
import 'package:aveditor/services/all_in_one/all_in_one_footage.dart';
import 'package:aveditor/services/all_in_one/all_in_one_layout.dart';
import 'package:aveditor/services/all_in_one/all_in_one_options.dart';
import 'package:aveditor/services/all_in_one/all_in_one_plan.dart';
import 'package:aveditor/services/all_in_one/all_in_one_texts.dart';
import 'package:aveditor/services/auto_caption_service.dart';
import 'package:aveditor/services/auto_cut/ai_cut_footage.dart';
import 'package:aveditor/services/auto_cut/auto_cut_service.dart';
import 'package:aveditor/services/auto_cut/auto_cut_theme_service.dart';
import 'package:aveditor/services/background_catalog_service.dart';
import 'package:aveditor/services/music_storage_service.dart';
import 'package:aveditor/services/narration_service.dart';
import 'package:aveditor/services/scene_clip_service.dart';
import 'package:aveditor/utils/caption_range.dart';
import 'package:aveditor/utils/timeline_math.dart';
import 'package:aveditor/widgets/overlay_fonts.dart';
import 'package:flutter/foundation.dart';
import 'package:http/http.dart' as http;
import 'package:path/path.dart' as p;
import 'package:path_provider/path_provider.dart';
import 'package:uuid/uuid.dart';

/// Credit id (the dashboard "크레딧 · AI" tab sets its cost).
const allInOneFeatureId = 'all_in_one';

/// What a run is busy with, in this order.
enum AllInOnePhase { looking, listening, planning, speaking, finishing }

/// Sound of a run without speech in the clips, and of one with it: people are
/// not made quieter by the music, so it stays low from the start.
const _musicVolume = 0.85;
const _musicUnderTalk = 0.2;
const _musicFadeOut = Duration(milliseconds: 1500);

/// The title is read before the first caption comes.
const _titleLead = Duration(milliseconds: 1500);

/// The closing: how long it stays at least, when its words come, once the
/// transition is over, and how long it stays after they were read.
const _closingLength = Duration(seconds: 4);
const _closingTextAt = Duration(milliseconds: 500);
const _closingRest = Duration(seconds: 1);

/// More of the moving background than the closing shows: for a voice slower
/// than thought, and to pull the clip longer by hand.
const _closingSpare = Duration(seconds: 2);

/// The finished video, ready to be put on the timeline.
class AllInOneEdit {
  const AllInOneEdit({
    required this.themeId,
    required this.assets,
    required this.segments,
    required this.overlays,
    required this.audio,
    required this.look,
    required this.madeIds,
    required this.captionCount,
    required this.hasCaptionList,
    required this.missesMusic,
    required this.missesVoice,
    required this.missesSpeech,
    this.canvas,
  });

  final String themeId;

  /// Files it brings along: the background of the closing, if it has one.
  final List<MediaAsset> assets;
  final List<ClipSegment> segments;
  final List<TextOverlay> overlays;
  final List<ProjectMusic> audio;
  final VideoLook? look;

  /// For [VideoProject.allInOneIds].
  final Set<String> madeIds;
  final int captionCount;

  /// Several captions, of what is seen or said, share a timeline lane.
  final bool hasCaptionList;

  /// Wanted but not to be had.
  final bool missesMusic;
  final bool missesVoice;

  /// Whether anybody speaks could not be found out: neither captions of that
  /// nor a voice are in it.
  final bool missesSpeech;

  /// The new frame; null = as it was.
  final CanvasRatio? canvas;

  /// Puts it on [project]'s timeline in place of what is there.
  void applyTo(VideoProject project) {
    project.mediaAssets.addAll(assets);
    project.segments
      ..clear()
      ..addAll(segments);
    project.overlays
      ..clear()
      ..addAll(overlays);
    project.musicTracks
      ..clear()
      ..addAll(audio);
    project.look = look;
    project.canvas = canvas ?? project.canvas;
    project.allInOneIds.addAll(madeIds);
    project.duration = segments.fold(
      Duration.zero,
      (sum, segment) => sum + segment.duration,
    );
    project.touch();
  }
}

/// Makes a finished video of what is on a timeline: the AI picks the shots
/// and writes title, captions and sound words; music, voice and transitions
/// are added to it. What the user put on the timeline stays. The project is
/// only read.
class AllInOneService {
  AllInOneService({AutoCutService? cuts, MusicStorageService? music})
    : _cuts = cuts ?? AutoCutService(),
      _music = music ?? MusicStorageService();

  final AutoCutService _cuts;
  final MusicStorageService _music;

  http.Client? _client;
  bool _cancelled = false;
  bool _asked = false;
  bool _planned = false;

  /// The paid part was asked for; stopping it now does not stop the server.
  bool get asked => _asked;

  /// It gave its answer: the server keeps what it was paid.
  bool get planned => _planned;

  /// Stops a running [make]; its result is not wanted any more.
  void cancel() {
    _cancelled = true;
    _client?.close();
    AutoCaptionService.instance.cancel();
    NarrationService.instance.cancel();
  }

  void _checkCancel() {
    if (_cancelled) throw const AutoCaptionCancelled();
  }

  /// [locale] is the language to write in, [frameHeight] that of the video in
  /// overlay units. [paid] completes when an ad has paid for it: the part that
  /// costs waits for that. Throws [AutoCaptionException] or [AutoCaptionCancelled].
  Future<AllInOneEdit> make(
    VideoProject project, {
    required AllInOneOptions options,
    required List<AutoCutTheme> themes,
    required Locale locale,
    required String paidWith,
    required Future<void> paid,
    required double frameHeight,
    required void Function(AllInOnePhase phase, double? progress) onProgress,
  }) async {
    _cancelled = false;
    _asked = false;
    _planned = false;
    // Its list is there by the time the closing needs it.
    if (options.closing) {
      BackgroundCatalogService.instance.ensureInitialized().ignore();
    }
    final source = _heardAsBefore(project);
    onProgress(AllInOnePhase.looking, 0);
    final pieces = await _choosePieces(source, options.wish, onProgress);
    final sent = sentClips(source, pieces);
    if (sent.isEmpty) throw const AutoCaptionException('scene_unreadable');
    final joined = projectOf(source, [
      for (final clip in sent) clip.part(clip.range.start, clip.range.end),
    ]);
    // Both only read the files: side by side they take half as long.
    final listening = _listen(joined, locale)..ignore();
    final clip = await _pictures(joined, (v) {
      onProgress(AllInOnePhase.looking, 0.5 + v / 2);
    });
    onProgress(AllInOnePhase.listening, null);
    final speech = await listening;
    _checkCancel();

    onProgress(AllInOnePhase.planning, null);
    await paid;
    _checkCancel();
    _asked = true;
    final plan = await _plan(
      clip,
      sent,
      speech ?? const [],
      options: options,
      themes: themes,
      locale: locale,
      paidWith: paidWith,
    );
    _planned = true;
    return _build(
      source,
      plan,
      sent,
      speech,
      options: options,
      frameHeight: frameHeight,
      onProgress: onProgress,
    );
  }

  /// [project] with the clips an earlier run turned down at full volume: only
  /// those the user muted are to stay silent.
  VideoProject _heardAsBefore(VideoProject project) => project.copyWith(
    segments: [
      for (final segment in project.segments)
        project.allInOneIds.contains(segment.id)
            ? segment.copyWith(volume: 1)
            : segment,
    ],
  );

  /// Everything, or the best parts of footage that is too long to be shown.
  Future<List<AiCutPiece>> _choosePieces(
    VideoProject project,
    String wish,
    void Function(AllInOnePhase phase, double? progress) onProgress,
  ) async {
    final footage = allInOneFootage(project);
    final stretches = overviewStretches(footage);
    final wanted = wantedStretches(stretches, videoRoom(footage));
    if (wanted == 0 || wanted >= stretches.length) {
      return closeUpPieces(footage, stretches: stretches, moments: null);
    }
    List<int>? moments;
    try {
      final overview = await _pictures(
        projectOf(project, overviewClips(project, stretches)),
        (v) => onProgress(AllInOnePhase.looking, v / 2),
      );
      final data = await _post('all-in-one-overview', {
        'video': base64Encode(overview.bytes),
        'frameSeconds': SceneClipService.frameSpacing.inSeconds,
        'pictures': stretches.length,
        'wanted': wanted,
        'wish': wish,
      }, paidWith: 'run');
      if (data['moments'] case final List<dynamic> list) {
        moments = list.whereType<int>().toList();
      }
    } on AutoCaptionException catch (error) {
      // Parts from all over do as well as nothing better is known.
      debugPrint('[AllInOne] overview failed: $error');
    }
    _checkCancel();
    return closeUpPieces(footage, stretches: stretches, moments: moments);
  }

  Future<SceneClip> _pictures(
    VideoProject project,
    void Function(double progress) onProgress,
  ) async {
    final clip = await SceneClipService.instance.build(
      project,
      onProgress: onProgress,
      cancelled: () => _cancelled,
    );
    _checkCancel();
    if (clip == null) throw const AutoCaptionException('scene_unreadable');
    return clip;
  }

  /// What is said in the clips of [joined]; empty when nothing is, null when
  /// it could not be made out: the video is worth having without it.
  ///
  /// Only the language of the app counts, and that of the phone where the app
  /// is not translated into it: other people's talk is no caption.
  Future<List<CaptionCue>?> _listen(VideoProject joined, Locale locale) async {
    try {
      return await AutoCaptionService.instance.generate(
        joined,
        skipMuted: true,
        language: 'auto',
        keepLanguages: {
          locale.languageCode,
          PlatformDispatcher.instance.locale.languageCode,
        },
        paidWith: 'run',
        payLength: AutoCaptionService.speechDuration(joined),
        onProgress: (_, _) {},
      );
    } on AutoCaptionException catch (error) {
      // Clips played very fast hold more sound than one run takes; nobody
      // can be understood in them anyway.
      if (error.code == 'no_speech' || error.code == 'too_long') {
        return const [];
      }
      if (error.code == 'transcribe_failed' || error.code == 'rate_limited') {
        debugPrint('[AllInOne] listening failed: $error');
        return null;
      }
      rethrow;
    }
  }

  Future<AllInOnePlan> _plan(
    SceneClip clip,
    List<SentClip> sent,
    List<CaptionCue> speech, {
    required AllInOneOptions options,
    required List<AutoCutTheme> themes,
    required Locale locale,
    required String paidWith,
  }) async {
    double seconds(Duration value) => value.inMilliseconds / 1000;
    final data = await _post('all-in-one', {
      'video': base64Encode(clip.bytes),
      'seconds': seconds(clip.duration),
      'frameSeconds': SceneClipService.frameSpacing.inSeconds,
      'language': locale.languageCode,
      'clips': [
        for (final one in sent)
          '${one.isImage ? 'p' : 'v'}'
              '${seconds(one.range.length).toStringAsFixed(3)}',
      ].join(','),
      'themes': [for (final theme in themes) theme.id],
      'speech': [
        for (final cue in speech)
          {
            'start': seconds(cue.start),
            'end': seconds(cue.end),
            'text': cue.text,
          },
      ],
      'captions': options.captions,
      'soundWords': options.soundWords,
      'closing': options.closing,
      'wish': options.wish,
    }, paidWith: paidWith);
    final plan = AllInOnePlan.tryParse(data, themes: themes);
    if (plan == null) throw const AutoCaptionException('transcribe_failed');
    return plan;
  }

  Future<Map<String, dynamic>> _post(
    String action,
    Map<String, Object?> body, {
    required String paidWith,
  }) async {
    _checkCancel();
    final client = AutoCaptionService.newClient();
    _client = client;
    try {
      return await AutoCaptionService.instance.postJson(
        client,
        action,
        body,
        headers: {'x-pay': paidWith},
      );
    } on AutoCaptionException {
      // [cancel] closes the client under a running request.
      _checkCancel();
      rethrow;
    } finally {
      _client = null;
      client.close();
    }
  }

  Future<AllInOneEdit> _build(
    VideoProject project,
    AllInOnePlan plan,
    List<SentClip> sent,
    List<CaptionCue>? speech, {
    required AllInOneOptions options,
    required double frameHeight,
    required void Function(AllInOnePhase phase, double? progress) onProgress,
  }) async {
    final shots = placeShots(plan.shots, sent);
    if (shots.isEmpty) throw const AutoCaptionException('transcribe_failed');
    final total = shots.last.end;
    final ending = project.endsWithEnding ? project.segments.last : null;
    final made = project.allInOneIds;
    final closing = options.closing ? plan.closing : null;
    final closingLength = _longer(
      _closingLength,
      _closingTextAt +
          (closing == null || !options.speaks
              ? Duration.zero
              : _readingTime(closing.text)) +
          _closingRest,
    );
    final backgroundComing = closing == null
        ? null
        : _background(
            project,
            closing.backgroundId,
            frameHeight,
            closingLength + _closingSpare,
          );
    // What the user put on the timeline, moved along with the cut.
    (List<TextOverlay>, List<ProjectMusic>) keep({required bool closes}) {
      final mover = TimelineMover(
        project,
        shots,
        tail: {
          // From the last run's closing to the new one.
          if (closes)
            for (final (i, segment) in project.segments.indexed)
              if (made.contains(segment.mediaId)) i: total,
          if (ending != null)
            project.segments.length - 1:
                total + (closes ? closingLength : Duration.zero),
        },
      );
      return (
        [
          for (final overlay in project.overlays)
            // Beats of a song and cuts that are no longer there.
            if (!made.contains(overlay.id) && !overlay.isBeatHits)
              ?mover.overlay(overlay),
        ],
        [
          for (final audio in project.musicTracks)
            if (!made.contains(audio.id)) ?mover.music(audio),
        ],
      );
    }

    var (kept, keptAudio) = keep(closes: closing != null);
    final ownMusic = keptAudio.any((audio) => !audio.isVoice);
    final heard = placeSpeech(speech ?? const [], shots);
    // Somebody may be speaking anywhere.
    final mayTalk = speech == null || heard.isNotEmpty;
    final talk = [
      for (final cue in heard) CaptionRange(cue.start, cue.end),
      for (final audio in keptAudio)
        if (audio.isVoice) CaptionRange(audio.timelineStart, audio.timelineEnd),
    ];

    // Fetched while the voice is made.
    final songComing = options.music && !ownMusic
        ? _cuts.musicFor(project, plan.theme)
        : null;
    songComing?.ignore();
    final from = plan.title == null ? Duration.zero : _titleLead;
    final voices = options.speaks && speech != null
        ? await _speak(
            plan,
            shots,
            talk,
            from,
            total,
            closing: closing,
            voice: options.voice,
            onProgress: onProgress,
          )
        : null;
    _checkCancel();
    onProgress(AllInOnePhase.finishing, null);
    final background = await backgroundComing;
    if (closing != null && background == null) {
      (kept, keptAudio) = keep(closes: false);
    }
    final captions = placeCaptions(
      plan.captions,
      shots: shots,
      talk: talk,
      from: from,
      total: total,
      spoken: voices == null
          ? null
          : (i) => voices[i]?.duration ?? Duration.zero,
    );

    final closingVoice = voices?[plan.captions.length];
    final closingClip = background == null
        ? null
        : ClipSegment(
            mediaId: background.id,
            start: Duration.zero,
            // The voice may take longer than it was thought to.
            end: _shorter(
              _longer(
                closingLength,
                _closingTextAt + (closingVoice?.duration ?? Duration.zero),
              ),
              background.duration,
            ),
          );
    final end = total + (closingClip?.duration ?? Duration.zero);

    final song = await songComing;
    final transitions = await _cuts.transitionsOf(plan.theme);
    final titlePack = await _cuts.freeTextPack(plan.titlePackId);
    final soundPack = await _cuts.freeTextPack(plan.soundPackId);
    final soundPacks = {
      for (final id in {for (final word in plan.soundWords) ?word.look?.packId})
        id: ?await _cuts.freeTextPack(id),
    };
    await OverlayFonts.waitFor(
      Future.wait([
        for (final id in {
          plan.fontId,
          for (final word in plan.soundWords)
            if (word.look case final look?) look.fontId,
        })
          OverlayFonts.ensureLoaded(id ?? OverlayFonts.defaultId),
      ]),
    );
    _checkCancel();

    final texts = AllInOneTexts(
      fontId: plan.fontId,
      frameHeight: frameHeight,
      total: total,
    );
    final title = plan.title == null
        ? null
        : texts.title(plan.title!, pack: titlePack, stays: options.titleStays);
    final order = captions.keys.toList();
    final written = texts.captions(
      [for (final i in order) (plan.captions[i].text, captions[i]!)],
      place: options.captionsAt,
      title: title,
    );
    final lastWords = closing == null || closingClip == null
        ? null
        : texts.closing(
            closing.text,
            CaptionRange(total + _closingTextAt, end),
            color: closing.color,
          );
    final spoken = !options.speech
        ? const <TextOverlay>[]
        : texts.captions(
            [
              for (final cue in heard)
                (cue.text, CaptionRange(cue.start, cue.end)),
            ],
            place: options.captionsAt,
            title: title,
          );
    // Each kind on lanes of its own, so that it can be edited as a list. The
    // closing words are none of the captions: they stay where they are, in
    // the colour of their background, when all captions are changed at once.
    final overlays = [...kept];
    for (final kind in [
      _movement(plan, shots, total),
      // First: the list of the top lane is the one people open.
      written,
      spoken,
      [?title, ?lastWords],
      [
        for (final word in plan.soundWords)
          if (placeMoment(word.at, shots) case final at?
              when total - at >= const Duration(seconds: 1))
            texts.soundWord(
              word.text,
              at: at,
              onLeft: word.onLeft,
              pack: soundPacks[word.look?.packId] ?? soundPack,
              look: word.look,
            ),
      ],
    ]) {
      overlays.addAll(
        placeOnNewOverlayLanes(overlays, [
          for (final overlay in kind) overlay.copyWith(madeByAi: true),
        ]),
      );
    }

    final narration = <ProjectMusic>[];
    for (final (n, i) in order.indexed) {
      final voice = voices?[i];
      if (voice == null) continue;
      narration.add(
        await _music.importNarration(
          projectDir: project.projectDir,
          path: voice.path,
          title: plan.captions[i].text,
          duration: voice.duration,
          timelineStart: captions[i]!.start,
          overlayId: written[n].id,
        ),
      );
    }
    if (closingVoice != null && lastWords != null) {
      narration.add(
        await _music.importNarration(
          projectDir: project.projectDir,
          path: closingVoice.path,
          title: lastWords.text,
          duration: closingVoice.duration,
          timelineStart: lastWords.start,
          overlayId: lastWords.id,
        ),
      );
    }
    final music = song == null
        ? const <ProjectMusic>[]
        : loopMusic(
            song.track,
            end + (ending?.duration ?? Duration.zero),
            from: song.start,
            volume: mayTalk ? _musicUnderTalk : _musicVolume,
            // It dies away under the closing words.
            fadeOut: closingClip == null
                ? _musicFadeOut
                : end - total + (ending?.duration ?? Duration.zero),
          );
    final audio = [...keptAudio];
    if (narration.isNotEmpty) duckMusicForFirstVoice(audio);
    for (final clip in [...music, ...narration]) {
      audio.add(assignMusicLane(audio, clip));
    }

    final segments = finishedSegments(
      shots,
      speech: heard,
      transitions: transitions,
      music: music.isNotEmpty && speech != null,
      narration: narration.isNotEmpty,
    );
    if (closing != null && closingClip != null) {
      final into = await _cuts.transitionById(closing.transitionId);
      if (into != null) {
        segments.last = segments.last.copyWith(transition: into);
      }
      segments.add(closingClip);
    }
    final ownLook = project.look != null && !made.contains(project.look!.id);
    final look = ownLook
        ? project.look
        : AutoCutThemeService.shared.lookOf(plan.theme);
    _checkCancel();
    return AllInOneEdit(
      themeId: plan.theme.id,
      assets: [?background],
      segments: [...segments, ?ending],
      overlays: overlays,
      audio: compactMusicLanes(audio),
      look: look,
      madeIds: {
        for (final segment in segments) segment.id,
        ?background?.id,
        for (final overlay in overlays.skip(kept.length)) overlay.id,
        for (final clip in [...music, ...narration]) clip.id,
        if (!ownLook) ?look?.id,
      },
      captionCount: written.length,
      hasCaptionList: written.length > 1 || spoken.length > 1,
      missesMusic: options.music && !ownMusic && music.isEmpty,
      missesVoice:
          options.speaks &&
          (order.isNotEmpty || lastWords != null) &&
          narration.isEmpty,
      missesSpeech: speech == null && (options.speech || options.speaks),
      canvas: options.vertical ? CanvasRatio.vertical : null,
    );
  }

  /// The plan's effects and movements, as far as this app has them. None that
  /// needs a plan: the video must not ask for an ad by itself.
  List<TextOverlay> _movement(
    AllInOnePlan plan,
    List<PlacedShot> shots,
    Duration total,
  ) {
    final catalog = AutoCutThemeService.shared;
    final hits = [
      for (final hit in plan.hits)
        if (catalog.motionByKind(hit.kind) case final motion?)
          if (placeMoment(hit.at, shots) case final at?)
            BeatHit(at: at, motion: motion, strength: hit.strength),
    ];
    return [
      for (final planned in plan.effects)
        if (catalog.effectById(planned.effectId) case final effect?
            when !effect.accessTier.isPaid)
          if (placeStretch(planned.start, planned.end, shots) case final range?
              when range.length >= minOverlayDuration)
            effectOverlay(effect, start: range.start, end: range.end),
      if (hits.isNotEmpty) beatHitsOverlay(hits, total),
    ];
  }

  /// [length] of the moving background [id] in the shape of the video, copied
  /// into the project.
  /// Null when it can not be had: the video is worth having without a closing.
  Future<MediaAsset?> _background(
    VideoProject project,
    String id,
    double frameHeight,
    Duration length,
  ) async {
    final backgrounds = BackgroundCatalogService.instance;
    try {
      await backgrounds.ensureInitialized();
      final item = backgrounds.catalog.items
          .where((item) => item.id == id && item.animated)
          .firstOrNull;
      if (item == null) return null;
      final path = await backgrounds.materializeFile(
        item,
        frameAspect: kOverlayFrameWidth / frameHeight,
        length: length,
      );
      final assetId = const Uuid().v4();
      final name = p.join(kProjectMediaDirName, '$assetId${p.extension(path)}');
      final file = File(p.join(project.projectDir, name));
      await file.parent.create(recursive: true);
      await File(path).copy(file.path);
      return MediaAsset(
        id: assetId,
        fileName: name,
        kind: MediaAssetKind.video,
        // A motion background is one loop long, and that is all of it.
        duration: _shorter(length, item.defaultDuration),
      );
    } catch (error) {
      debugPrint('[AllInOne] background failed: $error');
      return null;
    }
  }

  /// The captions that find room, read aloud; by index into the plan's,
  /// with the [closing] after the last. Null
  /// when it fails: the video is worth having without a voice.
  Future<Map<int, _Voice>?> _speak(
    AllInOnePlan plan,
    List<PlacedShot> shots,
    List<CaptionRange> talk,
    Duration from,
    Duration total, {
    required PlannedClosing? closing,
    required NarrationVoice voice,
    required void Function(AllInOnePhase phase, double? progress) onProgress,
  }) async {
    NarrationLine line(int i) => NarrationLine(
      overlayId: '$i',
      text: plan.captions[i].text,
      start: plan.captions[i].start,
    );
    Duration guess(int i) => NarrationService.estimateSpeech([line(i)]);
    final fitting = placeCaptions(
      plan.captions,
      shots: shots,
      talk: talk,
      from: from,
      total: total,
      spoken: guess,
    ).keys;
    // No line can be paid for twice.
    final reads =
        closing != null &&
        !fitting.any((i) => plan.captions[i].text == closing.text);
    final lines = [
      for (final i in fitting) line(i),
      if (reads)
        NarrationLine(
          overlayId: '${plan.captions.length}',
          text: closing.text,
          start: total,
        ),
    ];
    final token = plan.narrationToken;
    if (lines.isEmpty || token == null) return null;
    onProgress(AllInOnePhase.speaking, 0);
    try {
      final tmp = await getTemporaryDirectory();
      final audios = await NarrationService.instance.generate(
        engine: NarrationEngine.cloud,
        voice: voice,
        lines: lines,
        payment: 'run',
        token: token,
        outDir: Directory(p.join(tmp.path, 'all_in_one_${const Uuid().v4()}')),
        onProgress: (v) => onProgress(AllInOnePhase.speaking, v.done / v.total),
      );
      return {
        for (final audio in audios)
          int.parse(audio.line.overlayId): (
            path: audio.path,
            duration:
                audio.duration ?? NarrationService.estimateSpeech([audio.line]),
          ),
      };
    } on NarrationCancelled {
      throw const AutoCaptionCancelled();
    } on NarrationException catch (error) {
      debugPrint('[AllInOne] voice failed: $error');
      return null;
    }
  }
}

Duration _readingTime(String text) => NarrationService.estimateSpeech([
  NarrationLine(overlayId: '', text: text, start: Duration.zero),
]);

Duration _shorter(Duration a, Duration b) => a < b ? a : b;
Duration _longer(Duration a, Duration b) => a > b ? a : b;

typedef _Voice = ({String path, Duration duration});

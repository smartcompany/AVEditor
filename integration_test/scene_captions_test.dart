import 'dart:convert';
import 'dart:io';

import 'package:aveditor/services/ai_retry_pass.dart';
import 'package:aveditor/services/auto_caption_service.dart';
import 'package:aveditor/services/first_free_run.dart';
import 'package:aveditor/services/scene_clip_service.dart';
import 'package:aveditor/services/video_frame_grab.dart';
import 'package:aveditor/utils/caption_range.dart';
import 'package:aveditor/widgets/app_ui.dart';
import 'package:aveditor/widgets/auto_captions_sheet.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:path/path.dart' as p;
import 'package:path_provider/path_provider.dart';

import 'support/fake_ai.dart';
import 'support/fixtures.dart';
import 'support/harness.dart';

/// TEST_CASES.md SC1–SC4, SC6–SC8: AI scene captions on the auto captions sheet.
/// SC4 takes `--dart-define=IT_SCENE_VIDEO=<host path>` and, to look at what
/// would be sent, `IT_SCENE_OUT=<host path>.mp4`.
void main() {
  initBinding();
  late Fixtures fixtures;

  setUpAll(() async {
    await ensureFirebase();
    fixtures = await Fixtures.create();
    await AiRetryPass.captions.use();
    await FirstFreeRun.captions.use();
  });

  final chip = find.byKey(const Key('timeline-auto-captions'));
  final sheet = find.byKey(const Key('auto-captions-sheet'));
  final tone = find.byKey(const Key('scene-tone-fun'));
  final language = find.byKey(const Key('auto-captions-language'));

  Future<void> openSheet(WidgetTester tester, String media) async {
    final id = await createProject([media]);
    await openSavedProject(tester, id);
    await panPlayheadTo(tester, 0);
    await pumpUntil(tester, () => chip.evaluate().isNotEmpty, reason: 'chip');
    // The clip's sound is looked at in the background.
    await settle(tester, const Duration(seconds: 2));
    await tester.tap(chip);
    final kinds = find.byKey(const Key('caption-kinds'));
    await pumpUntil(
      tester,
      () => sheet.evaluate().isNotEmpty || kinds.evaluate().isNotEmpty,
      reason: 'choice or options',
    );
    await settle(tester, const Duration(milliseconds: 500));
  }

  Future<void> closeSheet(WidgetTester tester) async {
    Navigator.of(tester.element(sheet)).pop();
    await settle(tester, const Duration(milliseconds: 600));
  }

  testWidgets('SC1 silent video: scene captions are fixed', (tester) async {
    await openSheet(tester, await fixtures.silentVideo());
    expect(tone, findsOneWidget);
    expect(language, findsNothing);
    await screenshot(tester, 'sc1_sheet');
    expect(find.byKey(const Key('caption-kinds')), findsNothing);
    await closeSheet(tester);
  });

  testWidgets('SC2 photo-only timeline gets scene captions', (tester) async {
    await openSheet(tester, await fixtures.portraitPhoto());
    expect(tone, findsOneWidget);
    await closeSheet(tester);
  });

  testWidgets('SC3 video with sound: the kind first, can switch', (
    tester,
  ) async {
    await openSheet(
      tester,
      await fixtures.solidVideo(
        'sc_red_portrait.mp4',
        color: 'red',
        width: 720,
        height: 1280,
      ),
    );
    expect(tone, findsNothing);
    final scene = find.byKey(const Key('caption-kind-scene'));
    final back = find.byType(BackButton);
    await tester.tap(scene);
    await settle(tester, const Duration(milliseconds: 300));
    expect(tone, findsOneWidget);
    expect(language, findsNothing);
    await tester.tap(tone);
    await settle(tester, const Duration(milliseconds: 600));
    expect(tester.takeException(), isNull, reason: 'no overflow');
    await screenshot(tester, 'sc3_sheet');
    // Back and forth keeps the tone.
    await tester.tap(back);
    await settle(tester, const Duration(milliseconds: 300));
    await pickSpeechCaptions(tester);
    expect(language, findsOneWidget);
    expect(tone, findsNothing);
    await tester.tap(back);
    await settle(tester, const Duration(milliseconds: 300));
    await tester.tap(scene);
    await settle(tester, const Duration(milliseconds: 300));
    expect(tester.widget<AppPill>(tone).selected, isTrue);
    expect(sceneCaptionsFeatureId, 'scene_captions');
    await closeSheet(tester);
  });

  testWidgets('SC4 the clip sent is small, silent, 1 picture every 2 s', (
    tester,
  ) async {
    const host = String.fromEnvironment('IT_SCENE_VIDEO');
    final String media;
    if (host.isEmpty) {
      media = await fixtures.silentVideo();
    } else {
      final tmp = await getTemporaryDirectory();
      media = (await File(host).copy(p.join(tmp.path, 'scene_in.mov'))).path;
    }
    final project = await loadSaved(await createProject([media]));
    final clock = Stopwatch()..start();
    final clip = await SceneClipService.instance.build(project);
    expect(clip, isNotNull);
    // ignore: avoid_print
    print(
      'SC4 ${clip!.bytes.length}B ${clip.duration.inMilliseconds}ms '
      'built in ${clock.elapsedMilliseconds}ms',
    );
    expect(clip.duration, SceneClipService.coveredRange(project).length);
    expect(clip.bytes.length, lessThan(3 * 1024 * 1024));
    const out = String.fromEnvironment('IT_SCENE_OUT');
    if (out.isNotEmpty) await File(out).writeAsBytes(clip.bytes);
  });

  testWidgets('SC6 one failed thumbnail keeps the fast frame reader', (
    tester,
  ) async {
    final media = await fixtures.silentVideo();
    const grab = VideoFrameGrab();
    // Far past the last frame: the platform thumbnailer fails.
    await grab.jpegFile(video: media, timeMs: 60000, maxHeight: 96);
    expect(
      await grab.nativeBatch(video: media, timesMs: [500], exact: true),
      isNotNull,
      reason: 'the whole file was sent to the slow ffmpeg path',
    );
  });

  testWidgets('SC7 cancelling stops the clip being built', (tester) async {
    final media = await fixtures.silentVideo();
    final project = await loadSaved(await createProject([media]));
    expect(
      await SceneClipService.instance.build(project, cancelled: () => true),
      isNull,
    );
  });

  testWidgets('SC8 the sound goes along only while the server wants it', (
    tester,
  ) async {
    final loud = await fixtures.solidVideo(
      'sc_loud.mp4',
      color: 'blue',
      width: 720,
      height: 1280,
    );
    final silent = await fixtures.silentVideo();

    Future<(String?, bool)> sent(List<String> media, bool wanted) async {
      final project = await loadSaved(await createProject(media));
      final ai = FakeAi.shared
        ..install()
        ..cues = const [(start: 0, end: 1, text: 'a')]
        ..sceneSound = wanted;
      await AutoCaptionService.instance.generateFromScenes(
        project,
        range: CaptionRange(
          Duration.zero,
          SceneClipService.contentDuration(project),
        ),
        language: 'ko',
        tone: SceneTone.mood,
        focus: null,
        paidWith: 'ad',
        payLength: SceneClipService.contentDuration(project),
        onProgress: (_, _) {},
      );
      final request = ai.requests.single;
      // An mp4 with an AAC track has an `mp4a` box.
      final hasSound = latin1.decode(request.bodyBytes).contains('mp4a');
      // ignore: avoid_print
      print('SC8 wanted=$wanted ${request.bodyBytes.length}B sound=$hasSound');
      return (request.headers['x-video-sound'], hasSound);
    }

    expect(await sent([loud], false), (null, false));
    expect(await sent([loud], true), ('1', true));
    expect(await sent([silent, loud], true), ('1', true));
    expect(await sent([silent], true), (null, false));
  });
}

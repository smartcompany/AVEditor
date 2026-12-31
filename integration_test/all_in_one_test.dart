import 'package:aveditor/main.dart';
import 'package:aveditor/models/project_music.dart';
import 'package:aveditor/models/text_overlay.dart';
import 'package:aveditor/models/video_project.dart';
import 'package:aveditor/navigation/app_navigator.dart';
import 'package:aveditor/screens/all_in_one_screen.dart';
import 'package:aveditor/screens/editor_screen.dart';
import 'package:aveditor/services/ai_retry_pass.dart';
import 'package:aveditor/services/all_in_one/all_in_one_service.dart';
import 'package:aveditor/services/auto_cut/auto_cut_theme_service.dart';
import 'package:aveditor/services/credit_service.dart';
import 'package:aveditor/services/export_service.dart';
import 'package:aveditor/services/native_video_engine.dart';
import 'package:aveditor/widgets/all_in_one_done_dialog.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

import 'support/fake_ai.dart';
import 'support/fixtures.dart';
import 'support/harness.dart';

/// TEST_CASES.md — AO. Themes and music are the real (free) ones; everything
/// the AI says is a dummy ([FakeAi]).
void main() {
  initBinding();
  late Fixtures fixtures;

  setUpAll(() async {
    await ensureFirebase();
    fixtures = await Fixtures.create();
    await AutoCutThemeService.shared.load();
  });

  /// The price of the server, which may not have the feature yet.
  void price() => CreditService.instance.debugSet(
    balance: 0,
    costs: const {allInOneFeatureId: 10},
  );

  final chip = find.byKey(const Key('editor-all-in-one'));

  Future<List<String>> files() async => [
    await fixtures.solidVideo(
      'ao_red.mp4',
      color: 'red',
      width: 720,
      height: 1280,
      seconds: 12,
    ),
    await fixtures.solidVideo(
      'ao_blue.mp4',
      color: 'blue',
      width: 720,
      height: 1280,
      seconds: 12,
    ),
    await fixtures.portraitPhoto(),
  ];

  /// On the options page: starts it with a saved run, no ad and no credits.
  Future<void> run(WidgetTester tester) async {
    await pumpUntil(
      tester,
      () =>
          find.byKey(const Key('all-in-one-start-pass')).evaluate().isNotEmpty,
      reason: 'start button',
    );
    // The popup shows although an earlier run closed it for good.
    await (await SharedPreferences.getInstance()).remove(allInOneTipKnownKey);
    await tester.tap(find.byKey(const Key('all-in-one-start-pass')));
    await pumpUntil(
      tester,
      () => find.byType(AllInOneScreen).evaluate().isEmpty,
      reason: 'finished video',
      timeout: const Duration(minutes: 3),
    );
    final done = find.byKey(const Key('all-in-one-done-play'));
    await pumpUntil(
      tester,
      () => done.evaluate().isNotEmpty,
      reason: 'what to know about the video',
    );
    await settle(tester, const Duration(seconds: 1));
    expect(NativeVideoEngine.instance.isPlaying, isFalse);
    await tester.tap(done);
    await settle(tester, const Duration(seconds: 2));
    // It plays once that is closed; music still going at the end of a test fails it.
    expect(NativeVideoEngine.instance.isPlaying, isTrue);
    await tester.tap(find.byIcon(Icons.pause_rounded).first);
    await settle(tester, const Duration(milliseconds: 500));
    expect(NativeVideoEngine.instance.isPlaying, isFalse);
  }

  Future<void> openFromEditor(WidgetTester tester) async {
    await AiRetryPass.allInOne.grant();
    price();
    await pumpUntil(
      tester,
      () => chip.evaluate().isNotEmpty,
      reason: 'editor button',
    );
    await tester.tap(chip);
    await settle(tester, const Duration(seconds: 1));
  }

  List<String> texts(VideoProject project) => [
    for (final overlay in project.overlays)
      if (overlay.isText) overlay.text,
  ];
  double seconds(Duration value) => value.inMilliseconds / 1000;
  List<String> movement(VideoProject project) => [
    for (final overlay in project.overlays) ...[
      if (overlay.effect case final effect?)
        '${effect.id} ${seconds(overlay.start)}-${seconds(overlay.end)}',
      for (final hit in overlay.beatHits)
        '${hit.motion.kind} ${seconds(hit.at)}',
    ],
  ];
  List<ProjectMusic> songs(VideoProject project) => [
    for (final audio in project.musicTracks)
      if (!audio.isVoice) audio,
  ];
  List<ProjectMusic> voices(VideoProject project) => [
    for (final audio in project.musicTracks)
      if (audio.isVoice) audio,
  ];

  testWidgets('AO1 files picked on Home become a finished video', (
    tester,
  ) async {
    final id = await createProject(await files());
    await skipCoachMarks();
    await AiRetryPass.allInOne.grant();
    await tester.pumpWidget(const AveditorApp());
    AppNavigator.key.currentState!.popUntil((route) => route.isFirst);
    await settle(tester, const Duration(seconds: 1));
    AppNavigator.key.currentState!.push(
      MaterialPageRoute<void>(
        builder: (_) => EditorScreen(projectId: id, startWithAllInOne: true),
      ),
    );
    await pumpUntil(
      tester,
      () => find.byType(AllInOneScreen).evaluate().isNotEmpty,
      reason: 'options page',
    );
    await settle(tester, const Duration(seconds: 1));
    await screenshot(tester, 'AO1_options');
    final asked = FakeAi.shared.requests.length;
    await run(tester);
    await screenshot(tester, 'AO1_made');

    expect(
      [
        for (final request in FakeAi.shared.requests.skip(asked))
          (request.url.pathSegments.last, request.headers['x-pay']),
      ],
      [('transcribe', 'run'), ('all-in-one', 'pass'), ('narration', null)],
    );
    final made = await loadSaved(id);
    // The shots and the closing.
    expect(made.segments, hasLength(4));
    expect(made.segments[2].transition?.id, 'dissolve');
    expect(made.assetById(made.segments.last.mediaId)!.isVideo, isTrue);
    expect(songs(made).last.fadeOut, made.segments.last.duration);
    expect(voices(made), hasLength(3));
    expect(made.segments.first.duration, const Duration(seconds: 6));
    expect(
      texts(made),
      containsAll([
        '제주에서 보낸 하루',
        '오늘은 제주 바다에 왔어요',
        '바람이 시원하게 불어요',
        '철썩',
        '바람도 좋았던 제주의 하루',
      ]),
    );
    expect(songs(made), isNotEmpty);
    expect(voices(made), isNotEmpty);
    expect(movement(made), ['gold_glitter 1.0-4.0', 'zoom 2.0']);

    // It comes out as a file that shows the second clip after the first.
    final out = await const ExportService().exportToFile(made);
    final (r, _, b) = Fixtures.colorAt(
      await fixtures.frameAt(out, const Duration(seconds: 9)),
      0.5,
      0.5,
    );
    expect(b, greaterThan(r + 80));
    reportFrame(
      'AO1_export',
      await fixtures.frameAt(out, const Duration(seconds: 2)),
    );
  });

  testWidgets('AO2 from the editor: own work stays, one undo, no doubles', (
    tester,
  ) async {
    final id = await createProject(
      await files(),
      edit: (project) => project.overlays.add(
        TextOverlay(
          id: 'mine',
          text: '내가 쓴 글',
          start: const Duration(seconds: 1),
          end: const Duration(seconds: 3),
        ),
      ),
    );
    await openSavedProject(tester, id);
    final before = await loadSaved(id);
    await openFromEditor(tester);
    await screenshot(tester, 'AO2_options');
    await run(tester);
    final first = await loadSaved(id);
    expect(texts(first), contains('내가 쓴 글'));
    expect(first.segments, hasLength(4));

    // Again on its own result: it is replaced, not piled up.
    await openFromEditor(tester);
    await run(tester);
    final second = await loadSaved(id);
    expect(texts(second).where((t) => t == '제주에서 보낸 하루'), hasLength(1));
    expect(texts(second).where((t) => t == '내가 쓴 글'), hasLength(1));
    expect(second.segments, hasLength(4));
    expect(movement(second), hasLength(2));

    await undo(tester);
    await undo(tester);
    await settle(tester, const Duration(seconds: 2));
    final undone = await loadSaved(id);
    expect(texts(undone), ['내가 쓴 글']);
    expect(undone.musicTracks, isEmpty);
    expect(
      [for (final s in undone.segments) (s.id, s.duration)],
      [for (final s in before.segments) (s.id, s.duration)],
    );
  });

  testWidgets('AO3 footage over 3 min is looked over first', (tester) async {
    final id = await createProject(
      await files(),
      edit: (project) {
        final clip = project.segments.first;
        project.segments.addAll([
          for (var i = 0; i < 18; i++) clip.copyWith(id: 'more$i'),
        ]);
      },
    );
    await openSavedProject(tester, id);
    await openFromEditor(tester);
    await tester.scrollUntilVisible(
      find.byKey(const Key('all-in-one-long-note')),
      100,
      scrollable: find.byType(Scrollable).last,
    );
    final asked = FakeAi.shared.requests.length;
    await run(tester);
    final actions = [
      for (final request in FakeAi.shared.requests.skip(asked))
        request.url.pathSegments.last,
    ];
    expect(actions.first, 'all-in-one-overview');
    expect(actions, contains('all-in-one'));
    expect((await loadSaved(id)).segments, hasLength(4));
  });

  testWidgets('AO4 speech that cannot be made out: a video without it', (
    tester,
  ) async {
    final id = await createProject(await files());
    await openSavedProject(tester, id);
    FakeAi.shared.speechFails = true;
    addTearDown(() => FakeAi.shared.speechFails = false);
    await openFromEditor(tester);
    await run(tester);
    final made = await loadSaved(id);
    expect(made.segments, hasLength(4));
    expect(texts(made), contains('바람이 시원하게 불어요'));
    expect(voices(made), isEmpty);
    // People in it stay as loud as they were.
    expect([for (final s in made.segments) s.volume], everyElement(1));
  });
}

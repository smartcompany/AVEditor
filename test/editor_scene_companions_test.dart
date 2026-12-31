import 'dart:async';
import 'dart:io';

import 'package:aveditor/l10n/app_localizations.dart';
import 'package:aveditor/models/clip_segment.dart';
import 'package:aveditor/models/media_asset.dart';
import 'package:aveditor/models/project_music.dart';
import 'package:aveditor/models/text_overlay.dart';
import 'package:aveditor/screens/editor_screen.dart';
import 'package:aveditor/services/project_storage_service.dart';
import 'package:aveditor/theme/app_theme.dart';
import 'package:aveditor/widgets/timeline_widget.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'support/editor_channels.dart';

Duration s(num v) => Duration(milliseconds: (v * 1000).round());

void main() {
  testWidgets('texts and voices follow the scenes, not each other', (
    tester,
  ) async {
    SharedPreferences.setMockInitialValues({
      'editor_onboarding_seen_v1': true,
      'analytics_install_id': 'test-install-0001',
    });
    tester.view.physicalSize = const Size(1170, 2532);
    tester.view.devicePixelRatio = 3;
    addTearDown(tester.view.reset);
    final docs = Directory.systemTemp.createTempSync('editor_companions');
    addTearDown(() => docs.deleteSync(recursive: true));
    mockEditorChannels(docs);
    final photo = File('${docs.path}/photo.png');
    File('assets/app_icons/01_play_cut.png').copySync(photo.path);

    final texts = [
      for (var i = 0; i < 3; i++)
        TextOverlay(
          text: '글$i',
          start: s(i * 3),
          end: s(i * 3 + 2),
          madeByAi: true,
        ),
    ];
    const storage = ProjectStorageService();
    final id = (await tester.runAsync(() async {
      final id = await storage.createBlank();
      final project = (await storage.load(id))!;
      for (var i = 0; i < 3; i++) {
        final asset = MediaAsset(
          fileName: photo.path,
          kind: MediaAssetKind.image,
        );
        project.mediaAssets.add(asset);
        project.segments.add(
          ClipSegment(mediaId: asset.id, start: Duration.zero, end: s(3)),
        );
        project.musicTracks.add(
          ProjectMusic(
            title: '음성$i',
            fileName: 'narration_$i.wav',
            timelineStart: s(i * 3),
            clipDuration: s(2),
            narratedOverlayId: texts[i].id,
          ),
        );
      }
      project.musicTracks.add(
        ProjectMusic(
          title: '음악',
          fileName: 'song.mp3',
          clipDuration: s(9),
          lane: 1,
        ),
      );
      project.overlays.addAll(texts);
      await storage.save(project);
      return id;
    }))!;
    final navigator = GlobalKey<NavigatorState>();
    await tester.pumpWidget(
      MaterialApp(
        navigatorKey: navigator,
        theme: AppTheme.dark(),
        locale: const Locale('ko'),
        localizationsDelegates: AppLocalizations.localizationsDelegates,
        supportedLocales: AppLocalizations.supportedLocales,
        home: const SizedBox(),
      ),
    );
    unawaited(
      navigator.currentState!.push(
        MaterialPageRoute<void>(builder: (_) => EditorScreen(projectId: id)),
      ),
    );
    await settleWithFiles(tester, until: find.byType(TimelineWidget));
    await settleWithFiles(tester);
    TimelineWidget timeline() =>
        tester.widget(find.byType(TimelineWidget, skipOffstage: false));
    Map<String, double> starts() => {
      for (final o in timeline().overlays)
        o.text: o.start.inMilliseconds / 1000,
      for (final m in timeline().musicTracks)
        m.title: m.timelineStart.inMilliseconds / 1000,
    };
    const all = {
      '글0': 0.0,
      '글1': 3.0,
      '글2': 6.0,
      '음성0': 0.0,
      '음성1': 3.0,
      '음성2': 6.0,
      '음악': 0.0,
    };
    expect(starts(), all);

    Future<void> tapDelete() async {
      await tester.pump();
      await tester.tap(find.byKey(const ValueKey('selection-delete')));
      await settleWithFiles(tester);
    }

    Future<void> undo() async {
      await tester.tap(find.byTooltip('실행 취소'));
      await settleWithFiles(tester);
      expect(starts(), all);
    }

    // Only the text: everything else stays where it was.
    timeline().onOverlaySelected!(timeline().overlays[1]);
    await tapDelete();
    expect(starts(), {...all}..remove('글1'));
    await undo();

    // Only the voice.
    timeline().onMusicSelected!(timeline().musicTracks[1]);
    await tapDelete();
    expect(starts(), {...all}..remove('음성1'));
    await undo();

    // The scene: asks. Nothing happens beside the buttons.
    final both = find.byKey(const Key('scene-delete-all'));
    final video = find.byKey(const Key('scene-delete-video'));
    Future<void> deleteScene(int index) async {
      timeline().onSegmentSelected!(timeline().segments[index]);
      await tapDelete();
    }

    await deleteScene(1);
    expect(find.text('이 장면의 자막과 음성도 삭제할까요?'), findsOneWidget);
    expect(find.text('자막과 음성도 삭제'), findsOneWidget);
    await tester.tapAt(const Offset(10, 10));
    await settleWithFiles(tester, gone: video);
    expect(timeline().segments, hasLength(3));
    expect(starts(), all);

    // Its text and voice too: later ones move up, the music ends with it.
    double music() =>
        timeline().musicTracks
            .firstWhere((m) => m.title == '음악')
            .timelineEnd
            .inMilliseconds /
        1000;
    await deleteScene(1);
    await tester.tap(both);
    await settleWithFiles(tester);
    expect(starts(), {'글0': 0.0, '글2': 3.0, '음성0': 0.0, '음성2': 3.0, '음악': 0.0});
    expect(music(), 6);
    await undo();
    expect(music(), 9);

    // Only the clip: all else as it was, the music too.
    await deleteScene(1);
    await tester.tap(video);
    await settleWithFiles(tester);
    expect(timeline().segments, hasLength(2));
    expect(starts(), all);
    expect(music(), 9);

    await undo();
    expect(timeline().segments, hasLength(3));

    // Dragged far in and back out in one go: the text is there again.
    for (final (end, words) in [
      (0.4, {'글1': 0.4, '글2': 3.4, '음성1': 0.4, '음성2': 3.4, '음악': 0.0}),
      (2.5, {...all, '글1': 2.5, '글2': 5.5, '음성1': 2.5, '음성2': 5.5}),
    ]) {
      timeline().onSegmentChanged!(
        timeline().segments.first.copyWith(end: s(end)),
      );
      await tester.pump();
      expect(starts(), words);
    }
    timeline().onEdgeFramePreview!(null);
    await settleWithFiles(tester);
    await undo();
    timeline().onSegmentChanged!(
      timeline().segments.first.copyWith(end: s(2.5)),
    );
    timeline().onEdgeFramePreview!(null);
    await settleWithFiles(tester);

    final order = timeline().segments;
    timeline().onSegmentsReordered!([order[2], order[0], order[1]]);
    await settleWithFiles(tester);
    expect(starts(), {
      '글2': 0.0,
      '글0': 3.0,
      '글1': 5.5,
      '음성2': 0.0,
      '음성0': 3.0,
      '음성1': 5.5,
      '음악': 0.0,
    });

    // Nothing of its own: gone at once.
    timeline().onOverlaySelected!(
      timeline().overlays.firstWhere((o) => o.text == '글1'),
    );
    await tapDelete();
    timeline().onMusicSelected!(
      timeline().musicTracks.firstWhere((m) => m.title == '음성1'),
    );
    await tapDelete();
    await deleteScene(2);
    expect(both, findsNothing);
    expect(timeline().segments, hasLength(2));

    navigator.currentState!.pop();
    await settleWithFiles(tester, gone: find.byType(EditorScreen));
    await settleWithFiles(tester);
  });
}

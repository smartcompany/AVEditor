import 'dart:async';
import 'dart:io';
import 'dart:math' as math;

import 'package:aveditor/l10n/app_localizations.dart';
import 'package:aveditor/models/clip_segment.dart';
import 'package:aveditor/models/media_asset.dart';
import 'package:aveditor/models/project_music.dart';
import 'package:aveditor/models/text_overlay.dart';
import 'package:aveditor/screens/editor_screen.dart';
import 'package:aveditor/services/project_storage_service.dart';
import 'package:aveditor/theme/app_theme.dart';
import 'package:aveditor/widgets/caption_kind_dialog.dart';
import 'package:aveditor/widgets/timeline_widget.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'support/editor_channels.dart';

/// Not a test (no `_test` in the name, so no suite runs it): the real app
/// panels for the store screenshots, drawn without a simulator.
/// docs/store-promo/capture_panels.sh runs it for every language.
///
///   PANEL_CLIPS  the photos named below as <name>.jpg, 1080×1920
///   PANEL_FONTS  en-400.ttf …, ko-…, ja-…, zh-… and icons.otf
///   PANEL_OUT    <out>/<name>.png
const _clips = String.fromEnvironment('PANEL_CLIPS');
const _fonts = String.fromEnvironment('PANEL_FONTS');
const _out = String.fromEnvironment('PANEL_OUT');
const _lang = String.fromEnvironment('PANEL_LOCALE', defaultValue: 'ko');

typedef _Words = ({
  String title,
  List<String> captions,
  String sound,
  String song,
  List<String> talk,
});

const Map<String, _Words> _words = {
  'ko': (
    title: '첫눈 오는 날',
    captions: ['목도리 꽁꽁 두르고', '하얀 눈을 가득 담아', '오늘은 온통 겨울', '첫눈은 늘 설레요'],
    sound: '오들오들',
    song: 'Winter Walk',
    talk: ['안녕하세요!', '오늘 진짜 신나요', '바로 보여 드릴게요', '끝까지 봐 주세요'],
  ),
  'en': (
    title: 'First Snow Day',
    captions: [
      'All wrapped up',
      'A handful of snow',
      'Winter all around',
      'It never gets old',
    ],
    sound: 'Brrr',
    song: 'Winter Walk',
    talk: [
      'Hi everyone!',
      'So excited today',
      'Let me show you',
      'Stay to the end',
    ],
  ),
  'ja': (
    title: '初雪の日',
    captions: ['マフラーをぐるぐる', '真っ白な雪をすくって', '今日はすっかり冬', '初雪はやっぱり特別'],
    sound: 'ぶるぶる',
    song: 'Winter Walk',
    talk: ['こんにちは！', '今日は最高の気分', 'さっそくお見せします', '最後まで見てね'],
  ),
  'zh': (
    title: '初雪的日子',
    captions: ['裹紧我的小围巾', '捧起一把白雪', '今天满眼都是冬天', '初雪总让人心动'],
    sound: '瑟瑟',
    song: 'Winter Walk',
    talk: ['大家好！', '今天超开心', '马上给你们看', '一定要看到最后'],
  ),
};

Future<void> _loadFonts() async {
  final files = Directory(_fonts).listSync().whereType<File>().toList();
  Iterable<File> of(String lang) =>
      files.where((f) => f.uri.pathSegments.last.startsWith('$lang-'));
  Future<void> load(String family, Iterable<File> from) async {
    final loader = FontLoader(family);
    for (final f in from) {
      loader.addFont(Future.value(ByteData.sublistView(f.readAsBytesSync())));
    }
    await loader.load();
  }

  // The last: what painters without a font of their own fall back to here.
  for (final family in [
    'CupertinoSystemText',
    'CupertinoSystemDisplay',
    'FlutterTest',
  ]) {
    await load(family, of(_lang));
  }
  await load('MaterialIcons', files.where((f) => f.path.endsWith('icons.otf')));
}

void main() {
  testWidgets('store panels', (tester) async {
    debugDefaultTargetPlatformOverride = TargetPlatform.iOS;
    SharedPreferences.setMockInitialValues({
      'editor_onboarding_seen_v1': true,
      'analytics_install_id': 'store-panels-0001',
    });
    tester.view.physicalSize = const Size(1170, 2532);
    tester.view.devicePixelRatio = 3;
    tester.view.padding = const FakeViewPadding(top: 141, bottom: 102);
    addTearDown(tester.view.reset);
    final docs = Directory.systemTemp.createTempSync('store_panels');
    addTearDown(() => docs.deleteSync(recursive: true));
    mockEditorChannels(docs);
    tester.binding.defaultBinaryMessenger.setMockMethodCallHandler(
      const MethodChannel('com.smartcompany.aveditor/native_video_engine'),
      (call) async => switch (call.method) {
        'prepareTimeline' => {'textureId': 1},
        'decodeWaveform' => {
          'durationMs': 12000,
          'peaks': [
            for (var i = 0; i < 240; i++)
              0.25 + 0.7 * (math.sin(i * 0.9) * math.sin(i * 0.23 + 1)).abs(),
          ],
        },
        _ => null,
      },
    );
    await tester.runAsync(_loadFonts);
    final words = _words[_lang]!;
    final navigator = GlobalKey<NavigatorState>();
    await tester.pumpWidget(
      MaterialApp(
        navigatorKey: navigator,
        debugShowCheckedModeBanner: false,
        theme: AppTheme.dark(),
        locale: const Locale(_lang),
        localizationsDelegates: AppLocalizations.localizationsDelegates,
        supportedLocales: AppLocalizations.supportedLocales,
        home: const Scaffold(backgroundColor: AppTheme.background),
      ),
    );

    Future<void> shot(String name) => expectLater(
      find.byType(MaterialApp),
      matchesGoldenFile(Uri.file('$_out/$name.png')),
    );

    Duration ms(int v) => Duration(milliseconds: v);
    TextOverlay text(String words, int from, int to, int lane) => TextOverlay(
      text: words,
      start: ms(from),
      end: ms(to),
      lane: lane,
      madeByAi: true,
    );

    Future<void> editor(
      String name,
      List<String> photos,
      int each,
      List<TextOverlay> overlays,
      List<ProjectMusic> audio,
      Duration at, {
      bool selectClip = false,
    }) async {
      const storage = ProjectStorageService();
      final id = (await tester.runAsync(() async {
        final id = await storage.createBlank();
        final project = (await storage.load(id))!;
        for (final photo in photos) {
          final asset = MediaAsset(
            fileName: '$_clips/$photo.jpg',
            kind: MediaAssetKind.image,
          );
          project.mediaAssets.add(asset);
          project.segments.add(
            ClipSegment(mediaId: asset.id, start: Duration.zero, end: ms(each)),
          );
        }
        for (final a in audio) {
          File('${project.projectDir}/${a.fileName}').writeAsBytesSync([1]);
        }
        project.overlays.addAll(overlays);
        project.musicTracks.addAll(audio);
        await storage.save(project);
        return id;
      }))!;
      unawaited(
        navigator.currentState!.push(
          MaterialPageRoute<void>(builder: (_) => EditorScreen(projectId: id)),
        ),
      );
      await settleWithFiles(tester, until: find.byType(TimelineWidget));
      await settleWithFiles(tester);
      tester
          .widget<TimelineWidget>(find.byType(TimelineWidget))
          .onPlayheadChanged(at);
      await settleWithFiles(tester);
      if (selectClip) {
        final timeline = tester.widget<TimelineWidget>(
          find.byType(TimelineWidget),
        );
        timeline.onSegmentSelected!(timeline.segments.first);
        await settleWithFiles(tester);
      }
      await shot(name);
      navigator.currentState!.pop();
      await settleWithFiles(tester, gone: find.byType(EditorScreen));
    }

    ProjectMusic voice(int i) => ProjectMusic(
      title: words.captions[i],
      fileName: 'narration_$i.wav',
      timelineStart: ms(i * 3000),
      clipDuration: ms(2700),
    );
    await editor(
      'magic',
      ['beanie', 'handful', 'snow', 'hood'],
      3000,
      [
        for (final (i, c) in words.captions.indexed)
          text(c, i * 3000, i * 3000 + 2900, 0),
        text(words.title, 0, 12000, 1),
        text(words.sound, 1000, 2800, 2),
      ],
      [
        for (var i = 0; i < 4; i++) voice(i),
        ProjectMusic(
          title: words.song,
          fileName: 'song.mp3',
          clipDuration: ms(12000),
          lane: 1,
        ),
      ],
      ms(1800),
    );
    await editor(
      'captions',
      ['laugh'],
      8000,
      [
        for (final (i, c) in words.talk.indexed)
          text(c, i * 2000, i * 2000 + 2000, 0),
      ],
      const [],
      ms(3000),
    );

    await editor(
      'tools',
      ['hat', 'sunset', 'desert'],
      5000,
      const [],
      const [],
      ms(3000),
      selectClip: true,
    );

    unawaited(showCaptionKindDialog(navigator.currentContext!));
    await tester.runAsync(
      () => precacheImage(
        const AssetImage('assets/showcase/garni_still.jpg'),
        navigator.currentContext!,
      ),
    );
    await settleWithFiles(tester);
    await shot('kinds');
    debugDefaultTargetPlatformOverride = null;
  });
}

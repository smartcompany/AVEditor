import 'dart:async';
import 'dart:io';

import 'package:aveditor/models/text_overlay.dart';
import 'package:aveditor/navigation/app_navigator.dart';
import 'package:aveditor/screens/export_share_screen.dart';
import 'package:aveditor/screens/text_batch_edit_screen.dart';
import 'package:aveditor/widgets/editor_dock_chrome.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:path/path.dart' as p;
import 'package:path_provider/path_provider.dart';

import 'support/harness.dart';

/// Not a test: real app screens for the store screenshots, one project per
/// slide. docs/store-promo/photo_shots.py cuts the lower panels out of them.
/// Run like ui_tour_test.dart, with
///   --dart-define=PANEL_CLIPS=/abs/folder   # laugh.mp4, hat.mp4, …
///   --dart-define=PANEL_OUT=/abs/out
///   --dart-define=PANEL_LOCALE=ko
/// Never starts auto captions: the captions are written into the project.
const _captions = {
  'ko': {
    'talk': ['안녕하세요!', '오늘 진짜 신나요', '바로 보여 드릴게요', '끝까지 봐 주세요'],
    'place': ['봄날의 경복궁', '구름 위 마추픽추', '산토리니의 오후'],
    'diary': ['첫눈 오는 날', '목도리 꽁꽁 두르고', '따뜻한 커피 한 잔', '겨울 산책 끝!'],
  },
  'en': {
    'talk': ['Hi everyone!', 'So excited today', 'Let me show you', 'Stay to the end'],
    'place': ['Spring in Seoul', 'Above the clouds', 'Santorini afternoon'],
    'diary': ['First snow day', 'All wrapped up', 'A warm cup of coffee', 'Winter walk done!'],
  },
  'ja': {
    'talk': ['こんにちは！', '今日は最高の気分', 'さっそくお見せします', '最後まで見てね'],
    'place': ['春の景福宮', '雲の上のマチュピチュ', 'サントリーニの午後'],
    'diary': ['初雪の日', 'マフラーぐるぐる', 'あったかいコーヒー', '冬のおさんぽ完了！'],
  },
  'zh': {
    'talk': ['大家好！', '今天超开心', '马上给你们看', '一定要看到最后'],
    'place': ['春日景福宫', '云上马丘比丘', '圣托里尼的午后'],
    'diary': ['初雪的日子', '裹紧我的小围巾', '一杯热咖啡', '冬日散步结束！'],
  },
};

void main() {
  initBinding();
  const clips = String.fromEnvironment('PANEL_CLIPS');
  const out = String.fromEnvironment('PANEL_OUT');
  const locale = String.fromEnvironment('PANEL_LOCALE', defaultValue: 'ko');

  testWidgets('store panels', (tester) async {
    if (clips.isEmpty || out.isEmpty) {
      markTestSkipped('PANEL_CLIPS / PANEL_OUT not set');
      return;
    }
    await ensureFirebase();
    final dispatcher = tester.platformDispatcher;
    dispatcher.localeTestValue = Locale(
      locale,
    ); // ignore: prefer_const_constructors
    dispatcher.localesTestValue = [
      Locale(locale),
    ]; // ignore: prefer_const_constructors
    addTearDown(dispatcher.clearLocaleTestValue);
    addTearDown(dispatcher.clearLocalesTestValue);
    await skipCoachMarks();
    final words = _captions[locale]!;
    final tmp = await getTemporaryDirectory();
    final created = <String>[];
    addTearDown(() async {
      for (final id in created) {
        await storage.delete(id);
      }
    });

    Future<String> media(String name) async {
      final copy = p.join(tmp.path, 'panel_$name.mp4');
      await File(p.join(clips, '$name.mp4')).copy(copy);
      return copy;
    }

    Future<void> shot(String name) async {
      final png = await screenshotBytes(tester, name);
      if (png == null) return;
      await Directory(out).create(recursive: true);
      await File(p.join(out, '$name.png')).writeAsBytes(png);
      debugPrint('[panel] $name');
    }

    List<TextOverlay> captions(
      List<String> lines,
      int eachMs,
      List<String?> packs,
    ) => [
      for (final (i, line) in lines.indexed)
        TextOverlay(
          text: line,
          start: Duration(milliseconds: i * eachMs),
          end: Duration(milliseconds: (i + 1) * eachMs),
          fontSize: 90,
          offset: const Offset(0, 0.55),
          packItemId: packs[i % packs.length],
          // The highlight look is dark text on yellow.
          color: packs[i % packs.length] == 'effect_highlight'
              ? Colors.black
              : Colors.white,
        ),
    ];

    Future<void> open(
      List<String> names, {
      List<TextOverlay> overlays = const [],
    }) async {
      final id = await createProject([
        for (final n in names) await media(n),
      ], edit: (project) => project.overlays.addAll(overlays));
      created.add(id);
      await openSavedProject(tester, id);
      await settle(tester, const Duration(seconds: 4));
    }

    Future<void> page(String name, Widget screen, int seconds) async {
      unawaited(
        AppNavigator.key.currentState!.push(
          MaterialPageRoute<void>(builder: (_) => screen),
        ),
      );
      await settle(tester, Duration(seconds: seconds));
      await shot(name);
      AppNavigator.key.currentState!.pop();
      await settle(tester, const Duration(seconds: 1));
    }

    Future<void> tapCentre(double dy) async {
      final surface = trackSurface(tester);
      await tapAt(tester, Offset(surface.center.dx, surface.top + dy));
    }

    // Captions filled in along the clip.
    await open([
      'laugh',
    ], overlays: captions(words['talk']!, 2000, ['effect_highlight']));
    await panPlayheadTo(tester, 3000);
    await settle(tester, const Duration(seconds: 1));
    await shot('captions');

    // AI scene captions: places named on the timeline, then the sheet.
    final placeClips = ['palace', 'machu', 'santorini'];
    await open(
      placeClips,
      overlays: captions(words['place']!, 5300, ['effect_outline']),
    );
    await panPlayheadTo(tester, 3000);
    await shot('places');
    await open(placeClips);
    await panPlayheadTo(tester, 0);
    await tester.tap(find.byKey(const Key('timeline-auto-captions')));
    await settle(tester, const Duration(seconds: 2));
    await tester.tap(find.byIcon(Icons.landscape_outlined).first);
    await settle(tester, const Duration(seconds: 1));
    await shot('scene_sheet');
    AppNavigator.key.currentState!.pop();
    await settle(tester, const Duration(seconds: 1));

    // The whole tool row with a clip selected.
    await open(['hat', 'sunset', 'desert']);
    await selectClipAt(tester, 3000);
    await settle(tester, const Duration(seconds: 1));
    await shot('tools');

    // Text looks.
    await open(['pink']);
    await panPlayheadTo(tester, 1500);
    await tester.tap(find.byTooltip(l10n(tester).addText).first);
    await settle(tester, const Duration(seconds: 3));
    final hide = find.byIcon(Icons.keyboard_hide_rounded).hitTestable();
    if (hide.evaluate().isNotEmpty) await tester.tap(hide.first);
    await settle(tester, const Duration(seconds: 2));
    await tester.tap(find.byType(EditorDockTile).hitTestable().at(1));
    await settle(tester, const Duration(seconds: 2));
    if (hide.evaluate().isNotEmpty) await tester.tap(hide.first);
    await settle(tester, const Duration(seconds: 2));
    await shot('text');

    // All captions on one page.
    await page(
      'batch',
      TextBatchEditScreen(
        onNarration: null,
        overlays: captions(words['diary']!, 2000, [
          'effect_highlight',
          'effect_pop_green',
          'effect_news',
          'effect_outline',
        ]),
      ),
      3,
    );

    // Transitions on the cut.
    await open(['desert', 'sunset']);
    final cutMs = timelineSegments(tester).first.duration.inMilliseconds;
    await panPlayheadTo(tester, cutMs);
    await tapCentre(27);
    await settle(tester, const Duration(seconds: 7));
    final tiles = find.byWidgetPredicate(
      (w) => w.runtimeType.toString() == '_TransitionTile',
    );
    await tester.tap(tiles.at(7));
    await settle(tester, const Duration(seconds: 3));
    await shot('transitions');

    // Music list.
    await open(['pinksky']);
    await tester.tap(find.byTooltip(l10n(tester).addMusic).first);
    await settle(tester, const Duration(seconds: 6));
    // The list comes from the server; wait for it.
    for (
      var i = 0;
      i < 15 && find.byType(CircularProgressIndicator).evaluate().isNotEmpty;
      i++
    ) {
      await settle(tester, const Duration(seconds: 2));
    }
    await shot('music');
    AppNavigator.key.currentState!.pop();
    await settle(tester, const Duration(seconds: 1));

    // Frame ratio bar.
    await open(['curly']);
    await panPlayheadTo(tester, 2000);
    await tester.tap(find.text(l10n(tester).canvasRatioOriginal).first);
    await settle(tester, const Duration(seconds: 2));
    await shot('ratio');

    // Share screen.
    await open(['hood']);
    final project = await loadSaved(created.last);
    await page(
      'share',
      ExportShareScreen(
        project: project,
        preparedExportPath: await media('hood'),
      ),
      9,
    );
  }, timeout: const Timeout(Duration(minutes: 12)));
}

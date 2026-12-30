import 'dart:io';

import 'package:aveditor/l10n/app_localizations.dart';
import 'package:aveditor/main.dart';
import 'package:aveditor/models/text_overlay.dart';
import 'package:aveditor/navigation/app_navigator.dart';
import 'package:aveditor/screens/editor_screen.dart';
import 'package:aveditor/services/auto_cut/auto_cut_service.dart';
import 'package:aveditor/services/auto_cut/auto_cut_theme_service.dart';
import 'package:aveditor/services/export_service.dart';
import 'package:aveditor/services/media_pick_batch.dart';
import 'package:aveditor/services/native_video_engine.dart';
import 'package:aveditor/widgets/auto_cut_controls.dart';
import 'package:aveditor/widgets/effect_panel.dart';
import 'package:aveditor/widgets/timeline_widget.dart';
import 'package:aveditor/widgets/video_effect_paint.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:image/image.dart' as img;

import 'support/effect_catalog.dart';
import 'support/fixtures.dart';
import 'support/harness.dart';

/// TEST_CASES.md — EF. Effects and colour looks.
void main() {
  initBinding();

  setUp(() => AutoCutThemeService.shared.useForTest(effectCatalogJson));

  Future<void> tapKey(WidgetTester tester, String key, {int ms = 700}) async {
    final target = find.byKey(Key(key));
    await tester.ensureVisible(target);
    await settle(tester, const Duration(milliseconds: 300));
    await tester.tap(target);
    await settle(tester, Duration(milliseconds: ms));
  }

  testWidgets('EF1–EF4 pick, look, undo, export', (tester) async {
    await ensureFirebase();
    final fixtures = await Fixtures.create();
    final id = await storage.createFromImports(
      MediaPickBatch.paths([
        await fixtures.solidVideo(
          'ef_red.mp4',
          color: '0x3060C0',
          width: 1080,
          height: 1920,
          seconds: 6,
        ),
      ]),
    );
    await pushEditor(tester, id);
    List<TextOverlay> overlays() =>
        tester.widget<TimelineWidget>(find.byType(TimelineWidget)).overlays;
    final length = NativeVideoEngine.instance.duration;

    // EF1: the effect covers the whole video and plays.
    await tapKey(tester, 'editor-tool-effect');
    expect(find.byType(EffectPanel), findsOneWidget);
    expect(find.byType(TimelineWidget), findsNothing);
    await tapKey(tester, 'effect-gold_glitter', ms: 1200);
    expect(NativeVideoEngine.instance.isPlaying, isTrue);
    expect(find.byType(VideoEffectView), findsWidgets);
    await screenshot(tester, 'EF1_glitter');

    // EF2: a look, on the picture but not on the effect.
    await tester.tap(find.text(l10n(tester).effectTabLooks));
    await settle(tester, const Duration(milliseconds: 600));
    await tapKey(tester, 'look-golden_hour');
    await screenshot(tester, 'EF2_golden_hour');
    await tapKey(tester, 'effect-panel-close');

    // EF3: on the timeline like any other item.
    final effect = overlays().single;
    expect(effect.effect?.id, 'gold_glitter');
    expect(effect.end.inMilliseconds, closeTo(length.inMilliseconds, 50));
    expect(find.byKey(const Key('selection-edit')), findsOneWidget);
    expect(find.byKey(const Key('selection-delete')), findsOneWidget);
    await screenshot(tester, 'EF3_timeline');
    await tester.tap(find.byKey(const Key('selection-delete')));
    await settle(tester, const Duration(milliseconds: 500));
    expect(overlays(), isEmpty);
    await undo(tester);
    expect(overlays(), hasLength(1));
    await settle(tester, const Duration(seconds: 1));

    // EF4: the exported picture has the preview's colours.
    final saved = await loadSaved(id);
    expect(saved.look?.id, 'golden_hour');
    final watch = Stopwatch()..start();
    int? drawnMs;
    final out = await const ExportService().exportToFile(
      saved,
      onProgress: (p) {
        if (p >= ExportService.encodeStart) {
          drawnMs ??= watch.elapsedMilliseconds;
        }
      },
    );
    reportValue('EF4_effect_drawn_ms', drawnMs!);
    reportValue('EF4_export_ms', watch.elapsedMilliseconds);
    final plain = await const ExportService().exportToFile(
      saved.copyWith(overlays: []),
    );
    final frame = await fixtures.frameAt(plain, const Duration(seconds: 2));
    final (r, g, b) = Fixtures.colorAt(frame, 0.5, 0.5);
    final m = saved.look!.matrix;
    int expected(int row) =>
        (m[row * 5] * 0x30 +
                m[row * 5 + 1] * 0x60 +
                m[row * 5 + 2] * 0xC0 +
                m[row * 5 + 4])
            .round()
            .clamp(0, 255);
    debugPrint(
      'EF4 exported $r,$g,$b wanted '
      '${expected(0)},${expected(1)},${expected(2)}',
    );
    // Encoding shifts colours a little.
    expect(r, closeTo(expected(0), 14));
    expect(g, closeTo(expected(1), 14));
    expect(b, closeTo(expected(2), 14));

    final glitter = await fixtures.frameAt(out, const Duration(seconds: 2));
    reportFrame('EF4_export', glitter);
    int bright(List<int> png) {
      final image = img.decodePng(Uint8List.fromList(png))!;
      return image.where((p) => p.r > 200 && p.g > 150).length;
    }

    expect(bright(frame), 0);
    expect(bright(glitter), greaterThan(200));
  });

  testWidgets('EF5–EF6 one clip, every theme on it', (tester) async {
    await ensureFirebase();
    await skipCoachMarks();
    await tester.pumpWidget(const AveditorApp());
    AppNavigator.key.currentState!.popUntil((route) => route.isFirst);
    await settle(tester, const Duration(seconds: 1));
    // The app's own load may have put the deployed list in meanwhile.
    AutoCutThemeService.shared.useForTest(effectCatalogJson);
    final themes = AutoCutThemeService.shared.themes;
    final clip = File('${Directory.systemTemp.path}/ef_real.mp4');
    final data = await rootBundle.load('assets/showcase/garni.mp4');
    await clip.writeAsBytes(Uint8List.sublistView(data));
    final result = await AutoCutService().create(
      MediaPickBatch.paths([clip.path]),
      themes,
    );
    expect(result.pictures.keys, themes.map((t) => t.id));
    // Twelve seconds of video are enough for every theme to fill its time.
    for (final MapEntry(:key, :value) in result.lengths.entries) {
      debugPrint('EF5 $key about $value');
      expect(value, greaterThan(const Duration(seconds: 13)), reason: key);
    }
    AppNavigator.key.currentState!.push(
      MaterialPageRoute<void>(
        builder: (_) =>
            EditorScreen(projectId: result.projectId, autoCut: result),
      ),
    );
    final panel = find.byType(AutoCutThemePanel);
    await pumpUntil(
      tester,
      () => panel.evaluate().isNotEmpty,
      reason: 'theme panel',
    );
    await waitForNativePreview(tester);
    AutoCutThemePanel shown() => tester.widget<AutoCutThemePanel>(panel);
    await screenshot(tester, 'EF5_themes');

    for (final id in ['cinematic', 'party', 'street']) {
      await tapKey(tester, 'auto-cut-theme-$id');
      await pumpUntil(
        tester,
        () => shown().selectedId == id && shown().loadingId == null,
        reason: '$id made',
        // Slow phones take up to 20 s to fetch and read a song.
        timeout: const Duration(seconds: 60),
      );
      await settle(tester, const Duration(milliseconds: 1500));
      await screenshot(tester, 'EF5_$id');
      final theme = themes.firstWhere((t) => t.id == id);
      final project = await loadSaved(result.projectId);
      expect(project.look?.id, theme.lookId);
      expect(project.overlays.single.effect?.id, theme.effectId);
      final made = shown().made[id]!;
      final told = result.lengths[id]!;
      debugPrint('EF5 $id told $told made $made');
      expect((made - told).inMilliseconds.abs(), lessThan(2500));
      final l10n = AppLocalizations.of(tester.element(panel));
      expect(
        find.text(l10n.autoCutSeconds((made.inMilliseconds / 1000).round())),
        findsWidgets,
      );
    }
    expect(find.byKey(const Key('auto-cut-tried')), findsNWidgets(3));

    // EF6: play button, and the selected tile leads to the timeline.
    final engine = NativeVideoEngine.instance;
    final wasPlaying = engine.isPlaying;
    await tapKey(tester, 'auto-cut-play');
    expect(engine.isPlaying, !wasPlaying);
    await tapKey(tester, 'auto-cut-theme-street', ms: 2000);
    expect(panel, findsNothing);
    expect(find.byType(TimelineWidget), findsOneWidget);
    await screenshot(tester, 'EF6_timeline');
  });
}

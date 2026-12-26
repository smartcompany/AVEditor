import 'dart:convert';
import 'dart:io';
import 'dart:ui' as ui;

import 'package:aveditor/l10n/app_localizations.dart';
import 'package:aveditor/models/clip_segment.dart';
import 'package:aveditor/models/export_quality_profile.dart';
import 'package:aveditor/models/text_overlay.dart';
import 'package:aveditor/models/video_effect.dart';
import 'package:aveditor/models/video_project.dart';
import 'package:aveditor/services/editor_history.dart';
import 'package:aveditor/services/export_service.dart';
import 'package:aveditor/services/overlay_raster_service.dart';
import 'package:aveditor/utils/music_timeline_ops.dart';
import 'package:aveditor/widgets/effect_panel.dart';
import 'package:aveditor/widgets/video_effect_paint.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

Map<String, Object?> _layer([Map<String, Object?> change = const {}]) => {
  'shape': 'dot',
  'colors': ['#FFC94D'],
  'count': 60,
  'size': [0.02, 0.1],
  'opacity': 1,
  'cycles': 2,
  'drift': [0, 0.3],
  'sway': 0.01,
  'spin': 0,
  ...change,
};

Map<String, Object?> _effect([Map<String, Object?> change = const {}]) => {
  'id': 'gold',
  'titles': {'ko': '골드', 'en': 'Gold'},
  'colors': ['#5A3E12', '#1C1206'],
  'loopMs': 3000,
  'layers': [_layer()],
  ...change,
};

const _look = {
  'id': 'mono',
  'titles': {'en': 'Mono'},
  'matrix': [
    0.2, 0.7, 0.1, 0, 0, //
    0.2, 0.7, 0.1, 0, 0, //
    0.2, 0.7, 0.1, 0, 0, //
    0, 0, 0, 1, 0, //
  ],
};

TextOverlay _overlay({Duration end = const Duration(seconds: 4)}) =>
    TextOverlay(
      text: '',
      kind: OverlayKind.effect,
      effect: VideoEffect.tryParse(_effect()),
      start: Duration.zero,
      end: end,
    );

Future<List<int>> _pixels(VideoEffect effect, Duration at) async {
  final recorder = ui.PictureRecorder();
  paintVideoEffect(Canvas(recorder), const Size(90, 160), effect, at);
  final image = await recorder.endRecording().toImage(90, 160);
  final data = await image.toByteData();
  return data!.buffer.asUint8List();
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  test('effects and looks survive saving', () {
    final effect = VideoEffect.tryParse(_effect())!;
    expect(effect.title('ko'), '골드');
    expect(effect.title('ja'), 'Gold');
    expect(
      VideoEffect.tryParse(jsonDecode(jsonEncode(effect.toJson())))!.toJson(),
      effect.toJson(),
    );
    final saved = TextOverlay.fromJson(
      jsonDecode(jsonEncode(_overlay().toJson())) as Map<String, dynamic>,
    );
    expect(saved.isEffect, isTrue);
    expect(saved.effect!.toJson(), effect.toJson());
    expect(saved.copyWith(end: Duration.zero).effect, isNotNull);
    expect(saved.duplicate().effect, isNotNull);
  });

  test('entries this app cannot draw are dropped', () {
    for (final bad in [
      _effect({'loopMs': 100}),
      _effect({'layers': <Object>[]}),
      for (final change in [
        {'shape': 'dragon'},
        {'count': 100000},
        {
          'size': [0, 0],
        },
        {'colors': <Object>[]},
        {'cycles': 1.5},
      ])
        _effect({
          'layers': [_layer(change)],
        }),
    ]) {
      expect(VideoEffect.tryParse(bad), isNull, reason: '$bad');
    }
    expect(
      VideoLook.tryParse({
        ..._look,
        'matrix': [1, 2],
      }),
      isNull,
    );
  });

  test('drawing moves, and the loop has no seam', () async {
    await VideoEffectSprites.shared.ensure();
    final effect = VideoEffect.tryParse(_effect())!;
    final start = await _pixels(effect, Duration.zero);
    expect(start.any((v) => v != 0), isTrue);
    expect(
      await _pixels(effect, const Duration(milliseconds: 400)),
      isNot(start),
    );
    expect(await _pixels(effect, effect.loop), start);
    final last = await _pixels(
      effect,
      effect.loop - const Duration(milliseconds: 1),
    );
    var worst = 0;
    for (var i = 0; i < start.length; i++) {
      final gap = (start[i] - last[i]).abs();
      if (gap > worst) worst = gap;
    }
    expect(worst, lessThan(30));
  });

  test('the export gets one loop, drawn once per effect', () async {
    final dir = await Directory.systemTemp.createTemp('effect_test');
    addTearDown(() => dir.delete(recursive: true));
    final rasters = await const OverlayRasterService().renderAll(
      [_overlay(), _overlay()],
      width: 108,
      height: 192,
      outputDir: dir,
    );
    expect(rasters, hasLength(2));
    expect(rasters.first.loop, isTrue);
    expect(rasters.first.frameCount, 72);
    expect(rasters.first.sequenceDurationMs, 3000);
    expect(rasters.last.sequenceDir!.path, rasters.first.sequenceDir!.path);
    expect(rasters.first.sequenceDir!.listSync(), hasLength(72));
  });

  test('project: look is saved and undone, effects add no length', () {
    final project = VideoProject(
      id: 'p',
      sourcePath: '/tmp/p/source.mp4',
      duration: const Duration(seconds: 3),
      segments: [
        ClipSegment(start: Duration.zero, end: const Duration(seconds: 3)),
      ],
      overlays: [_overlay(end: const Duration(seconds: 9))],
    );
    expect(
      projectSequenceDuration(
        segments: project.segments,
        sourceDuration: project.duration,
        overlays: project.overlays,
      ),
      const Duration(seconds: 3),
    );
    final before = EditorSnapshot.fromProject(project);
    project.look = VideoLook.tryParse(_look);
    expect(project.copyWith().look?.id, 'mono');
    final loaded = VideoProject.fromJson(
      jsonDecode(jsonEncode(project.toJson())) as Map<String, dynamic>,
      sourcePath: project.sourcePath,
    );
    expect(loaded.look?.matrix, project.look!.matrix);
    before.applyTo(project);
    expect(project.look, isNull);
  });

  test('a look needs a real export, not a copy of the file', () {
    final quality = ExportQualityProfile.values.firstWhere(
      (q) => q.allowsStreamCopy,
    );
    final project = VideoProject(
      id: 'p',
      sourcePath: '/tmp/p/source.mp4',
      duration: const Duration(seconds: 3),
    );
    bool copies() => ExportService.canStreamCopy(
      project: project,
      rasters: const [],
      quality: quality,
    );
    expect(copies(), isTrue);
    project.look = VideoLook.tryParse(_look);
    expect(copies(), isFalse);
  });

  testWidgets('panel on a small phone', (tester) async {
    tester.view
      ..physicalSize = const Size(320, 568)
      ..devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    final picks = <String?>[];
    await tester.pumpWidget(
      MaterialApp(
        locale: const Locale('ko'),
        localizationsDelegates: AppLocalizations.localizationsDelegates,
        supportedLocales: AppLocalizations.supportedLocales,
        home: Scaffold(
          bottomNavigationBar: EffectPanel(
            effects: [VideoEffect.tryParse(_effect())!],
            looks: [VideoLook.tryParse(_look)!],
            effectId: 'gold',
            lookId: null,
            onEffect: (effect) => picks.add(effect?.id),
            onLook: (look) => picks.add(look?.id),
            onClose: () => picks.add('close'),
          ),
        ),
      ),
    );
    await tester.tap(find.byKey(const Key('effect-gold')));
    await tester.tap(find.byKey(const Key('effect-none')));
    await tester.tap(find.text('색감'));
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const Key('look-mono')));
    await tester.tap(find.byKey(const Key('effect-panel-close')));
    expect(picks, ['gold', null, 'mono', 'close']);
    expect(tester.takeException(), isNull);
  });

  testWidgets('only paid tiles carry a plan badge', (tester) async {
    await tester.pumpWidget(
      MaterialApp(
        localizationsDelegates: AppLocalizations.localizationsDelegates,
        supportedLocales: AppLocalizations.supportedLocales,
        locale: const Locale('ko'),
        home: Scaffold(
          bottomNavigationBar: EffectPanel(
            effects: [
              VideoEffect.tryParse(_effect())!,
              VideoEffect.tryParse(
                _effect({'id': 'rare', 'accessTier': 'plus'}),
              )!,
            ],
            looks: [
              VideoLook.tryParse(_look)!,
              VideoLook.tryParse({
                ..._look,
                'id': 'dusk',
                'accessTier': 'plus',
              })!,
            ],
            effectId: null,
            lookId: null,
            onEffect: (_) {},
            onLook: (_) {},
            onClose: () {},
          ),
        ),
      ),
    );
    Finder badge(String tile) =>
        find.descendant(of: find.byKey(Key(tile)), matching: find.text('Plus'));
    expect(badge('effect-rare'), findsOneWidget);
    expect(badge('effect-gold'), findsNothing);
    expect(badge('effect-none'), findsNothing);
    expect(find.bySemanticsLabel('골드, Plus'), findsOneWidget);
  });
}

import 'dart:async';
import 'dart:io';
import 'dart:typed_data';

import 'package:aveditor/l10n/app_localizations.dart';
import 'package:aveditor/models/project_music.dart';
import 'package:aveditor/models/text_overlay.dart';
import 'package:aveditor/screens/editor_screen.dart';
import 'package:aveditor/services/project_storage_service.dart';
import 'package:aveditor/theme/app_theme.dart';
import 'package:aveditor/widgets/timeline_widget.dart';
import 'package:aveditor/widgets/video_preview.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'support/editor_channels.dart';

/// One second of 16-bit mono silence at 22.05 kHz.
Uint8List _wav() {
  const rate = 22050;
  final b = ByteData(44 + rate * 2);
  void str(int at, String s) {
    for (var i = 0; i < 4; i++) {
      b.setUint8(at + i, s.codeUnitAt(i));
    }
  }

  str(0, 'RIFF');
  b.setUint32(4, 36 + rate * 2, Endian.little);
  str(8, 'WAVE');
  str(12, 'fmt ');
  b.setUint32(16, 16, Endian.little);
  b.setUint16(20, 1, Endian.little);
  b.setUint16(22, 1, Endian.little);
  b.setUint32(24, rate, Endian.little);
  b.setUint32(28, rate * 2, Endian.little);
  b.setUint16(32, 2, Endian.little);
  b.setUint16(34, 16, Endian.little);
  str(36, 'data');
  b.setUint32(40, rate * 2, Endian.little);
  return b.buffer.asUint8List();
}

void main() {
  testWidgets('a new narration takes the place of the old one', (tester) async {
    SharedPreferences.setMockInitialValues({
      'editor_onboarding_seen_v1': true,
      'analytics_install_id': 'test-install-0001',
    });
    tester.view.physicalSize = const Size(1170, 2532);
    tester.view.devicePixelRatio = 3;
    addTearDown(tester.view.reset);
    final docs = Directory.systemTemp.createTempSync('editor_narration');
    addTearDown(() => docs.deleteSync(recursive: true));
    mockEditorChannels(docs);
    tester.binding.defaultBinaryMessenger.setMockMethodCallHandler(
      const MethodChannel('aveditor/speech_synth'),
      (call) async {
        if (call.method == 'voices') {
          return [
            {
              'id': 'v',
              'name': 'Yuna',
              'language': 'ko-KR',
              'gender': 'female',
              'quality': 1,
            },
          ];
        }
        if (call.method == 'synthesize') {
          File(
            (call.arguments as Map)['path'] as String,
          ).writeAsBytesSync(_wav());
        }
        return true;
      },
    );
    // No network here: the caption's face is found as downloaded earlier.
    File('assets/fonts/DMSans-Regular.ttf').copySync(
      '${docs.path}/NotoSansKR_700_'
      'ed93ef6659b28599d47e40d020b9f55d18a01d94fdd43c9c171e44a66ddc1d66.ttf',
    );
    final caption = TextOverlay(
      text: '처음 글',
      start: const Duration(seconds: 1),
      end: const Duration(seconds: 3),
    );
    const storage = ProjectStorageService();
    final id = (await tester.runAsync(() async {
      final id = await storage.createBlank();
      final project = (await storage.load(id))!;
      project.overlays.add(caption);
      project.musicTracks.add(
        ProjectMusic(
          title: 'mine',
          fileName: 'recording_a.m4a',
          clipDuration: const Duration(seconds: 2),
        ),
      );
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

    for (final words in ['고친 글', '또 고친 글']) {
      timeline().onEditLaneTexts!(caption.lane);
      final field = find.byKey(Key('text-batch-field-${caption.id}'));
      await settleWithFiles(tester, until: field);
      await settleWithFiles(tester);
      await tester.enterText(field, words);
      await tester.pump();
      await tester.tap(find.byKey(const Key('text-batch-save')));
      await settleWithFiles(
        tester,
        gone: find.byKey(const Key('text-batch-edit')),
      );
      timeline().onLaneVoice!(caption.lane);
      final device = find.byKey(const Key('narration-start-device'));
      await settleWithFiles(tester, until: device);
      await settleWithFiles(tester);
      await tester.tap(device);
      await settleWithFiles(
        tester,
        gone: find.byKey(const Key('narration-progress')),
      );
      await settleWithFiles(tester);

      expect(timeline().overlays.single.text, words);
      expect(timeline().musicTracks.map((m) => m.title), ['mine', words]);
    }

    // A selected caption leads to the same voice, on or off the screen, and its
    // button stays clear of the caption.
    final readAloud = find.byKey(const ValueKey('selection-read-aloud'));
    final sheet = find.byKey(const Key('narration-sheet'));
    final middle = tester.getCenter(find.byType(VideoPreviewWithOverlays)).dy;
    for (final (at, dy, isOnTop) in [
      (Duration.zero, 0.6, false),
      (const Duration(seconds: 2), 0.6, true),
      (const Duration(seconds: 2), -0.6, false),
    ]) {
      timeline().onOverlayChanged(
        timeline().overlays.single.copyWith(offset: Offset(0, dy)),
      );
      timeline().onOverlaySelected!(timeline().overlays.single);
      timeline().onPlayheadChanged(at);
      await settleWithFiles(tester, until: readAloud);
      await settleWithFiles(tester);
      expect(
        tester.getCenter(readAloud).dy < middle,
        isOnTop,
        reason: 'at $at, dy $dy',
      );
      await tester.tap(readAloud);
      await settleWithFiles(tester, until: sheet);
      await settleWithFiles(tester);
      Navigator.of(tester.element(sheet)).pop();
      await settleWithFiles(tester, gone: sheet);
    }

    navigator.currentState!.pop();
    await settleWithFiles(tester, gone: find.byType(EditorScreen));
    await settleWithFiles(tester);
  });
}

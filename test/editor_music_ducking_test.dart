import 'dart:async';
import 'dart:io';

import 'package:aveditor/l10n/app_localizations.dart';
import 'package:aveditor/models/project_music.dart';
import 'package:aveditor/screens/editor_screen.dart';
import 'package:aveditor/services/project_storage_service.dart';
import 'package:aveditor/theme/app_theme.dart';
import 'package:aveditor/widgets/timeline_widget.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'support/editor_channels.dart';

void main() {
  testWidgets('selected music can be lowered while speaking', (tester) async {
    SharedPreferences.setMockInitialValues({'editor_onboarding_seen_v1': true});
    final docs = Directory.systemTemp.createTempSync('editor_duck');
    addTearDown(() => docs.deleteSync(recursive: true));
    mockEditorChannels(docs);
    const storage = ProjectStorageService();
    const length = Duration(seconds: 5);
    final id = (await tester.runAsync(() async {
      final id = await storage.createBlank();
      final project = (await storage.load(id))!;
      project.musicTracks.addAll([
        ProjectMusic(
          title: 'song',
          fileName: 'music_a.mp3',
          clipDuration: length,
        ),
        ProjectMusic(
          title: 'line',
          fileName: 'narration_a.wav',
          clipDuration: length,
          lane: 1,
        ),
      ]);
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
        MaterialPageRoute<void>(
          builder: (_) => EditorScreen(projectId: id, startEmpty: true),
        ),
      ),
    );
    await settleWithFiles(tester, until: find.byType(TimelineWidget));
    await settleWithFiles(tester);

    TimelineWidget timeline() => tester.widget(find.byType(TimelineWidget));
    ProjectMusic song() =>
        timeline().musicTracks.firstWhere((m) => m.title == 'song');
    final button = find.byKey(const ValueKey('selection-duck'));

    timeline().onMusicSelected!(
      timeline().musicTracks.firstWhere((m) => m.isVoice),
    );
    await tester.pump();
    expect(button, findsNothing);

    // An older project: off until asked for.
    timeline().onMusicSelected!(song());
    await tester.pump();
    expect(find.text('말할 때 줄이기'), findsOneWidget);
    expect(song().duckUnderVoice, isNull);
    await tester.tap(button);
    await tester.pump();
    expect(song().duckUnderVoice, isTrue);
    await tester.tap(button);
    await tester.pump();
    expect(song().duckUnderVoice, isFalse);

    navigator.currentState!.pop();
    await settleWithFiles(tester, gone: find.byType(EditorScreen));
    await settleWithFiles(tester);
  });
}

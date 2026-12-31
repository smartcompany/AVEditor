import 'dart:async';
import 'dart:io';

import 'package:aveditor/l10n/app_localizations.dart';
import 'package:aveditor/models/text_overlay.dart';
import 'package:aveditor/screens/editor_screen.dart';
import 'package:aveditor/services/project_storage_service.dart';
import 'package:aveditor/theme/app_theme.dart';
import 'package:aveditor/widgets/caption_style_picker.dart';
import 'package:aveditor/widgets/text_studio_panel.dart';
import 'package:aveditor/widgets/timeline_widget.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'support/editor_channels.dart';

void main() {
  testWidgets('the list moves all its captions at once, nothing else', (
    tester,
  ) async {
    SharedPreferences.setMockInitialValues({
      'editor_onboarding_seen_v1': true,
      'analytics_install_id': 'test-install-0001',
    });
    tester.view.physicalSize = const Size(1170, 2532);
    tester.view.devicePixelRatio = 3;
    addTearDown(tester.view.reset);
    final docs = Directory.systemTemp.createTempSync('editor_move_captions');
    addTearDown(() => docs.deleteSync(recursive: true));
    mockEditorChannels(docs);
    // No network here: the caption's face is found as downloaded earlier.
    File('assets/fonts/DMSans-Regular.ttf').copySync(
      '${docs.path}/NotoSansKR_700_'
      'ed93ef6659b28599d47e40d020b9f55d18a01d94fdd43c9c171e44a66ddc1d66.ttf',
    );
    TextOverlay text(String words, int second, {int lane = 0}) => TextOverlay(
      text: words,
      start: Duration(seconds: second),
      end: Duration(seconds: second + 1),
      offset: const Offset(0, 0.6),
      lane: lane,
    );
    final first = text('하나', 0);
    final second = text('둘', 1);
    final third = text('셋', 2);
    final title = text('제목', 0, lane: 1);
    const storage = ProjectStorageService();
    final id = (await tester.runAsync(() async {
      final id = await storage.createBlank();
      final project = (await storage.load(id))!;
      project.overlays.addAll([second, first, third, title]);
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

    Map<String, double> places() => {
      for (final o in timeline().overlays) o.text: o.offset.dy,
    };

    timeline().onEditLaneTexts!(0);
    final button = find.byKey(const Key('text-batch-move-all'));
    await settleWithFiles(tester, until: button);
    await settleWithFiles(tester);
    await tester.tap(button);
    final box = find.byType(ApplyToAllCheckbox);
    await settleWithFiles(tester, until: box);
    await settleWithFiles(tester);
    expect(tester.widget<ApplyToAllCheckbox>(box).value, isTrue);
    final studio = tester.widget<TextStudioPanel>(find.byType(TextStudioPanel));
    expect(studio.overlay.text, '하나');

    timeline().onOverlayChanged(
      studio.overlay.copyWith(offset: const Offset(0, -0.4)),
    );
    await tester.pump();
    expect(places()['둘'], 0.6);
    studio.onConfirm!();
    final list = find.byKey(const Key('text-batch-edit'));
    await settleWithFiles(tester, until: list);
    await settleWithFiles(tester);
    expect(places(), {'하나': -0.4, '둘': -0.4, '셋': -0.4, '제목': 0.6});

    Navigator.of(tester.element(list)).pop();
    await settleWithFiles(tester, gone: list);
    navigator.currentState!.pop();
    await settleWithFiles(tester, gone: find.byType(EditorScreen));
    await settleWithFiles(tester);
  });
}

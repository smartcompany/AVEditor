import 'dart:convert';
import 'dart:io';

import 'package:aveditor/l10n/app_localizations.dart';
import 'package:aveditor/l10n/app_localizations_ko.dart';
import 'package:aveditor/screens/auto_cut_editor.dart';
import 'package:aveditor/screens/editor_screen.dart';
import 'package:aveditor/services/auto_cut/auto_cut_service.dart';
import 'package:aveditor/services/auto_cut/auto_cut_theme_service.dart';
import 'package:aveditor/services/media_pick_batch.dart';
import 'package:aveditor/services/project_storage_service.dart';
import 'package:aveditor/services/video_import_service.dart';
import 'package:aveditor/theme/app_theme.dart';
import 'package:aveditor/widgets/auto_cut_controls.dart';
import 'package:aveditor/widgets/gallery_purpose_note.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'support/editor_channels.dart';

class _Gallery extends VideoImportService {
  final picks = <List<String>>[];

  @override
  Future<MediaPickBatch> pickFromGallery(
    BuildContext context, {
    bool askSource = false,
    double? frameAspect,
    GalleryPurpose? purpose,
    VoidCallback? onPicked,
    VoidCallback? onSystemPicker,
  }) async => MediaPickBatch.paths(picks.removeAt(0));
}

const _storage = ProjectStorageService();

Map<String, Object?> _theme(String id) => {
  'id': id,
  'titles': {'en': id},
  'emoji': 'x',
  'colors': ['#000000', '#FFFFFF'],
  'musicGenre': 'happy',
  'clipMs': 2000,
  'transitionIds': <String>[],
  'transitionMs': 300,
  'transitionEvery': 1,
};

void main() {
  testWidgets('other files take the place of the picked ones', (tester) async {
    SharedPreferences.setMockInitialValues({'editor_onboarding_seen_v1': true});
    final docs = Directory.systemTemp.createTempSync('auto_cut_change');
    addTearDown(() => docs.deleteSync(recursive: true));
    mockEditorChannels(docs);
    AutoCutThemeService.shared.useForTest(
      jsonEncode({
        'version': 1,
        'items': [_theme('one'), _theme('two')],
      }),
    );
    String photo(String name) {
      final file = File('${docs.path}/$name.png')
        ..writeAsBytesSync(File('assets/splash_logo.png').readAsBytesSync());
      return file.path;
    }

    final first = (await tester.runAsync(
      () => AutoCutService().create(
        MediaPickBatch.paths([photo('a')]),
        AutoCutThemeService.shared.themes,
        themeId: 'two',
      ),
    ))!;
    final gallery = _Gallery();
    await tester.pumpWidget(
      MaterialApp(
        theme: AppTheme.dark(),
        locale: const Locale('ko'),
        localizationsDelegates: AppLocalizations.localizationsDelegates,
        supportedLocales: AppLocalizations.supportedLocales,
        // Home lies under the editor.
        home: Scaffold(
          body: AutoCutEditor(autoCut: first, importService: gallery),
        ),
      ),
    );
    final panel = find.byType(AutoCutThemePanel);
    await settleWithFiles(tester, until: panel);
    await settleWithFiles(tester);
    final change = find.byKey(const Key('auto-cut-change-video'));
    final cover = find.byType(AutoCutMakingCover);
    EditorScreen editor() => tester.widget(find.byType(EditorScreen));
    Future<void> tapChange(List<String> paths) async {
      gallery.picks.add(paths);
      await tester.tap(change);
      await tester.pump();
      await settleWithFiles(tester, gone: cover);
      await settleWithFiles(tester);
    }

    // The gallery closed without a pick: the cut is as before.
    await tapChange([]);
    expect(cover, findsNothing);
    expect(editor().projectId, first.projectId);

    // A file that cannot be read: said so, and as before.
    await tapChange(['${docs.path}/missing.png']);
    expect(cover, findsNothing);
    expect(find.byType(SnackBar), findsOneWidget);
    expect(editor().projectId, first.projectId);
    expect(await tester.runAsync(_storage.listSummaries), hasLength(1));

    // Two other photos: cut in the same theme, and the first is gone.
    await tapChange([photo('b'), photo('c')]);
    await settleWithFiles(tester, gone: cover);
    await settleWithFiles(tester);
    expect(cover, findsNothing);
    final next = editor();
    expect(next.projectId, isNot(first.projectId));
    expect(next.autoCut!.first.themeId, 'two');
    expect(next.autoCut!.footage, hasLength(2));
    expect(tester.widget<AutoCutThemePanel>(panel).selectedId, 'two');
    expect(change, findsOneWidget);
    final left = (await tester.runAsync(_storage.listSummaries))!;
    expect(left.map((project) => project.id), [next.projectId]);

    // Only among the themes, not on the timeline.
    // A message about the missing music may still lie over the button.
    tester.widget<AutoCutThemePanel>(panel).video!.onEdit();
    await settleWithFiles(tester);
    expect(change, findsNothing);
    final l10n = AppLocalizationsKo();
    expect(find.text(l10n.videoLoadError), findsNothing);

    // Back without saving: the themes again.
    final save = find.byKey(const Key('editor-save-project'));
    expect(save, findsOneWidget);
    await tester.tap(find.byTooltip(l10n.autoCutThemeTitle));
    await settleWithFiles(tester);
    expect(change, findsOneWidget);
    tester.widget<AutoCutThemePanel>(panel).video!.onEdit();
    await settleWithFiles(tester);

    // Cancelled: nothing is saved under a name.
    await tester.tap(save);
    await settleWithFiles(tester, until: find.byType(AlertDialog));
    await tester.tap(find.text(l10n.cancel));
    await settleWithFiles(tester);
    expect(save, findsOneWidget);

    // Saved: the name in its place, and back no longer goes to the themes.
    await tester.tap(save);
    await settleWithFiles(tester, until: find.byType(AlertDialog));
    await tester.enterText(find.byType(TextField), 'trip');
    await tester.tap(find.text(l10n.save));
    await settleWithFiles(tester);
    expect(save, findsNothing);
    expect(find.text('trip'), findsOneWidget);
    expect(find.byTooltip(l10n.autoCutThemeTitle), findsNothing);
    expect(find.byTooltip(l10n.editorExit), findsOneWidget);
    final saved = (await tester.runAsync(_storage.listSummaries))!;
    expect(saved.single.name, 'trip');
    await tester.pumpWidget(const SizedBox());
    await settleWithFiles(tester);
  });
}

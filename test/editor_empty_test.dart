import 'dart:async';
import 'dart:io';

import 'package:aveditor/l10n/app_localizations.dart';
import 'package:aveditor/l10n/app_localizations_ko.dart';
import 'package:aveditor/models/text_overlay.dart';
import 'package:aveditor/screens/editor_screen.dart';
import 'package:aveditor/services/media_pick_batch.dart';
import 'package:aveditor/services/project_storage_service.dart';
import 'package:aveditor/services/video_import_service.dart';
import 'package:aveditor/theme/app_theme.dart';
import 'package:aveditor/widgets/full_view_controls.dart';
import 'package:aveditor/widgets/timeline_widget.dart';
import 'package:aveditor/widgets/gallery_purpose_note.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'support/editor_channels.dart';

class _Gallery extends VideoImportService {
  final asked = <bool>[];
  List<String> next = const [];

  @override
  Future<MediaPickBatch> pickFromGallery(
    BuildContext context, {
    bool askSource = false,
    double? frameAspect,
    GalleryPurpose? purpose,
    VoidCallback? onPicked,
    VoidCallback? onSystemPicker,
  }) async {
    asked.add(askSource);
    return MediaPickBatch.paths(next);
  }
}

const _storage = ProjectStorageService();
final _l10n = AppLocalizationsKo();
final _addVideo = find.byKey(const Key('editor-add-video'));

Future<_Gallery> _open(
  WidgetTester tester,
  String id, {
  bool isNew = true,
}) async {
  final gallery = _Gallery();
  await tester.pumpWidget(
    MaterialApp(
      theme: AppTheme.dark(),
      locale: const Locale('ko'),
      localizationsDelegates: AppLocalizations.localizationsDelegates,
      supportedLocales: AppLocalizations.supportedLocales,
      home: Builder(
        builder: (context) => TextButton(
          onPressed: () => Navigator.of(context).push(
            MaterialPageRoute<void>(
              builder: (_) => EditorScreen(
                projectId: id,
                importService: gallery,
                isNew: isNew,
              ),
            ),
          ),
          child: const Text('open'),
        ),
      ),
    ),
  );
  await tester.tap(find.text('open'));
  await settleWithFiles(tester, until: find.byType(TimelineWidget));
  await settleWithFiles(tester);
  return gallery;
}

/// One test: the video engine is shared, and work left in it by one test
/// never ends in the next.
void main() {
  testWidgets('a project that starts without a video', (tester) async {
    SharedPreferences.setMockInitialValues({'editor_onboarding_seen_v1': true});
    final docs = Directory.systemTemp.createTempSync('editor_empty');
    addTearDown(() => docs.deleteSync(recursive: true));
    mockEditorChannels(docs);
    Future<void> leave({Finder? until, Finder? gone}) async {
      await tester.tap(find.byTooltip(_l10n.editorExit));
      await settleWithFiles(tester, until: until, gone: gone);
      await settleWithFiles(tester);
    }

    final editor = find.byType(EditorScreen);
    final hasClip = find.byWidgetPredicate(
      (widget) => widget is TimelineWidget && widget.segments.isNotEmpty,
    );

    // Nothing added: leaving asks nothing and keeps nothing.
    var id = (await tester.runAsync(_storage.createBlank))!;
    final gallery = await _open(tester, id);
    expect(find.text(_l10n.videoLoadError), findsNothing);

    // Leaving the app: logged once, on the way out only.
    final lines = <String>[];
    final print = debugPrint;
    debugPrint = (message, {wrapWidth}) => lines.add('$message');
    [
      AppLifecycleState.inactive,
      AppLifecycleState.hidden,
      AppLifecycleState.paused,
      AppLifecycleState.hidden,
      AppLifecycleState.inactive,
      AppLifecycleState.resumed,
    ].forEach(tester.binding.handleAppLifecycleStateChanged);
    debugPrint = print;
    final left = lines.where((line) => line.contains('editor_left'));
    expect(left, hasLength(1));
    expect(left.single, contains('unsaved: true'));
    await settleWithFiles(tester);

    expect(_addVideo, findsOneWidget);
    await tester.tap(_addVideo);
    await settleWithFiles(tester);
    expect(gallery.asked, [false]);
    expect(_addVideo, findsOneWidget);
    await leave(gone: editor);
    expect(find.byType(Dialog), findsNothing);
    expect(find.byType(EditorScreen), findsNothing);
    expect(await tester.runAsync(() => _storage.load(id)), isNull);

    // A text without a video. Opened from Home, so it is kept without a name.
    id = (await tester.runAsync(() async {
      final id = await _storage.createBlank();
      final project = (await _storage.load(id))!;
      project.overlays.add(
        TextOverlay(
          text: 'hello',
          start: Duration.zero,
          end: const Duration(seconds: 3),
        ),
      );
      await _storage.save(project);
      return id;
    }))!;
    await _open(tester, id, isNew: false);
    expect(_addVideo, findsOneWidget);

    // It plays without a video.
    TimelineWidget timeline() => tester.widget(find.byType(TimelineWidget));
    timeline().onTogglePlay!();
    await tester.pump(const Duration(milliseconds: 100));
    expect(timeline().isPlaying, isTrue);
    timeline().onTogglePlay!();
    await tester.pump();
    expect(timeline().isPlaying, isFalse);

    // Another text, by the tool.
    final addText = tester.getCenter(find.byTooltip(_l10n.addText));
    await runZonedGuarded(
      () => tester.tapAt(addText),
      // Fonts are not downloaded in tests.
      (error, _) => expect('$error', contains('font')),
    );
    await settleWithFiles(tester);
    expect(_addVideo, findsNothing);
    await leave(gone: editor);
    expect(find.byType(Dialog), findsNothing);
    final kept = await tester.runAsync(() => _storage.load(id));
    expect(kept?.overlays, hasLength(2));

    // The first file opens as if it had been picked on Home.
    final photo = File('${docs.path}/photo.png')
      ..writeAsBytesSync(File('assets/splash_logo.png').readAsBytesSync());
    id = (await tester.runAsync(_storage.createBlank))!;
    (await _open(tester, id)).next = [photo.path];
    await tester.tap(_addVideo);
    await settleWithFiles(tester, until: hasClip);
    await settleWithFiles(tester);
    expect(find.text(_l10n.videoLoadError), findsNothing);
    expect(_addVideo, findsNothing);
    expect(timeline().segments, hasLength(1));

    // Not saved: said before it goes, and staying keeps it.
    final warning = find.text(_l10n.projectUnsavedExit);
    await leave(until: warning);
    await tester.tap(find.byKey(const Key('unsaved-exit-stay')));
    await settleWithFiles(tester);
    expect(find.byType(EditorScreen), findsOneWidget);
    expect(await tester.runAsync(() => _storage.load(id)), isNotNull);
    await leave(until: warning);
    await tester.tap(find.byKey(const Key('unsaved-exit-leave')));
    await settleWithFiles(tester, gone: editor);
    await settleWithFiles(tester);
    expect(find.byType(EditorScreen), findsNothing);
    expect(await tester.runAsync(() => _storage.load(id)), isNull);

    // One tap saves it on the way out, under the name already filled in.
    id = (await tester.runAsync(_storage.createBlank))!;
    (await _open(tester, id)).next = [photo.path];
    await tester.tap(_addVideo);
    await settleWithFiles(tester, until: hasClip);
    await settleWithFiles(tester);
    await leave(until: warning);
    await tester.tap(find.byKey(const Key('unsaved-exit-save')));
    await settleWithFiles(tester, gone: editor);
    await settleWithFiles(tester);
    expect(find.byType(EditorScreen), findsNothing);
    expect(
      (await tester.runAsync(() => _storage.load(id)))?.name,
      _l10n.projectDefaultName(1),
    );

    // Saved: its name is a button that gives it another one, and it stays.
    id = (await tester.runAsync(_storage.createBlank))!;
    (await _open(tester, id)).next = [photo.path];
    final save = find.byKey(const Key('editor-save-project'));
    final rename = find.byKey(const Key('editor-rename-project'));
    expect(tester.widget<OutlinedButton>(save).enabled, isFalse);
    await tester.tap(_addVideo);
    await settleWithFiles(tester, until: hasClip);
    await settleWithFiles(tester);
    Future<void> name(Finder button, String name) async {
      await tester.tap(button);
      await settleWithFiles(tester, until: find.byType(AlertDialog));
      await tester.enterText(find.byType(TextField), name);
      await tester.tap(find.text(_l10n.save));
      await settleWithFiles(tester, gone: find.byType(AlertDialog));
      expect(find.byType(AlertDialog), findsNothing);
      await settleWithFiles(tester);
    }

    await name(save, 'trip');
    // Written down by then; until that the button waits.
    await settleWithFiles(tester, until: find.text(_l10n.projectSaved));
    await settleWithFiles(tester, gone: save);
    expect(save, findsNothing);
    expect(find.text('trip'), findsOneWidget);
    await name(rename, 'a much longer name than the title has room for');
    expect(tester.takeException(), isNull);

    // Asked only while the video fills the screen.
    final grip = find.byWidgetPredicate(
      (widget) => '${widget.runtimeType}' == '_DockResizeGrip',
    );
    await tester.drag(grip, const Offset(0, 1200));
    await settleWithFiles(tester, until: find.byType(FullViewControls));
    await settleWithFiles(tester);
    await leave(until: find.text(_l10n.editorExitConfirm));
    await tester.tap(find.text(_l10n.cancel));
    await settleWithFiles(tester);
    expect(editor, findsOneWidget);
    await tester.drag(grip, const Offset(0, -300));
    await settleWithFiles(tester, gone: find.byType(FullViewControls));
    await settleWithFiles(tester);
    await leave(gone: editor);
    expect(find.byType(Dialog), findsNothing);
    final saved = await tester.runAsync(() => _storage.load(id));
    expect(saved?.name, startsWith('a much longer'));
  });
}

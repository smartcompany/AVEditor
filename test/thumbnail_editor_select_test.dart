import 'dart:convert';

import 'package:aveditor/l10n/app_localizations.dart';
import 'package:aveditor/models/thumbnail_draft.dart';
import 'package:aveditor/models/video_project.dart';
import 'package:aveditor/screens/thumbnail_editor_screen.dart';
import 'package:aveditor/theme/app_theme.dart';
import 'package:aveditor/widgets/video_preview.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

/// One white dot.
final _photo = base64Decode(
  'iVBORw0KGgoAAAANSUhEUgAAAAEAAAABCAYAAAAfFcSJAAAADUlEQVR42mP8/5+hHgAHggJ/PchI7wAAAABJRU5ErkJggg==',
);

void main() {
  for (final (name, aspect) in [
    ('tall', 9 / 16),
    ('low', 4 / 3),
    ('wide', 16 / 9),
  ]) {
    for (final (place, to) in [
      ('above', const Offset(195, 130)),
      ('below', const Offset(195, 640)),
      ('in the middle', const Offset(195, 400)),
    ]) {
      testWidgets('$name: a text moved $place can be selected again', (
        tester,
      ) async {
        tester.view
          ..physicalSize = const Size(390, 844)
          ..devicePixelRatio = 1;
        addTearDown(tester.view.reset);
        await tester.pumpWidget(
          MaterialApp(
            theme: AppTheme.dark(),
            localizationsDelegates: AppLocalizations.localizationsDelegates,
            supportedLocales: AppLocalizations.supportedLocales,
            home: ThumbnailEditorScreen(
              project: VideoProject(
                id: 'p',
                sourcePath: '/none.mp4',
                duration: const Duration(seconds: 5),
              ),
              aspect: aspect,
              draft: ThumbnailDraft(
                scrub: 0,
                photo: _photo,
                usePhoto: true,
                layout: ThumbnailLayout.whole,
                filterIndex: 0,
                overlays: const [],
              ),
            ),
          ),
        );
        await tester.pump();
        final preview = find.byType(VideoPreviewWithOverlays);
        VideoPreviewWithOverlays shown() => tester.widget(preview);
        Offset center() {
          final frame = tester.getRect(preview);
          final offset = shown().overlays.single.offset;
          return frame.center +
              Offset(offset.dx * frame.width / 2, offset.dy * frame.height / 2);
        }

        await tester.tap(find.byKey(const Key('thumbnail-tool-text')));
        await tester.pump();
        await tester.tap(find.byKey(const Key('thumbnail-text-title')));
        await tester.pump();
        await tester.dragFrom(center(), to - center());
        await tester.pump();
        final moved = center();
        printOnFailure('frame ${tester.getRect(preview)}, text at $moved');
        expect((moved - to).distance, lessThan(30));

        // Beside the text: nothing selected.
        await tester.tapAt(Offset(60, to.dy < 300 ? 420 : 300));
        await tester.pump();
        expect(shown().selectedOverlayId, isNull);

        await tester.tapAt(moved);
        await tester.pump();
        expect(shown().selectedOverlayId, shown().overlays.single.id);
      });
    }
  }
}

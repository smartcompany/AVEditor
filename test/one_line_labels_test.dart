import 'package:aveditor/l10n/app_localizations.dart';
import 'package:aveditor/models/canvas_ratio.dart';
import 'package:aveditor/widgets/canvas_ratio_sheet.dart';
import 'package:aveditor/widgets/share_target_tile.dart';
import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter_test/flutter_test.dart';

/// Labels whose length differs by language are never cut on a small phone.
void main() {
  for (final locale in AppLocalizations.supportedLocales) {
    testWidgets('$locale: labels stay whole', (tester) async {
      tester.view.physicalSize = const Size(320, 700);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.reset);
      final l10n = await AppLocalizations.delegate.load(locale);
      Widget tile(String subtitle) => Expanded(
        child: ShareTargetTile(
          label: 'YouTube',
          subtitle: subtitle,
          glyph: const SizedBox.square(dimension: 28),
          onTap: () {},
        ),
      );
      await tester.pumpWidget(
        MaterialApp(
          home: MediaQuery(
            data: const MediaQueryData(textScaler: TextScaler.linear(1.3)),
            child: Scaffold(
              body: Column(
                children: [
                  Row(
                    children: [
                      tile(l10n.shareTileWithTikTok),
                      tile(l10n.shareTileWithYouTube),
                    ],
                  ),
                  CanvasRatioBar(
                    selected: CanvasRatio.original,
                    sourceAspect: 1,
                    originalLabel: l10n.canvasRatioOriginal,
                    onSelected: (_) {},
                    onClose: () {},
                  ),
                ],
              ),
            ),
          ),
        ),
      );
      expect(tester.takeException(), isNull);
      for (final (text, box) in [
        (l10n.shareTileWithTikTok, ShareTargetTile),
        (l10n.shareTileWithYouTube, ShareTargetTile),
        (l10n.canvasRatioOriginal, CanvasRatioBar),
      ]) {
        final label = find.text(text);
        expect(
          tester.renderObject<RenderParagraph>(label).didExceedMaxLines,
          isFalse,
          reason: text,
        );
        final around = tester.getRect(
          find.ancestor(of: label, matching: find.byType(box)),
        );
        expect(tester.getRect(label).right, lessThanOrEqualTo(around.right));
      }
    });
  }
}

import 'package:aveditor/l10n/app_localizations.dart';
import 'package:aveditor/widgets/photo_tool_ui.dart';
import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  for (final locale in AppLocalizations.supportedLocales) {
    for (final scale in [1.0, 1.3]) {
      testWidgets('$locale ×$scale: row names stay whole and line up', (
        tester,
      ) async {
        final l10n = await AppLocalizations.delegate.load(locale);
        final names = [
          l10n.photoLayout,
          l10n.photoRatio,
          l10n.photoSpacing,
          l10n.photoBackground,
          l10n.photoCorners,
          l10n.photoSize,
          l10n.photoFilter,
          l10n.photoBrightness,
          l10n.photoContrast,
        ];
        await tester.pumpWidget(
          MaterialApp(
            locale: locale,
            localizationsDelegates: AppLocalizations.localizationsDelegates,
            supportedLocales: AppLocalizations.supportedLocales,
            home: MediaQuery(
              data: MediaQueryData(textScaler: TextScaler.linear(scale)),
              child: Scaffold(
                body: Column(
                  children: [
                    for (final name in names)
                      Row(children: [PhotoRowLabel(name)]),
                  ],
                ),
              ),
            ),
          ),
        );
        final widths = <double>{};
        for (final name in names) {
          final paragraph = tester.renderObject<RenderParagraph>(
            find.text(name).last,
          );
          expect(paragraph.didExceedMaxLines, isFalse, reason: name);
          expect(
            paragraph.getMaxIntrinsicWidth(double.infinity),
            lessThanOrEqualTo(paragraph.constraints.maxWidth),
            reason: name,
          );
          widths.add(tester.getSize(find.byType(PhotoRowLabel).first).width);
        }
        expect(widths, hasLength(1));
      });
    }
  }
}

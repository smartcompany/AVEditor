import 'package:aveditor/l10n/app_localizations.dart';
import 'package:aveditor/theme/app_theme.dart';
import 'package:aveditor/utils/caption_range.dart';
import 'package:aveditor/widgets/caption_range_panel.dart';
import 'package:aveditor/widgets/trim_range_frame.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  Duration s(int seconds) => Duration(seconds: seconds);
  CaptionRange r(int from, int to) => CaptionRange(s(from), s(to));
  CaptionRangeFits upTo(int seconds) =>
      (range) => range.length <= s(seconds);

  test('all of a short timeline, else a full run from the playhead', () {
    CaptionRange at(int here, int limit) =>
        defaultCaptionRange(total: s(600), here: s(here), fits: upTo(limit));
    expect(at(100, 600), r(0, 600));
    expect(at(100, 180), r(100, 280));
    expect(at(590, 180), r(420, 600));
  });

  test('a range that is too long keeps the end being moved', () {
    expect(fitCaptionRange(r(10, 500), upTo(60)), r(10, 70));
    expect(fitCaptionRange(r(10, 500), upTo(60), keepEnd: true), r(440, 500));
  });

  test('moving the range stops at both ends', () {
    expect(shiftCaptionRange(r(10, 30), s(-20), s(100)), r(0, 20));
    expect(shiftCaptionRange(r(10, 30), s(500), s(100)), r(80, 100));
  });

  for (final width in [320.0, 375.0]) {
    testWidgets('picking on the strip, $width wide', (tester) async {
      tester.view.physicalSize = Size(width, 700);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.reset);
      CaptionRange? picked;
      final seeks = <Duration>[];
      var here = s(20);
      await tester.pumpWidget(
        MaterialApp(
          locale: const Locale('en'),
          theme: AppTheme.dark(),
          localizationsDelegates: AppLocalizations.localizationsDelegates,
          supportedLocales: AppLocalizations.supportedLocales,
          home: Scaffold(
            body: Align(
              alignment: Alignment.bottomCenter,
              child: CaptionRangePanel(
                initial: r(0, 60),
                total: s(100),
                here: here,
                maxMinutes: 1,
                fits: upTo(60),
                onSeek: seeks.add,
                onHereChanged: (at) => here = at,
                frameAt: (_) => null,
                styleName: 'A rather long template name',
                onStyle: () {},
                onDone: (range) => picked = range,
              ),
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();
      String text(String key) =>
          tester.widget<Text>(find.byKey(Key(key))).data!;
      final bar = tester.getRect(find.byKey(const Key('caption-range-bar')));
      const hw = TrimRangeFrame.handleWidth;
      final strip = TrimRangeFrame.stripWidth(bar.width);
      Offset at(double part) =>
          Offset(bar.left + hw + strip * part, bar.center.dy);
      Future<void> drag(Offset from, double part) async {
        await tester.timedDragFrom(
          from,
          Offset(strip * part, 0),
          const Duration(milliseconds: 300),
        );
        await tester.pumpAndSettle();
      }

      // All of it is too long for one run, so it isn't offered.
      expect(find.byKey(const Key('caption-range-all')), findsNothing);

      // The end pulls the start along once the range is full.
      await drag(at(0.6) + const Offset(hw / 2, 0), 0.3);
      expect(seeks.last, greaterThan(s(80)));
      expect(text('caption-range-length'), '01:00');

      // Shorter, then moved as a whole.
      await tester.tap(find.byKey(const Key('caption-range-from-here')));
      await tester.pumpAndSettle();
      expect(text('caption-range-start'), '00:20');
      await tester.tap(find.byKey(const Key('caption-range-start-later')));
      await tester.pumpAndSettle();
      expect(text('caption-range-start'), '00:21');
      final length = text('caption-range-length');
      await drag(at(0.5), -0.5);
      expect(text('caption-range-start'), '00:00');
      expect(text('caption-range-length'), length);

      // A tap moves "current position".
      await tester.tapAt(at(0.9));
      await tester.pumpAndSettle();
      expect(here.inSeconds, inInclusiveRange(89, 91));

      await tester.tap(find.byKey(const Key('caption-range-done')));
      await tester.pumpAndSettle();
      expect(picked!.start, Duration.zero);
      expect(tester.takeException(), isNull);
    });
  }
}

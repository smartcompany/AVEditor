import 'package:aveditor/l10n/app_localizations.dart';
import 'package:aveditor/models/text_overlay.dart';
import 'package:aveditor/theme/app_theme.dart';
import 'package:aveditor/utils/caption_placement.dart';
import 'package:aveditor/utils/caption_range.dart';
import 'package:aveditor/widgets/basic_text_edit_toolbar.dart';
import 'package:aveditor/widgets/caption_setup_screen.dart';
import 'package:aveditor/widgets/video_preview.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  const frameHeight = kOverlayFrameHeight;
  const second = Duration(seconds: 1);

  TextOverlay sampleAt(Offset offset, {double rotation = 0}) => captionSample(
    text: '자막은 이렇게 보여요',
    pack: null,
    frameHeight: frameHeight,
  ).copyWith(offset: offset, rotation: rotation);

  TextOverlay caption(TextOverlay sample, String text) => captionLike(
    sample,
    text: text,
    start: second,
    end: second * 2,
    frameHeight: frameHeight,
  );

  const twoLines = '첫 번째 줄입니다\n두 번째 줄입니다';
  double bottom(TextOverlay o) => o.offset.dy + o.boxHeight / frameHeight;
  double top(TextOverlay o) => o.offset.dy - o.boxHeight / frameHeight;
  double right(TextOverlay o) => o.offset.dx + o.boxWidth / kOverlayFrameWidth;

  group('captions take the sample\'s place', () {
    test('untouched: every bottom at the default line', () {
      final sample = captionSample(
        text: 'a',
        pack: null,
        frameHeight: frameHeight,
      );
      expect(bottom(sample), closeTo(0.84, 1e-6));
      expect(bottom(caption(sample, twoLines)), closeTo(0.84, 1e-6));
    });

    test('two lines grow away from the nearer edge', () {
      final low = sampleAt(const Offset(0, 0.4));
      final high = sampleAt(const Offset(0, -0.4));
      final middle = sampleAt(Offset.zero);
      expect(bottom(caption(low, twoLines)), closeTo(bottom(low), 1e-6));
      expect(top(caption(high, twoLines)), closeTo(top(high), 1e-6));
      expect(caption(middle, twoLines).offset.dy, 0);
    });

    test('a long one does not run off the side the sample is inside', () {
      final short = captionSample(
        text: '네',
        pack: null,
        frameHeight: frameHeight,
      ).copyWith(offset: const Offset(0.8, 0));
      expect(right(short), lessThanOrEqualTo(1));
      final long = caption(short, '예시보다 긴 문장');
      expect(right(long), lessThanOrEqualTo(1 + 1e-6));
    });

    test('a line too long for the frame goes on two, then gets smaller', () {
      const widest = kOverlayFrameWidth * 0.88 + 0.01;
      // The test font is as wide as its size for every letter.
      final sample = sampleAt(const Offset(0, 0.6)).copyWith(fontSize: 40);
      final short = caption(sample, '눈부신 설산');
      expect(short.text, '눈부신 설산');

      const text = '음악과 함께 흥겨운 시간이 계속 이어지고 있습니다 정말로';
      final long = caption(sample, text);
      expect(long.text.split('\n'), hasLength(2));
      expect(long.text.replaceAll('\n', ' '), text);
      expect(long.boxWidth, lessThanOrEqualTo(widest));
      expect(long.fontSize, 40);
      expect(bottom(long), closeTo(bottom(short), 1e-6));

      // Typed far bigger: two lines don't fit either.
      final big = caption(sample.copyWith(fontSize: 160), text);
      expect(big.text.split('\n'), hasLength(2));
      expect(big.boxWidth, lessThanOrEqualTo(widest));
      expect(big.fontSize, lessThan(160));
      expect(big.fontSize, greaterThan(30));
    });

    test('size, tilt, look and new identity', () {
      final sample = sampleAt(
        const Offset(0.1, 0.2),
        rotation: 0.3,
      ).copyWith(fontSize: 90, color: Colors.red);
      final out = caption(sample, '안녕');
      expect(out.fontSize, 90);
      expect(out.rotation, 0.3);
      expect(out.color, Colors.red);
      expect(out.offset, sample.offset);
      expect(out.id, isNot(sample.id));
      expect(out.start, second);
    });
  });

  testWidgets('drag the caption on the video, restyle, done', (tester) async {
    tester.view.physicalSize = const Size(375, 812);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    const slot = Rect.fromLTWH(0, 100, 375, 380);
    CaptionSetup? result;
    final sample = sampleAt(const Offset(0, 0.6));
    await tester.pumpWidget(
      MaterialApp(
        locale: const Locale('ko'),
        theme: AppTheme.dark(),
        localizationsDelegates: AppLocalizations.localizationsDelegates,
        supportedLocales: AppLocalizations.supportedLocales,
        home: Builder(
          builder: (context) => TextButton(
            onPressed: () async => result = await showCaptionSetup(
              context,
              previewSlot: () => slot,
              canvasAspect: 9 / 16,
              range: const CaptionRange(Duration.zero, Duration(seconds: 10)),
              sample: sample,
              total: second * 10,
              here: Duration.zero,
              maxMinutes: 5,
              fits: (_) => true,
              onSeek: (_) {},
              onHereChanged: (_) {},
              frameAt: (_) => null,
            ),
            child: const Text('open'),
          ),
        ),
      ),
    );
    await tester.tap(find.text('open'));
    await tester.pumpAndSettle();
    expect(find.byIcon(Icons.close_rounded), findsOneWidget);
    expect(find.byIcon(Icons.copy_all_rounded), findsNothing);
    expect(find.byIcon(Icons.edit_rounded), findsOneWidget);

    // Up by a quarter of the frame = half an offset unit.
    final center = Offset(
      slot.center.dx,
      slot.center.dy + 0.6 * slot.height / 2,
    );
    await tester.timedDragFrom(
      center,
      Offset(0, -slot.height / 4),
      const Duration(milliseconds: 300),
    );
    await tester.pump(const Duration(milliseconds: 100));
    final moved = tester
        .widget<VideoPreviewWithOverlays>(find.byType(VideoPreviewWithOverlays))
        .overlays
        .single;
    expect(moved.offset.dy, closeTo(0.1, 0.05));

    // A tap on it opens the styles; the pencil's X goes back to the range.
    await tester.tapAt(center - Offset(0, slot.height / 4));
    await tester.pump(const Duration(milliseconds: 400));
    final styles = find.byKey(const Key('caption-style-panel'));
    expect(styles, findsOneWidget);

    // The keyboard's text tools, without a keyboard.
    TextOverlay shown() => tester
        .widget<VideoPreviewWithOverlays>(find.byType(VideoPreviewWithOverlays))
        .overlays
        .single;
    expect(find.byIcon(Icons.keyboard_hide_rounded), findsNothing);
    expect(tester.testTextInput.isVisible, isFalse);
    final bar = tester.getRect(find.byKey(const Key('caption-style-toolbar')));
    expect(bar.top, slot.bottom, reason: 'nothing over the video');
    await tester.tap(find.byIcon(Icons.format_align_center));
    await tester.pump();
    expect(shown().textAlign, TextAlign.right);
    await tester.tapAt(Offset(bar.right - 30, bar.top + 26));
    await tester.pump();
    expect(shown().fontSize, greaterThan(150));
    await tester.tap(find.byKey(const ValueKey('basic-text-color-button')));
    await tester.pump();
    await tester.tap(
      find
          .descendant(
            of: find.byKey(const ValueKey('basic-text-color-list')),
            matching: find.byType(GestureDetector),
          )
          .at(2),
    );
    await tester.pump();
    expect(shown().color, BasicTextEditToolbar.colors[2]);
    expect(shown().offset, moved.offset);

    await tester.tap(
      find.descendant(of: styles, matching: find.byIcon(Icons.close_rounded)),
    );
    await tester.pump(const Duration(milliseconds: 400));
    expect(styles, findsNothing);

    await tester.tap(find.byKey(const Key('caption-range-done')));
    await tester.pumpAndSettle();
    expect(result!.sample.offset, moved.offset);
    expect(result!.sample.color, BasicTextEditToolbar.colors[2]);
    expect(caption(result!.sample, '안녕').fontSize, greaterThan(150));
    expect(result!.range.end, second * 10);
    // Font and catalog loading give up on their own.
    await tester.pump(const Duration(seconds: 30));
    expect(tester.takeException(), isNull);
  });
}

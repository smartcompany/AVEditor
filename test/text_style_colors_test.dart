import 'dart:ui' as ui;

import 'package:aveditor/models/text_style_template.dart';
import 'package:aveditor/widgets/overlay_text_layout.dart';
import 'package:aveditor/widgets/text_entrance.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  const text = Color(0xFFFFFFFF);
  const orange = 0xFFFF5A1F;

  test('a part with its own color keeps it unless told to follow the text', () {
    Color stroke(Map<String, dynamic> json) => TextStyleStroke.fromJson({
      'widthFactor': 0.12,
      ...json,
    }).resolveColor(text);
    expect(stroke({'color': orange}), const Color(orange));
    expect(stroke({'color': orange, 'useAccent': true}), text);
    expect(stroke({}), text);
    expect(
      TextStyleGlow.fromJson({
        'blurFactor': 0.2,
        'color': orange,
        'opacity': 1,
      }).resolveColor(text),
      const Color(orange),
    );
    expect(
      TextStyleLineBackground.fromJson({'color': orange}).resolveColor(text),
      const Color(orange),
    );
  });

  test('a gradient shows as designed until the text color changes', () async {
    final style = TextStyleTemplate.fromJson({
      'id': 't',
      'fillUseAccent': false,
      'fillGradient': {
        'colors': [0xFFFF0000, 0xFF00FF00, 0xFF0000FF],
      },
    });
    const middle = Color(0xFF00FF00);
    expect(style.defaultAccent, middle);

    Future<List<int>> leftEdge(Color accent) async {
      final recorder = ui.PictureRecorder();
      const rect = Rect.fromLTWH(0, 0, 200, 4);
      Canvas(recorder).drawRect(
        rect,
        Paint()
          ..shader = style.fillGradient!.createShader(
            rect,
            accent: accent,
            defaultAccent: style.defaultAccent,
          ),
      );
      final image = await recorder.endRecording().toImage(200, 4);
      final bytes = (await image.toByteData())!;
      return [for (var i = 0; i < 4; i++) bytes.getUint8(i)];
    }

    final designed = await leftEdge(middle);
    expect(designed[0], greaterThan(245));
    expect(designed[1], lessThan(10));
    // Fading out still works.
    expect((await leftEdge(middle.withValues(alpha: 0.5)))[3], closeTo(128, 2));
    // The user's own color still tints it.
    expect((await leftEdge(Colors.white))[1], greaterThan(80));
  });

  testWidgets('letters moving one by one keep the gradient', (tester) async {
    final style = TextStyleTemplate.fromJson({
      'id': 't',
      'fillUseAccent': false,
      'fillGradient': {
        'colors': [0xFFFF0000, 0xFF00FF00, 0xFF0000FF],
      },
    });
    Future<List<int>> centers(TextEntranceState entrance) async {
      final recorder = ui.PictureRecorder();
      // The test font paints every letter as a 40 px box.
      paintTextStyleTemplate(
        canvas: Canvas(recorder),
        text: 'ABC',
        accent: style.defaultAccent!,
        fontSize: 40,
        maxWidth: 120,
        origin: Offset.zero,
        template: style,
        fontFamily: 'FlutterTest',
        entrance: entrance,
      );
      final image = await recorder.endRecording().toImage(120, 60);
      final bytes = (await image.toByteData())!;
      return [
        for (final x in [20, 60, 100])
          for (var i = 0; i < 4; i++) bytes.getUint8((20 * 120 + x) * 4 + i),
      ];
    }

    await tester.runAsync(() async {
      final still = await centers(TextEntranceState.fullyVisible);
      final moving = await centers(
        const TextEntranceState(
          animationId: 'fx',
          progress: 1,
          glyphs: [
            TextEntranceGlyph(opacity: 1),
            TextEntranceGlyph(opacity: 1),
            TextEntranceGlyph(opacity: 1),
          ],
        ),
      );
      expect(still[0], greaterThan(100), reason: 'red on the left');
      expect(still[10], greaterThan(100), reason: 'blue on the right');
      for (var i = 0; i < still.length; i++) {
        expect(moving[i], closeTo(still[i], 3), reason: 'channel $i');
      }
    });
  });
}

import 'dart:typed_data';
import 'dart:ui' as ui;

import 'package:aveditor/models/text_fx.dart';
import 'package:aveditor/models/text_overlay.dart';
import 'package:aveditor/models/text_style_template.dart';
import 'package:aveditor/models/text_template_pack.dart';
import 'package:aveditor/services/text_template_pack_service.dart';
import 'package:aveditor/utils/text_fx_eval.dart';
import 'package:aveditor/widgets/overlay_text_layout.dart';
import 'package:aveditor/widgets/text_entrance.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

const _w = 1080;
const _h = 600;

Future<ByteData> _pixels(void Function(Canvas canvas) paint) async {
  final recorder = ui.PictureRecorder();
  paint(Canvas(recorder));
  final image = await recorder.endRecording().toImage(_w, _h);
  return (await image.toByteData())!;
}

/// Bounds of everything painted.
Rect _bounds(ByteData data) {
  var l = _w, t = _h, r = -1, b = -1;
  for (var y = 0; y < _h; y++) {
    for (var x = 0; x < _w; x++) {
      if (data.getUint8((y * _w + x) * 4 + 3) < 8) continue;
      if (x < l) l = x;
      if (x > r) r = x;
      if (y < t) t = y;
      if (y > b) b = y;
    }
  }
  return Rect.fromLTRB(l + 0.0, t + 0.0, r + 1.0, b + 1.0);
}

void main() {
  group('one line at a time', () {
    final fx = TextFx.fromJson({
      'engine': 2,
      'lines': {
        'stepMs': 800,
        'scale': 3,
        'lastScale': 4,
        'lastColor': '#22c55e',
        'enter': {
          'durationMs': 200,
          'unit': 'all',
          'keys': [
            {'t': 0, 'opacity': 0},
            {'t': 1},
          ],
        },
      },
    })!;
    String shown(int ms, {String text = '3\n2\n1\nGO', int span = 5000}) =>
        evaluateTextFx(
          fx: fx,
          text: text,
          elapsedMs: ms,
          spanMs: span,
          fontSize: 40,
        ).line!.text;

    test('each line has its turn and the last one stays', () {
      expect(
        [
          for (final ms in [400, 1200, 2000, 2800, 4900]) shown(ms),
        ],
        ['3', '2', '1', 'GO', 'GO'],
      );
    });

    test('a short title still reaches its last line', () {
      expect(shown(1900, span: 2000), 'GO');
    });

    test('a single line is just shown', () {
      expect(shown(100, text: 'GO'), 'GO');
      expect(shown(4000, text: 'GO'), 'GO');
    });
  });

  testWidgets('a multi-line template exports in the middle of its box', (
    tester,
  ) async {
    TextTemplatePackService.instance.debugSetCatalogForTest(
      TextTemplatePackCatalog.fromJson({
        'version': 1,
        'baseUrl': '',
        'categories': [
          {
            'id': 'c',
            'title': 'c',
            'items': [
              {
                'id': 'brand',
                'title': 'brand',
                'kind': 'template',
                'style': {
                  'id': 'brand',
                  'label': 'brand',
                  'fillUseAccent': false,
                  'fillColor': 0xFFFFFFFF,
                },
                'composition': {
                  'align': 'center',
                  'slots': [
                    {'id': 'a', 'defaultText': 'A', 'fontSizeFactor': 1},
                    {
                      'id': 'b',
                      'defaultText': 'BRAND',
                      'fontSizeFactor': 0.7,
                      'letterSpacingEm': 0.35,
                    },
                  ],
                },
              },
            ],
          },
        ],
      }),
    );
    final overlay = fitOverlayBoxToText(
      TextOverlay(
        text: 'A\nBRAND',
        start: Duration.zero,
        end: const Duration(seconds: 3),
        fontSize: 100,
        packItemId: 'brand',
      ),
    );
    await tester.runAsync(() async {
      final painted = _bounds(
        await _pixels(
          (canvas) => paintOverlayTextLayer(
            canvas: canvas,
            overlay: overlay,
            box: overlayBoxForFrame(overlay, frameWidth: _w.toDouble()),
            frameWidth: _w.toDouble(),
            frameHeight: _h.toDouble(),
            entrance: TextEntranceState.fullyVisible,
          ),
        ),
      );
      expect(painted.center.dx, closeTo(_w / 2, 30));
      expect(painted.center.dy, closeTo(_h / 2, 20));
      // Two rows: "BRAND" did not break in the middle of the word.
      expect(painted.height, lessThan(220));
      expect(painted.height, lessThanOrEqualTo(overlay.boxHeight));
    });
  });

  testWidgets('the mirror image hangs below the text, not on it', (
    tester,
  ) async {
    TextStyleTemplate style({required bool mirror}) =>
        TextStyleTemplate.fromJson({
          'id': 'm',
          'fillUseAccent': false,
          'fillColor': 0xFFFFFFFF,
          'mirrorReflection': mirror,
          'mirrorGapFactor': 0.14,
        });
    Future<ByteData> paint(TextStyleTemplate template) => _pixels(
      (canvas) => paintTextStyleTemplate(
        canvas: canvas,
        text: 'ABC',
        accent: Colors.white,
        fontSize: 100,
        maxWidth: 400,
        origin: const Offset(100, 100),
        template: template,
      ),
    );
    await tester.runAsync(() async {
      final plain = _bounds(await paint(style(mirror: false)));
      final mirrored = await paint(style(mirror: true));
      expect(_bounds(mirrored).top, plain.top);
      expect(
        _bounds(mirrored).bottom,
        greaterThan(plain.bottom + plain.height * 0.5),
      );
      int alpha(double y) =>
          mirrored.getUint8((y.toInt() * _w + plain.center.dx.toInt()) * 4 + 3);
      expect(
        alpha(plain.bottom + 30),
        greaterThan(alpha(plain.bottom + 80)),
        reason: 'fades away from the text',
      );
    });
  });

  test('karaoke shows the sung part until and after a color is picked', () {
    final style = TextStyleTemplate.fromJson({
      'id': 'k',
      'fillUseAccent': false,
      'fillColor': 0xFFD1D5DB,
      'highlightColor': 0xFFFFFFFF,
    });
    final own = style.defaultAccent!;
    expect(style.sungFill(own), const Color(0xFFFFFFFF));
    expect(style.unsungFill(own), const Color(0xFFD1D5DB));
    expect(style.sungFill(const Color(0xFFFF0000)), const Color(0xFFFF0000));
    expect(style.unsungFill(const Color(0xFFFF0000)), const Color(0xFFD1D5DB));
    expect(
      TextStyleTemplate.fromJson(style.toJson()).highlightArgb,
      0xFFFFFFFF,
    );
  });
}

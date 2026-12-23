import 'dart:convert';
import 'dart:io';

import 'package:aveditor/models/text_template_pack.dart';
import 'package:aveditor/utils/text_fx_eval.dart';
import 'package:flutter_test/flutter_test.dart';

/// The server's Text FX templates (server/lib/fx-text-templates.ts) with
/// frames the dashboard evaluator (server/lib/text-fx.ts) computed for them.
/// Regenerate the fixture when the templates change.
void main() {
  final fixture = jsonDecode(
    File('test/fixtures/text_fx_templates.json').readAsStringSync(),
  ) as List<dynamic>;

  test('every server FX template parses without dropping parts', () {
    expect(fixture, hasLength(50));
    for (final entry in fixture) {
      final json = (entry as Map<String, dynamic>)['item'] as Map<String, dynamic>;
      final item = TextTemplatePackItem.fromJson(json);
      final fx = item.fx;
      expect(fx, isNotNull, reason: item.id);
      final raw = json['fx'] as Map<String, dynamic>;
      expect(fx!.particles.length, (raw['particles'] as List?)?.length ?? 0,
          reason: '${item.id} particles');
      expect(fx.images.length, (raw['images'] as List?)?.length ?? 0,
          reason: '${item.id} images');
      expect(fx.intro != null, raw['intro'] != null, reason: '${item.id} intro');
      expect(fx.outro != null, raw['outro'] != null, reason: '${item.id} outro');
      expect(fx.hold != null, raw['hold'] != null, reason: '${item.id} hold');
    }
  });

  test('app frames match the dashboard frames', () {
    for (final entry in fixture) {
      final map = entry as Map<String, dynamic>;
      final item = TextTemplatePackItem.fromJson(
        map['item'] as Map<String, dynamic>,
      );
      for (final s in map['samples'] as List<dynamic>) {
        final sample = s as Map<String, dynamic>;
        final t = sample['t'] as int;
        final why = '${item.id} @ $t';
        final frame = evaluateTextFx(
          fx: item.fx!,
          text: item.sampleText!,
          elapsedMs: t,
          spanMs: 3000,
          fontSize: 40,
        );
        final particles = [...frame.back, ...frame.front];
        expect(particles.length, sample['particles'], reason: why);

        final g0 = sample['g0'] as Map<String, dynamic>;
        final layer = sample['layer'] as Map<String, dynamic>;
        final glyph = frame.entrance.glyphs.first;
        double n(Object? v) => (v as num).toDouble();
        expect(glyph.opacity, closeTo(n(g0['opacity']), 1e-6), reason: why);
        expect(glyph.dx, closeTo(n(g0['dx']), 1e-6), reason: why);
        expect(glyph.dy, closeTo(n(g0['dy']), 1e-6), reason: why);
        expect(glyph.scale, closeTo(n(g0['scale']), 1e-6), reason: why);
        expect(glyph.rotation, closeTo(n(g0['rotation']), 1e-6), reason: why);
        expect(frame.entrance.layerDy, closeTo(n(layer['dy']), 1e-6), reason: why);
        expect(frame.entrance.layerScale, closeTo(n(layer['scale']), 1e-6),
            reason: why);

        final p0 = sample['p0'] as Map<String, dynamic>?;
        if (p0 != null) {
          final match = particles.any(
            (p) =>
                (p.dx - n(p0['dx'])).abs() < 1e-6 &&
                (p.dy - n(p0['dy'])).abs() < 1e-6 &&
                (p.size - n(p0['size'])).abs() < 1e-6,
          );
          expect(match, isTrue, reason: '$why first particle');
        }
        final img0 = sample['img0'] as Map<String, dynamic>?;
        if (img0 != null) {
          final image = frame.images.first;
          expect(image.opacity, closeTo(n(img0['opacity']), 1e-6), reason: why);
          expect(image.scale, closeTo(n(img0['scale']), 1e-6), reason: why);
          expect(image.rotation, closeTo(n(img0['rotation']), 1e-6),
              reason: why);
        }
      }
    }
  });
}

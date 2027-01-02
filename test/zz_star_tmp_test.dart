import 'dart:convert';
import 'dart:io';
import 'package:aveditor/models/text_entrance_animation.dart';
import 'package:aveditor/models/text_overlay.dart';
import 'package:aveditor/models/text_template_pack.dart';
import 'package:aveditor/services/overlay_raster_service.dart';
import 'package:aveditor/services/text_template_pack_service.dart';
import 'package:aveditor/widgets/overlay_text_layout.dart';
import 'package:aveditor/widgets/text_entrance.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';
void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  SharedPreferences.setMockInitialValues({});
  test('star', () async {
    final c = TextTemplatePackCatalog.fromJson(jsonDecode(File('test/fixtures/text_packs_catalog.json').readAsStringSync()) as Map<String, dynamic>);
    TextTemplatePackService.instance.debugSetCatalogForTest(c);
    final item = c.itemById('tpl_star_wars_crawl')!;
    final font = FontLoader('NotoSansKR_700')..addFont(File('/Users/smart/Projects/AVEditor/docs/store-promo/fonts/DoHyeon-Regular.ttf').readAsBytes().then((b) => ByteData.sublistView(b)));
    await font.load();
    final tag = Platform.environment['TAG']!;
    for (final w in [360, 1080]) {
      final h = w * 16 ~/ 9;
      final o = TextOverlay(text: item.sampleText!, start: Duration.zero, end: const Duration(seconds: 18), packItemId: item.id, fontSize: 120);
      final box = overlayBoxForFrame(o, frameWidth: w.toDouble());
      final a = fitScrollToFrame(resolveOverlayAnimation(o), overlay: o, box: box, frameWidth: w.toDouble(), frameHeight: h.toDouble());
      // ignore: avoid_print
      print('RES $w font ${box.fontSize} start ${a.scrollStartFactor} end ${a.scrollEndFactor} ff ${o.fontFamily} ${item.style.preferredFontId}');
      for (var i = 0; i <= 10; i++) {
        final cut = await const OverlayRasterService().renderToPng(o, width: w, height: h, entrance: evaluateTextEntrance(animationId: a.id, animation: a, text: o.text, progress: i / 10, fontSize: box.fontSize));
        File('/private/tmp/claude-501/s/394605088867/scratchpad/star_${tag}_${w}_${i.toString().padLeft(2, '0')}.png').writeAsBytesSync(cut);
      }
    }
  });
}

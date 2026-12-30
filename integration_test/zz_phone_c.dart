// Temporary: phone regression run, group c.
import 'package:flutter_test/flutter_test.dart';

import 'support/harness.dart';
import 'export_test.dart' as export_all;
import 'export_quality_test.dart' as export_quality;
import 'export_decoder_test.dart' as export_decoder;
import 'p2_export_test.dart' as p2_export;
import 'ending_clip_test.dart' as ending_clip;
import 'motion_background_test.dart' as motion_background;
import 'video_effect_test.dart' as video_effect;
import 'text_box_margin_test.dart' as text_box_margin;
import 'text_template_preview_test.dart' as text_template_preview;
import 'tiktok_cover_test.dart' as tiktok_cover;

void main() {
  initBinding();
  group('export', export_all.main);
  group('export_quality', export_quality.main);
  group('export_decoder', export_decoder.main);
  group('p2_export', p2_export.main);
  group('ending_clip', ending_clip.main);
  group('motion_background', motion_background.main);
  group('video_effect', video_effect.main);
  group('text_box_margin', text_box_margin.main);
  group('text_template_preview', text_template_preview.main);
  group('tiktok_cover', tiktok_cover.main);
}

// Temporary: phone regression run, group a.
import 'package:flutter_test/flutter_test.dart';

import 'support/harness.dart';
import 'auto_captions_chip_test.dart' as auto_captions_chip;
import 'caption_setup_test.dart' as caption_setup;
import 'scene_captions_test.dart' as scene_captions;
import 'selection_bar_test.dart' as selection_bar;
import 'showcase_test.dart' as showcase;
import 'auto_cut_themes_test.dart' as auto_cut_themes;

void main() {
  initBinding();
  group('auto_captions_chip', auto_captions_chip.main);
  group('caption_setup', caption_setup.main);
  group('scene_captions', scene_captions.main);
  group('selection_bar', selection_bar.main);
  group('showcase', showcase.main);
  group('auto_cut_themes', auto_cut_themes.main);
}

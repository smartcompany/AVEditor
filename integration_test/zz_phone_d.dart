// Temporary: phone regression run, group d.
import 'package:flutter_test/flutter_test.dart';

import 'support/harness.dart';
import 'home_share_test.dart' as home_share;
import 'photo_tools_test.dart' as photo_tools;
import 'ui_polish_test.dart' as ui_polish;
import 'youtube_preview_test.dart' as youtube_preview;

void main() {
  initBinding();
  group('home_share', home_share.main);
  group('photo_tools', photo_tools.main);
  group('ui_polish', ui_polish.main);
  group('youtube_preview', youtube_preview.main);
}

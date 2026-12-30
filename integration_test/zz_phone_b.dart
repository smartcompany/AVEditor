// Temporary: phone regression run, group b.
import 'package:flutter_test/flutter_test.dart';

import 'support/harness.dart';
import 'canvas_test.dart' as canvas;
import 'edit_test.dart' as edit;
import 'multi_clip_test.dart' as multi_clip;
import 'p2_editor_test.dart' as p2_editor;
import 'clip_speed_test.dart' as clip_speed;
import 'clip_speed_play_test.dart' as clip_speed_play;
import 'silent_clip_test.dart' as silent_clip;
import 'source_frames_test.dart' as source_frames;
import 'frame_strip_test.dart' as frame_strip;
import 'waveform_test.dart' as waveform;
import 'thumbnail_test.dart' as thumbnail;
import 'gallery_select_test.dart' as gallery_select;
import 'gallery_trim_test.dart' as gallery_trim;

void main() {
  initBinding();
  group('canvas', canvas.main);
  group('edit', edit.main);
  group('multi_clip', multi_clip.main);
  group('p2_editor', p2_editor.main);
  group('clip_speed', clip_speed.main);
  group('clip_speed_play', clip_speed_play.main);
  group('silent_clip', silent_clip.main);
  group('source_frames', source_frames.main);
  group('frame_strip', frame_strip.main);
  group('waveform', waveform.main);
  group('thumbnail', thumbnail.main);
  group('gallery_select', gallery_select.main);
  group('gallery_trim', gallery_trim.main);
}

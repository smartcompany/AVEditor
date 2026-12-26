import 'package:aveditor/models/canvas_ratio.dart';
import 'package:aveditor/models/clip_segment.dart';
import 'package:aveditor/models/project_music.dart';
import 'package:aveditor/models/text_overlay.dart';
import 'package:aveditor/models/video_project.dart';
import 'package:aveditor/utils/export_usage.dart';
import 'package:flutter_test/flutter_test.dart';

ClipSegment _seg({String? transition, double speed = 1}) => ClipSegment(
  mediaId: 'm',
  start: Duration.zero,
  end: const Duration(seconds: 2),
  speed: speed,
  transitionId: transition,
);

TextOverlay _text({String? pack, bool sticker = false}) => TextOverlay(
  text: 'hi',
  start: Duration.zero,
  end: const Duration(seconds: 1),
  packItemId: pack,
  kind: sticker ? OverlayKind.sticker : OverlayKind.text,
);

void main() {
  test('lists what the video holds, unique and sorted', () {
    final project = VideoProject(
      id: 'p',
      sourcePath: '/tmp/p/a.mp4',
      duration: const Duration(seconds: 6),
      canvas: CanvasRatio.vertical,
      segments: [
        _seg(transition: 'spinin'),
        _seg(transition: 'crossblur', speed: 2),
        _seg(transition: 'spinin'),
      ],
      overlays: [
        _text(pack: 'tpl_pop_up'),
        _text(),
        _text(pack: 'tpl_pop_up'),
        _text(sticker: true),
      ],
      musicTracks: [
        ProjectMusic(
          title: 'My song',
          fileName: 'my_song.mp3',
          source: MusicSource.local,
        ),
        ProjectMusic(
          title: 'Hip Hop 02',
          fileName: 'a.mp3',
          source: MusicSource.pixabay,
          externalId: '123',
        ),
      ],
    );
    final props = exportUsageProps(project);
    expect(props['transitions'], ['crossblur', 'spinin']);
    expect(props['text_looks'], ['basic', 'tpl_pop_up']);
    expect(props['texts'], 3);
    expect(props['stickers'], 1);
    expect(props['music'], ['local', 'pixabay:123']);
    expect(props['ratio'], 'vertical');
    expect(props['speeds'], ['2.0x']);
    expect(props['ending'], isFalse);
  });

  test('never logs a local music file name', () {
    final project = VideoProject(
      id: 'p',
      sourcePath: '/tmp/p/a.mp4',
      duration: const Duration(seconds: 2),
      segments: [_seg()],
      musicTracks: [ProjectMusic(title: 'Private', fileName: 'private.mp3')],
    );
    final props = exportUsageProps(project);
    expect(props.toString().contains('rivate'), isFalse);
    expect(props.containsKey('speeds'), isFalse);
    expect(props['transitions'], isEmpty);
  });
}

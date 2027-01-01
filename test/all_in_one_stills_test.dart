import 'package:aveditor/models/clip_frame.dart';
import 'package:aveditor/models/clip_segment.dart';
import 'package:aveditor/models/media_asset.dart';
import 'package:aveditor/models/video_project.dart';
import 'package:aveditor/services/all_in_one/all_in_one_stills.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  const ten = Duration(seconds: 10);

  VideoProject project(List<ClipSegment> segments) => VideoProject(
    id: 'x',
    sourcePath: '/tmp/x/a.mp4',
    duration: ten,
    mediaAssets: [
      MediaAsset(
        id: 'a',
        fileName: '/m/a.mp4',
        kind: MediaAssetKind.video,
        duration: ten,
      ),
      MediaAsset(
        id: 'p',
        fileName: '/m/p.jpg',
        kind: MediaAssetKind.image,
        duration: ten,
      ),
    ],
    segments: segments,
  );

  test('one video gives pictures from all over it', () {
    final moments = allInOneMoments(
      project([ClipSegment(mediaId: 'a', start: Duration.zero, end: ten)]),
      3,
    );
    // The stored picture of each second.
    expect(moments.map((m) => m.timeMs), [1500, 5500, 8500]);
  });

  test('a photo comes once, a turned clip keeps its turn', () {
    final moments = allInOneMoments(
      project([
        ClipSegment(mediaId: 'p', start: Duration.zero, end: ten),
        ClipSegment(
          mediaId: 'a',
          start: const Duration(milliseconds: 600),
          end: const Duration(milliseconds: 900),
          frame: const ClipFrame(quarterTurns: 1),
        ),
      ]),
      4,
    );
    expect(moments.map((m) => m.isImage), [true, false, false]);
    expect(moments.last.quarterTurns, 1);
    // Never outside what the user kept.
    for (final m in moments.skip(1)) {
      expect(m.timeMs, inInclusiveRange(600, 900));
    }
  });

  test('nothing on the timeline, no pictures', () {
    expect(allInOneMoments(project([]), 3), isEmpty);
  });
}

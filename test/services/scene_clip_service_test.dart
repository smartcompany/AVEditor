import 'package:aveditor/models/clip_segment.dart';
import 'package:aveditor/models/media_asset.dart';
import 'package:aveditor/models/video_project.dart';
import 'package:aveditor/services/scene_clip_service.dart';
import 'package:aveditor/utils/caption_range.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  VideoProject project(
    List<(String file, int startMs, int endMs)> clips, {
    bool ending = false,
  }) {
    final assets = [
      for (final (file, _, _) in clips)
        MediaAsset(
          fileName: file,
          kind: file.endsWith('.jpg')
              ? MediaAssetKind.image
              : MediaAssetKind.video,
        ),
      if (ending)
        MediaAsset(
          fileName: '/m/ending.mp4',
          kind: MediaAssetKind.video,
          isEnding: true,
        ),
    ];
    return VideoProject(
      id: 'p',
      sourcePath: '/m/source.mp4',
      duration: const Duration(minutes: 5),
      mediaAssets: assets,
      segments: [
        for (var i = 0; i < clips.length; i++)
          ClipSegment(
            mediaId: assets[i].id,
            start: Duration(milliseconds: clips[i].$2),
            end: Duration(milliseconds: clips[i].$3),
          ),
        if (ending)
          ClipSegment(
            mediaId: assets.last.id,
            start: Duration.zero,
            end: const Duration(seconds: 3),
          ),
      ],
    );
  }

  List<(String, int)> plan(VideoProject p) => [
    for (final s in SceneClipService.samples(p))
      (s.path, s.sourceTime.inMilliseconds),
  ];

  test('one stored picture every 2 s, in source time, across cuts', () {
    expect(
      plan(
        project([
          ('/m/a.mp4', 10000, 13200),
          ('/m/b.jpg', 0, 2000),
          ('/m/a.mp4', 2000, 4000),
        ]),
      ),
      [
        ('/m/a.mp4', 11500), // timeline 1 s
        ('/m/a.mp4', 13000), // timeline 3 s: 13.5 s was cut away
        ('/m/b.jpg', 1800), // timeline 5 s
        ('/m/a.mp4', 3500), // timeline 7 s: source 3.8 s
      ],
    );
  });

  test('a picture that was cut away is never used', () {
    // Timeline 1 s is source 11.7 s: 11.5 s is inside the clip.
    expect(plan(project([('/m/a.mp4', 10700, 12300)])), [('/m/a.mp4', 11500)]);
    // A 0.8 s clip from 11.6 s: 12.5 s is past its end, the exact time is used.
    expect(plan(project([('/m/a.mp4', 11600, 12400)])), [('/m/a.mp4', 12000)]);
  });

  test('stops at 3 minutes', () {
    final p = project([('/m/a.mp4', 0, 300000)]);
    expect(SceneClipService.coveredRange(p).length, const Duration(minutes: 3));
    expect(plan(p).length, 90);
    expect(plan(p).last, ('/m/a.mp4', 179500));
  });

  test('a range is sampled from its own start, across cuts', () {
    final p = project([('/m/a.mp4', 0, 10000), ('/m/b.jpg', 0, 10000)]);
    const range = CaptionRange(Duration(seconds: 7), Duration(seconds: 12));
    expect(
      [
        for (final s in SceneClipService.samples(p, range))
          (s.path, s.sourceTime.inMilliseconds),
      ],
      [('/m/a.mp4', 8500), ('/m/b.jpg', 0), ('/m/b.jpg', 1500)],
    );
    expect(SceneClipService.coveredRange(p, range), range);
  });

  test('the bundled ending is left out', () {
    final p = project([('/m/a.mp4', 0, 2000)], ending: true);
    expect(SceneClipService.contentDuration(p), const Duration(seconds: 2));
    expect(plan(p), [('/m/a.mp4', 1500)]);
  });

  test('a clip under 2 s still gives a picture', () {
    expect(plan(project([('/m/a.mp4', 1000, 1400)])), [('/m/a.mp4', 1200)]);
  });

  test('cuts shorter than 2 s are skipped without drifting', () {
    final p = project([for (var i = 0; i < 20; i++) ('/m/$i.mp4', 0, 300)]);
    // Timeline 1, 3 and 5 s.
    expect(plan(p), [('/m/3.mp4', 100), ('/m/10.mp4', 0), ('/m/16.mp4', 200)]);
  });
}

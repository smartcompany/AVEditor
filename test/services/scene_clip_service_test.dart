import 'package:aveditor/models/clip_segment.dart';
import 'package:aveditor/models/media_asset.dart';
import 'package:aveditor/models/video_project.dart';
import 'package:aveditor/services/scene_clip_service.dart';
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

  test('one picture per second, in source time, across cuts', () {
    expect(
      plan(
        project([
          ('/m/a.mp4', 10000, 11200),
          ('/m/b.jpg', 0, 1000),
          ('/m/a.mp4', 2000, 3000),
        ]),
      ),
      [
        ('/m/a.mp4', 10500),
        ('/m/b.jpg', 300), // timeline 1.5 s
        ('/m/a.mp4', 2300), // timeline 2.5 s
        ('/m/a.mp4', 2900), // last partial second: 3.0–3.2
      ],
    );
  });

  test('stops at 60 s', () {
    final p = project([('/m/a.mp4', 0, 90000)]);
    expect(SceneClipService.coveredDuration(p), const Duration(seconds: 60));
    expect(plan(p).length, 60);
    expect(plan(p).last, ('/m/a.mp4', 59500));
  });

  test('the bundled ending is left out', () {
    final p = project([('/m/a.mp4', 0, 2000)], ending: true);
    expect(SceneClipService.contentDuration(p), const Duration(seconds: 2));
    expect(plan(p), [('/m/a.mp4', 500), ('/m/a.mp4', 1500)]);
  });

  test('a clip under a second still gives a picture', () {
    expect(plan(project([('/m/a.mp4', 1000, 1400)])), [('/m/a.mp4', 1200)]);
  });

  test('cuts shorter than a second are skipped without drifting', () {
    final p = project([for (var i = 0; i < 10; i++) ('/m/$i.mp4', 0, 300)]);
    expect(plan(p), [('/m/1.mp4', 200), ('/m/5.mp4', 0), ('/m/8.mp4', 100)]);
  });
}

import 'package:aveditor/models/clip_segment.dart';
import 'package:aveditor/models/video_project.dart';
import 'package:aveditor/services/composition_segments.dart';
import 'package:flutter_test/flutter_test.dart';

ClipSegment _seg(String mediaId) => ClipSegment(
      mediaId: mediaId,
      start: Duration.zero,
      end: const Duration(seconds: 2),
    );

VideoProject _project(List<ClipSegment> segments) => VideoProject(
      id: 'p',
      sourcePath: '/tmp/p/media/a.jpg',
      duration: const Duration(seconds: 4),
      segments: segments,
    );

void main() {
  test('canvas pins the first clip at load and survives reorder', () {
    final photo = _seg('photo');
    final video = _seg('video');
    final project = _project([photo, video]);
    expect(project.canvasMediaId, 'photo');

    project.segments
      ..clear()
      ..addAll([video, photo]);
    project.pinCanvasSource();

    expect(project.canvasMediaId, 'photo');
    expect(project.canvasSegment?.id, photo.id);
    final encoded = encodeCompositionSegments(project.segments, project: project);
    expect(encoded[0]['canvasSource'], isNull);
    expect(encoded[1]['canvasSource'], isTrue);
  });

  test('canvas re-pins to the first clip when the pinned media is removed', () {
    final photo = _seg('photo');
    final video = _seg('video');
    final project = _project([photo, video]);
    project.segments.remove(photo);
    project.pinCanvasSource();
    expect(project.canvasMediaId, 'video');
  });

  test('canvas pin round-trips through json', () {
    final project = _project([_seg('photo'), _seg('video')]);
    project.segments.insert(0, project.segments.removeAt(1));
    final json = project.toJson();
    expect(json['canvasMediaId'], 'photo');
  });
}

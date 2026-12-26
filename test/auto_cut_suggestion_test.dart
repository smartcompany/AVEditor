import 'dart:io';

import 'package:aveditor/services/auto_cut/recent_clips.dart';
import 'package:aveditor/services/media_pick_batch.dart';
import 'package:aveditor/services/project_storage_service.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:path/path.dart' as p;

LibraryClip _clip({
  int daysAgo = 0,
  int seconds = 10,
  int subtype = 0,
  String name = 'IMG_0001.MOV',
}) => LibraryClip(
  takenAt: DateTime(2026, 12, 26).subtract(Duration(days: daysAgo)),
  length: Duration(seconds: seconds),
  subtype: subtype,
  fileName: name,
);

void main() {
  group('pickRecentClips', () {
    test('the latest ones, oldest first', () {
      final clips = [for (var i = 0; i < 8; i++) _clip()];
      expect(pickRecentClips(clips), [4, 3, 2, 1, 0]);
    });

    test('too few: nothing', () {
      expect(pickRecentClips([_clip(), _clip()]), isEmpty);
    });

    test('leaves out slips, long ones, recordings and our own videos', () {
      final clips = [
        _clip(seconds: 1),
        _clip(),
        _clip(seconds: 600),
        _clip(subtype: 1 << 19),
        _clip(name: 'RPReplay_Final1700000000.MP4'),
        _clip(name: 'aveditor_export_1700000000.mp4'),
        _clip(),
        _clip(subtype: 1 << 17), // slow motion is filmed
      ];
      expect(pickRecentClips(clips), [7, 6, 1]);
    });

    test('one trip only', () {
      final clips = [
        _clip(),
        _clip(daysAgo: 1),
        _clip(daysAgo: 60),
        _clip(daysAgo: 61),
      ];
      expect(pickRecentClips(clips), isEmpty);
      expect(pickRecentClips([...clips.take(2), _clip(daysAgo: 6)]), [2, 1, 0]);
    });
  });

  test('a suggested cut becomes a project only when it is taken', () async {
    final tmp = await Directory.systemTemp.createTemp('suggestion_test');
    addTearDown(() => tmp.delete(recursive: true));
    final suggested = ProjectStorageService(
      rootOverride: Directory(p.join(tmp.path, 'suggested')),
    );
    final mine = ProjectStorageService(
      rootOverride: Directory(p.join(tmp.path, 'mine')),
    );
    final video = File(p.join(tmp.path, 'library.mov'));
    await video.writeAsBytes([1, 2, 3]);
    final id = await suggested.createFromImports(
      MediaPickBatch(
        items: [
          MediaPickItem(
            path: video.path,
            libraryAssetId: 'asset-1',
            duration: const Duration(seconds: 5),
            copyIntoProject: false,
          ),
        ],
      ),
    );
    expect(await mine.listSummaries(), isEmpty);

    await mine.adopt(id, from: suggested);
    expect((await mine.listSummaries()).map((s) => s.id), [id]);
    expect(await suggested.listSummaries(), isEmpty);
    final project = (await mine.load(id))!;
    expect(project.projectDir, (await mine.projectDirectory(id)).path);
    expect(project.segments.single.end, const Duration(seconds: 5));
  });
}

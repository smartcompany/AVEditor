import 'dart:io';

import 'package:aveditor/models/timeline_filmstrip.dart';
import 'package:aveditor/services/native_video_engine.dart';
import 'package:aveditor/services/scene_clip_service.dart';
import 'package:aveditor/widgets/timeline_widget.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:image/image.dart' as img;
import 'package:path/path.dart' as p;
import 'package:path_provider/path_provider.dart';

import 'support/fixtures.dart';
import 'support/harness.dart';

/// TEST_CASES.md FS4–FS6: one picture per source second, shared by the
/// timeline and AI scene captions.
void main() {
  initBinding();
  late Fixtures fixtures;
  final projects = <String>[];

  setUpAll(() async {
    await ensureFirebase();
    fixtures = await Fixtures.create();
  });
  tearDownAll(() async {
    for (final id in projects) {
      await storage.delete(id);
    }
  });

  Future<String> project(String media) async {
    final id = await createProject([media]);
    projects.add(id);
    return id;
  }

  TimelineFilmstrip strip(WidgetTester tester) =>
      tester.widget<TimelineWidget>(find.byType(TimelineWidget)).filmstrip;

  /// Stored pictures of the newest video, by time.
  Future<Map<int, File>> stored() async {
    final root = Directory(
      p.join((await getTemporaryDirectory()).path, 'aveditor_source_frames'),
    );
    final dirs = root.listSync().whereType<Directory>().toList()
      ..sort(
        (a, b) => File(p.join(a.path, '.used')).statSync().modified.compareTo(
          File(p.join(b.path, '.used')).statSync().modified,
        ),
      );
    return {
      for (final file in dirs.last.listSync().whereType<File>())
        if (file.path.endsWith('.jpg'))
          int.parse(p.basenameWithoutExtension(file.path)): file,
    };
  }

  testWidgets('FS4 a 90 s video fills up and captions reuse it', (
    tester,
  ) async {
    final id = await project(
      await fixtures.brighteningVideo('fs_long.mp4', seconds: 90),
    );
    final clock = Stopwatch()..start();
    await openSavedProject(tester, id);
    await pumpUntil(
      tester,
      () => strip(tester).frames.isNotEmpty,
      reason: 'first strip',
    );
    reportValue('fs4_first_ms', clock.elapsedMilliseconds);
    reportValue('fs4_first_frames', strip(tester).frames.length);
    await pumpUntil(
      tester,
      () => strip(tester).frames.length >= 90,
      reason: 'every second',
      // A slow phone reads about one a second; they show as they come.
      timeout: const Duration(minutes: 3),
    );
    reportValue('fs4_full_ms', clock.elapsedMilliseconds);
    await screenshot(tester, 'fs4_timeline');

    final files = await stored();
    var bytes = 0;
    var last = -1.0;
    for (var s = 0; s < 90; s++) {
      final jpeg = files[s * 1000 + 500]!.readAsBytesSync();
      bytes += jpeg.length;
      final picture = img.decodeJpg(jpeg)!;
      expect(picture.height, 512);
      final light = picture.getPixel(100, 200).r.toDouble();
      expect(light, greaterThanOrEqualTo(last - 1), reason: 'second $s');
      if (s == 89) expect(light, greaterThan(180));
      if (s == 0) expect(light, lessThan(60));
      last = light;
    }
    reportValue('fs4_bytes', bytes);

    final build = Stopwatch()..start();
    final clip = await SceneClipService.instance.build(await loadSaved(id));
    reportValue('fs4_scene_ms', build.elapsedMilliseconds);
    expect(clip, isNotNull);
    expect((await stored()).length, files.length, reason: 'nothing read again');
  });

  testWidgets('FS5 filling waits while the preview plays', (tester) async {
    final id = await project(
      await fixtures.brighteningVideo('fs_play.mp4', seconds: 180),
    );
    await openSavedProject(tester, id);
    await pumpUntil(
      tester,
      () => strip(tester).frames.isNotEmpty,
      reason: 'first strip',
    );
    await NativeVideoEngine.instance.play();
    await pumpUntil(
      tester,
      () => NativeVideoEngine.instance.isPlaying,
      reason: 'playing',
    );
    // The session already running may finish.
    await settle(tester, const Duration(seconds: 1));
    final before = (await stored()).length;
    expect(before, lessThan(180), reason: 'still something to fill');
    await settle(tester, const Duration(seconds: 2));
    expect((await stored()).length, before);
    await NativeVideoEngine.instance.pause();
    await pumpUntil(
      tester,
      () => strip(tester).frames.length >= 180,
      reason: 'goes on after pause',
      timeout: const Duration(minutes: 5),
    );
  });

  testWidgets('FS6 leaving the editor stops filling', (tester) async {
    final id = await project(
      await fixtures.brighteningVideo('fs_leave.mp4', seconds: 200),
    );
    await openSavedProject(tester, id);
    await pumpUntil(
      tester,
      () => strip(tester).frames.isNotEmpty,
      reason: 'first strip',
    );
    Navigator.of(tester.element(find.byType(TimelineWidget))).pop();
    await settle(tester, const Duration(seconds: 2));
    final left = (await stored()).length;
    debugPrint('fs6 left=$left');
    await settle(tester, const Duration(seconds: 2));
    expect((await stored()).length, left);
    expect(tester.takeException(), isNull);
  });
}

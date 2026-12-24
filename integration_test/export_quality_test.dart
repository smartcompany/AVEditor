import 'dart:io';

import 'package:aveditor/models/export_quality_profile.dart';
import 'package:aveditor/models/video_project.dart';
import 'package:aveditor/services/export_service.dart';
import 'package:aveditor/services/native_video_engine.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter_test/flutter_test.dart';

import 'support/fixtures.dart';
import 'support/harness.dart';

/// TEST_CASES.md — Q1, Q2: the export quality setting decides the picture
/// size and how large the file gets.
void main() {
  initBinding();

  const length = Duration(seconds: 6);

  Future<({int bytes, int shortSide, double fps})> export(
    VideoProject project,
    ExportQualityProfile quality,
  ) async {
    final out = await const ExportService().exportToFile(
      project,
      quality: quality,
    );
    final info = await NativeVideoEngine.instance.probe(out);
    final bytes = await File(out).length();
    debugPrint(
      '[it] ${quality.name} ${info.width}x${info.height} ${info.fps} fps '
      '${info.duration?.inMilliseconds} ms '
      '${(bytes * 8 / 1e6 / length.inSeconds).toStringAsFixed(2)} Mbit/s',
    );
    expect(
      info.duration!.inMilliseconds,
      closeTo(length.inMilliseconds, 120),
      reason: '${quality.name} length',
    );
    await File(out).delete();
    return (
      bytes: bytes,
      shortSide: info.width < info.height ? info.width : info.height,
      fps: info.fps!,
    );
  }

  testWidgets('Q1 file size follows the quality setting', (tester) async {
    final fixtures = await Fixtures.create();
    final source = await fixtures.grainyVideo(seconds: length.inSeconds);
    final sourceBytes = await File(source).length();
    debugPrint(
      '[it] source '
      '${(sourceBytes * 8 / 1e6 / length.inSeconds).toStringAsFixed(2)} Mbit/s',
    );
    final saved = await loadSaved(await createProject([source]));
    final whole = saved.segments.single;
    final project = saved.copyWith(
      segments: [
        whole.copyWith(id: 'a', end: const Duration(seconds: 3)),
        whole.copyWith(id: 'b', start: const Duration(seconds: 3)),
      ],
    );

    final recommended = await export(
      project,
      ExportQualityProfile.recommended,
    );
    final smaller = await export(project, ExportQualityProfile.smaller);
    final high = await export(project, ExportQualityProfile.high);

    expect(recommended.shortSide, 1080);
    expect(smaller.shortSide, 720);
    expect(high.shortSide, 1080);
    expect(recommended.fps, closeTo(30, 1));
    expect(smaller.fps, closeTo(30, 1));
    // Android encoders that can't do 1080p60 fall back to 30.
    if (Platform.isIOS) expect(high.fps, closeTo(60, 1.5));
    expect(recommended.bytes, lessThan(sourceBytes * 1.5));
    expect(smaller.bytes, lessThan(recommended.bytes * 0.6));
  });

  testWidgets('Q2 smaller shrinks a video that was only trimmed', (
    tester,
  ) async {
    final fixtures = await Fixtures.create();
    final source = await fixtures.grainyVideo(seconds: length.inSeconds);
    final project = await loadSaved(await createProject([source]));
    final smaller = await export(project, ExportQualityProfile.smaller);
    expect(smaller.shortSide, 720);
  });

  testWidgets('Q3 best quality writes 60 frames a second', (tester) async {
    final fixtures = await Fixtures.create();
    final project = await loadSaved(
      await createProject([await fixtures.landscapeVideo()]),
    );
    final out = await const ExportService().exportToFile(
      project,
      quality: ExportQualityProfile.high,
    );
    final (frames, _) = await fixtures.videoFrameStats(out);
    final info = await NativeVideoEngine.instance.probe(out);
    final seconds = info.duration!.inMilliseconds / 1000;
    debugPrint('[it] Q3 $frames frames in $seconds s');
    expect(info.width, 1280);
    expect(seconds, closeTo(project.duration.inMilliseconds / 1000, 0.12));
    expect(frames / seconds, closeTo(60, 1.5));
  });

  testWidgets('Q4 progress keeps moving for a video cut into many pieces', (
    tester,
  ) async {
    final fixtures = await Fixtures.create();
    final source = await fixtures.grainyVideo(seconds: length.inSeconds);
    final saved = await loadSaved(await createProject([source]));
    final whole = saved.segments.single;
    const pieces = 60;
    final piece = length ~/ pieces;
    final project = saved.copyWith(
      segments: [
        for (var i = 0; i < pieces; i++)
          whole.copyWith(id: 'p$i', start: piece * i, end: piece * (i + 1)),
      ],
    );
    final seen = <double>[];
    final out = await const ExportService().exportToFile(
      project,
      onProgress: seen.add,
    );
    await File(out).delete();
    final moving = seen.where((p) => p > 0.06 && p < 0.94).toSet();
    debugPrint('[it] Q4 ${moving.length} steps between start and end');
    expect(moving.length, greaterThan(3));
    for (var i = 1; i < seen.length; i++) {
      expect(seen[i], greaterThanOrEqualTo(seen[i - 1]));
    }
  });
}

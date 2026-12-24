import 'dart:io';
import 'dart:math' as math;

import 'package:aveditor/models/applied_transition.dart';
import 'package:aveditor/models/canvas_ratio.dart';
import 'package:aveditor/models/clip_segment.dart';
import 'package:aveditor/models/project_music.dart';
import 'package:aveditor/models/text_entrance_animation.dart';
import 'package:aveditor/models/text_overlay.dart';
import 'package:aveditor/models/video_project.dart';
import 'package:aveditor/services/export_service.dart';
import 'package:aveditor/services/video_probe_service.dart';
import 'package:aveditor/utils/clip_segment_ops.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:path/path.dart' as p;

import 'support/fixtures.dart';
import 'support/harness.dart';

/// TEST_CASES.md P2 that need an export: B3–B5, D3, D4, E1–E4, F1–F4, G4.
/// Frames go to build/integration_response_data.json for a visual check.
void main() {
  initBinding();
  late Fixtures fixtures;
  const probe = VideoProbeService();

  setUpAll(() async {
    await ensureFirebase();
    fixtures = await Fixtures.create();
  });

  const fade = AppliedTransition(
    id: 'fade',
    version: 1,
    duration: Duration(seconds: 1),
  );

  Future<String> export(String id) async {
    return const ExportService().exportToFile(await loadSaved(id));
  }

  Future<int> lengthMs(String path) async {
    final d = await probe.readDuration(path);
    expect(d, isNotNull, reason: 'export has a duration');
    return d!.inMilliseconds;
  }

  testWidgets('B3/D3 transition: length preserved, even when over-long', (
    tester,
  ) async {
    final id = await createProject(
      [await fixtures.landscapeVideo(), await fixtures.shortsVideo()],
      edit: (project) {
        project.segments[0] = project.segments[0].copyWith(transition: fade);
      },
    );
    final out = await export(id);
    expect(await lengthMs(out), closeTo(6000, 70));
    reportFrame(
      'B3_export_at_cut',
      await fixtures.frameAt(out, const Duration(milliseconds: 3000)),
    );

    await openSavedProject(tester, id);
    await panPlayheadTo(tester, 3000);
    await settle(tester, const Duration(seconds: 1));
    await screenshot(tester, 'B3_preview_at_cut');

    // D3: a 5s transition between 3s clips is clamped, export still 6s.
    final longId = await createProject(
      [await fixtures.landscapeVideo(), await fixtures.shortsVideo()],
      edit: (project) {
        project.segments[0] = project.segments[0].copyWith(
          transition: const AppliedTransition(
            id: 'fade',
            version: 1,
            duration: Duration(seconds: 5),
          ),
        );
      },
    );
    final longOut = await export(longId);
    expect(await lengthMs(longOut), closeTo(6000, 70));
  });

  testWidgets('D4 outro on the last clip fades into the black tail', (
    tester,
  ) async {
    final id = await createProject(
      [await fixtures.landscapeVideo()],
      edit: (project) {
        project.segments[0] = project.segments[0].copyWith(transition: fade);
        // Text past the picture creates the black tail the outro fades into.
        project.overlays.add(
          TextOverlay(
            text: 'END',
            start: Duration.zero,
            end: const Duration(seconds: 5),
            offset: const Offset(0, 0.6),
          ),
        );
      },
    );
    final out = await export(id);
    expect(await lengthMs(out), closeTo(5000, 70));
    for (final ms in [2000, 3000, 4000]) {
      reportFrame(
        'D4_export_${ms}ms',
        await fixtures.frameAt(out, Duration(milliseconds: ms)),
      );
    }
  });

  testWidgets('B4/E1/E3/E4 text: same place in preview and export', (
    tester,
  ) async {
    late String overlayId;
    final id = await createProject(
      [await fixtures.landscapeVideo()],
      edit: (project) {
        final overlay = TextOverlay(
          text: 'HELLO',
          start: Duration.zero,
          end: const Duration(seconds: 5),
          offset: const Offset(0, 0.6),
          boxWidth: 600,
          boxHeight: 160,
          rotation: 0.2,
        );
        overlayId = overlay.id;
        project.overlays.add(overlay);
      },
    );

    // E1: persisted as set.
    final saved = await loadSaved(id);
    final stored = saved.overlays.single;
    expect(stored.id, overlayId);
    expect(stored.offset, const Offset(0, 0.6));
    expect(stored.rotation, closeTo(0.2, 1e-9));

    // E3: text past the 3s picture extends the export to 5s.
    final out = await export(id);
    expect(await lengthMs(out), closeTo(5000, 70));
    final withText = await fixtures.frameAt(out, const Duration(seconds: 1));
    final tail = await fixtures.frameAt(out, const Duration(seconds: 4));
    reportFrame('B4_export_1000ms', withText);
    reportFrame('E3_export_4000ms_black_tail', tail);
    // The text is burned in: the frame differs from the source picture, and
    // the black tail past the picture still shows it.
    final source = await fixtures.frameAt(
      await fixtures.landscapeVideo(),
      const Duration(seconds: 1),
    );
    final textShare = Fixtures.changedShare(withText, source);
    final tailShare = Fixtures.brightShare(tail);
    reportValue('B4_text_share', textShare);
    reportValue('E3_tail_bright_share', tailShare);
    expect(textShare, greaterThan(0.005), reason: 'text drawn on the picture');
    expect(
      tailShare,
      greaterThan(0.005),
      reason: 'text drawn on the black tail',
    );
    expect(tailShare, lessThan(0.15), reason: 'tail past the picture is black');

    await openSavedProject(tester, id);
    await panPlayheadTo(tester, 1000);
    await settle(tester, const Duration(seconds: 1));
    await screenshot(tester, 'B4_preview_1000ms');

    // E4: 9:16 canvas keeps the text at the same relative place.
    saved.canvas = CanvasRatio.vertical;
    await storage.save(saved);
    final vertical = await export(id);
    reportFrame(
      'E4_export_vertical_1000ms',
      await fixtures.frameAt(vertical, const Duration(seconds: 1)),
    );
  });

  testWidgets('E2 entrance animation differs between start and settled', (
    tester,
  ) async {
    final id = await createProject(
      [await fixtures.landscapeVideo()],
      edit: (project) {
        project.overlays.add(
          TextOverlay(
            text: 'FADE IN',
            start: Duration.zero,
            end: const Duration(seconds: 3),
            animationId: TextEntranceIds.fade,
            animationDurationMs: 1500,
          ),
        );
      },
    );
    final out = await export(id);
    final early = await fixtures.frameAt(
      out,
      const Duration(milliseconds: 100),
    );
    final late = await fixtures.frameAt(
      out,
      const Duration(milliseconds: 2500),
    );
    reportFrame('E2_export_100ms', early);
    reportFrame('E2_export_2500ms', late);
  });

  testWidgets('B5 rotated video exports rotated', (tester) async {
    final id = await createProject([
      await fixtures.landscapeVideo(),
    ], edit: (project) => project.rotation = math.pi / 2);
    final out = await export(id);
    final size = await probe.readFrameSize(out);
    expect(size.width / size.height, closeTo(1280 / 720, aspectTolerance));
    reportFrame(
      'B5_export_rotated',
      await fixtures.frameAt(out, const Duration(seconds: 1)),
    );

    await openSavedProject(tester, id);
    await screenshot(tester, 'B5_preview_rotated');
  });

  Future<ProjectMusic> addTone(
    VideoProject project, {
    Duration fadeIn = Duration.zero,
    Duration fadeOut = Duration.zero,
  }) async {
    final source = await fixtures.tone();
    final dir = Directory(p.join(project.projectDir, 'music'));
    await dir.create(recursive: true);
    await File(source).copy(p.join(dir.path, 'tone.m4a'));
    return ProjectMusic(
      title: 'tone',
      fileName: 'music/tone.m4a',
      fileDuration: const Duration(seconds: 8),
      volume: 1,
      fadeIn: fadeIn,
      fadeOut: fadeOut,
    );
  }

  testWidgets('F1/F4 music past the picture extends the export', (
    tester,
  ) async {
    final id = await createProject([await fixtures.landscapeVideo()]);
    final project = await loadSaved(id);
    project.musicTracks.add(await addTone(project));
    await storage.save(project);

    final out = await export(id);
    expect(await probe.hasAudioStream(out), isTrue);
    expect(await lengthMs(out), closeTo(8000, 100));
    final tail = await fixtures.meanVolume(
      out,
      start: const Duration(seconds: 5),
      length: const Duration(seconds: 1),
    );
    expect(tail, greaterThan(-40), reason: 'music audible after the picture');
  });

  testWidgets('F2 muted clip exports without its sound', (tester) async {
    final id = await createProject(
      [await fixtures.landscapeVideo()],
      edit: (project) {
        project.segments[0] = project.segments[0].copyWith(volume: 0);
      },
    );
    final out = await export(id);
    if (!await probe.hasAudioStream(out)) return; // silent = no track is fine
    final level = await fixtures.meanVolume(
      out,
      start: const Duration(milliseconds: 500),
      length: const Duration(seconds: 2),
    );
    expect(level, lessThan(-60));
  });

  testWidgets('F3 music fades in and out', (tester) async {
    final id = await createProject([await fixtures.landscapeVideo()]);
    final project = await loadSaved(id);
    project.segments[0] = project.segments[0].copyWith(volume: 0);
    project.musicTracks.add(
      await addTone(
        project,
        fadeIn: const Duration(seconds: 2),
        fadeOut: const Duration(seconds: 2),
      ),
    );
    await storage.save(project);

    final out = await export(id);
    Future<double> at(int ms) => fixtures.meanVolume(
      out,
      start: Duration(milliseconds: ms),
      length: const Duration(milliseconds: 300),
    );
    final start = await at(0);
    final middle = await at(4000);
    final end = await at(7650);
    expect(middle - start, greaterThan(6), reason: 'fade in $start → $middle');
    expect(middle - end, greaterThan(6), reason: 'fade out $middle → $end');
  });

  testWidgets('G4 ten clips with a transition on every cut', (tester) async {
    final sources = [
      await fixtures.landscapeVideo(),
      await fixtures.shortsVideo(),
      await fixtures.squareVideo(),
      await fixtures.landscapePhoto(),
      await fixtures.portraitPhoto(),
    ];
    final id = await createProject(
      [...sources, ...sources],
      edit: (project) {
        for (var i = 0; i < project.segments.length - 1; i++) {
          project.segments[i] = project.segments[i].copyWith(transition: fade);
        }
      },
    );
    final saved = await loadSaved(id);
    expect(saved.segments, hasLength(10));
    final expected = exportTimelineDuration(saved.segments).inMilliseconds;

    await openSavedProject(tester, id);
    await screenshot(tester, 'G4_ten_clips');

    final out = await export(id);
    expect(await lengthMs(out), closeTo(expected, 100));
  });

  testWidgets('G5 one video cut into 72 pieces exports (track reuse)', (
    tester,
  ) async {
    // A long video trimmed into many pieces (a real user had 66) used to
    // fail on device: one composition track per piece ran out of decoders.
    final video = await fixtures.brighteningVideo('g5_bright.mp4', seconds: 24);
    const short = AppliedTransition(
      id: 'fade',
      version: 1,
      duration: Duration(milliseconds: 200),
    );
    final id = await createProject(
      [video],
      edit: (project) {
        final mediaId = project.segments.first.mediaId;
        project.segments
          ..clear()
          ..addAll([
            for (var k = 0; k < 72; k++)
              ClipSegment(
                mediaId: mediaId,
                // 20 ms cut out between pieces, like split + delete.
                start: Duration(milliseconds: k * 320),
                end: Duration(milliseconds: k * 320 + 300),
                transition: k % 8 == 7 ? short : null,
              ),
          ]);
      },
    );
    final saved = await loadSaved(id);
    expect(saved.segments, hasLength(72));
    final expected = exportTimelineDuration(saved.segments).inMilliseconds;

    final out = await export(id);
    expect(await lengthMs(out), closeTo(expected, 100));
    // Later pieces come from later (brighter) source time.
    Future<int> lumaAt(int ms) async {
      final frame = await fixtures.frameAt(out, Duration(milliseconds: ms));
      final (r, g, b) = Fixtures.colorAt(frame, 0.5, 0.5);
      return (r + g + b) ~/ 3;
    }

    final early = await lumaAt(1500);
    final middle = await lumaAt(expected ~/ 2);
    final late = await lumaAt(expected - 500);
    expect(middle, greaterThan(early + 15), reason: 'early $early mid $middle');
    expect(late, greaterThan(middle + 15), reason: 'mid $middle late $late');
  });
}

import 'dart:async';
import 'dart:io';

import 'package:aveditor/models/clip_segment.dart';
import 'package:aveditor/models/video_project.dart';
import 'package:aveditor/services/all_in_one/all_in_one_footage.dart';
import 'package:aveditor/services/media_concat_service.dart';
import 'package:aveditor/services/source_frame_store.dart';
import 'package:aveditor/utils/av_editor_log.dart';
import 'package:flutter/foundation.dart';

/// A picture out of the user's own clips.
typedef AllInOneMoment = ({
  String path,
  bool isImage,
  int timeMs,
  int quarterTurns,
});

typedef AllInOneStill = ({File file, int quarterTurns});

/// Up to [count] moments from all over the clips of [project], in timeline
/// order. A photo comes only once.
@visibleForTesting
List<AllInOneMoment> allInOneMoments(VideoProject project, int count) {
  final byId = {for (final s in project.segments) s.id: s};
  final clips = [
    for (final footage in allInOneFootage(project))
      if (byId[footage.mediaId] case final segment?)
        (segment: segment, isImage: footage.isImage),
  ];
  final out = <AllInOneMoment>{};
  for (var i = 0; i < count && clips.isNotEmpty; i++) {
    final place = (i + 0.5) / count * clips.length;
    final (:segment, :isImage) = clips[place.floor()];
    final path = project.pathForSegment(segment);
    if (path == null) continue;
    final still = isImage || MediaConcatService.isImagePath(path);
    out.add((
      path: path,
      isImage: still,
      timeMs: still ? 0 : _timeIn(segment, place - place.floor()),
      quarterTurns: segment.frame.quarterTurns,
    ));
  }
  return out.toList();
}

/// The stored picture's time where the clip has it, so that the same second
/// is not read again for the AI.
int _timeIn(ClipSegment segment, double share) {
  final exact = (segment.start + segment.sourceDuration * share).inMilliseconds;
  final stored = SourceFrameStore.slotOf(exact);
  return stored >= segment.start.inMilliseconds &&
          stored < segment.end.inMilliseconds
      ? stored
      : exact;
}

/// Reads [count] pictures of [project] and hands over all there are so far
/// with every new one, in timeline order.
Future<void> loadAllInOneStills(
  VideoProject project, {
  required int count,
  required void Function(List<AllInOneStill> stills) onStills,
  required bool Function() cancelled,
}) async {
  final moments = allInOneMoments(project, count);
  final files = <AllInOneMoment, File>{};
  void add(AllInOneMoment moment, File? file) {
    if (file == null || cancelled()) return;
    files[moment] = file;
    onStills([
      for (final m in moments)
        if (files[m] case final file?)
          (file: file, quarterTurns: m.quarterTurns),
    ]);
  }

  final videos = <String, List<AllInOneMoment>>{};
  for (final moment in moments) {
    if (moment.isImage) {
      add(moment, File(moment.path));
    } else {
      (videos[moment.path] ??= []).add(moment);
    }
  }
  for (final MapEntry(key: path, value: wanted) in videos.entries) {
    try {
      await SourceFrameStore.instance.load(
        video: path,
        timesMs: wanted.map((m) => m.timeMs),
        cancelled: cancelled,
        onFrame: (timeMs, file) async {
          for (final moment in wanted.where((m) => m.timeMs == timeMs)) {
            add(moment, file);
          }
        },
      );
    } catch (error) {
      // Only decoration: the page works without.
      avEditorLog('all-in-one picture failed: $error');
    }
  }
}

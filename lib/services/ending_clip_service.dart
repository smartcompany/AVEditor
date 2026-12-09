import 'dart:io';

import 'package:aveditor/services/media_pick_batch.dart';
import 'package:flutter/services.dart';
import 'package:path/path.dart' as p;
import 'package:path_provider/path_provider.dart';

/// The bundled "Made with EasyClip" ending (timeline "+ 엔딩" chip).
///
/// Rendered by `tool/make_ending_clips.py` in three frame shapes; the one
/// closest to the project frame is appended as a normal, deletable clip.
class EndingClipService {
  const EndingClipService();

  static const duration = Duration(seconds: 2);

  /// Asset for a frame [aspect] (width / height).
  static String assetFor(double aspect) {
    if (aspect >= 1.25) return 'assets/ending/ending_landscape.mp4';
    if (aspect >= 0.85) return 'assets/ending/ending_square.mp4';
    return 'assets/ending/ending_portrait.mp4';
  }

  /// Copies the ending for [aspect] out of the bundle, ready to append.
  Future<MediaPickBatch> batchFor(double aspect) async {
    final asset = assetFor(aspect);
    final data = await rootBundle.load(asset);
    final dir = await getTemporaryDirectory();
    final out = File(p.join(dir.path, 'easyclip_${p.basename(asset)}'));
    await out.writeAsBytes(
      data.buffer.asUint8List(data.offsetInBytes, data.lengthInBytes),
      flush: true,
    );
    return MediaPickBatch(
      items: [
        MediaPickItem(path: out.path, duration: duration, isEnding: true),
      ],
    );
  }
}

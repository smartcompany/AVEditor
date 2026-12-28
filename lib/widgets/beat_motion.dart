import 'package:aveditor/models/beat_hit.dart';
import 'package:flutter/material.dart';

/// [child], the whole picture without texts, moved by [hits] as in the export.
class BeatMotion extends StatelessWidget {
  const BeatMotion({
    super.key,
    required this.hits,
    required this.position,
    required this.child,
  });

  final List<BeatHit> hits;
  final Duration position;
  final Widget child;

  @override
  Widget build(BuildContext context) {
    // The same widgets around [child] at all times: it holds the video.
    final pose = BeatPose.at(hits, position);
    return ClipRect(
      child: Stack(
        fit: StackFit.expand,
        children: [
          FractionalTranslation(
            translation: Offset(pose.dx, pose.dy),
            child: Transform.scale(scale: pose.scale, child: child),
          ),
          if (pose.white > 0)
            ColoredBox(color: Colors.white.withValues(alpha: pose.white)),
        ],
      ),
    );
  }
}

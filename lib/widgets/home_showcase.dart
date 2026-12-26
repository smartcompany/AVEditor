import 'package:aveditor/models/showcase_clip.dart';
import 'package:aveditor/theme/app_theme.dart';
import 'package:aveditor/widgets/muted_loop_clip.dart';
import 'package:flutter/material.dart';
import 'package:video_player/video_player.dart';

/// First-run home (no projects yet): the bundled travel clip plays muted on
/// a loop with its captions, so people see what the app makes before they
/// pick anything. The button goes to their own videos.
class HomeShowcase extends StatefulWidget {
  const HomeShowcase({
    super.key,
    required this.title,
    required this.body,
    required this.buttonLabel,
    required this.badge,
    required this.cues,
    required this.onCaptionMine,
  });

  final String title;
  final String body;
  final String buttonLabel;

  /// Small tag over the clip ("AI 자막").
  final String badge;
  final List<ShowcaseCue> cues;
  final VoidCallback onCaptionMine;

  @override
  State<HomeShowcase> createState() => _HomeShowcaseState();
}

class _HomeShowcaseState extends State<HomeShowcase> {
  String? _caption;

  void _onPosition(Duration position) {
    final next = ShowcaseClip.textAt(widget.cues, position);
    if (next != _caption && mounted) setState(() => _caption = next);
  }

  @override
  Widget build(BuildContext context) {
    return Container(
      key: const Key('home-showcase'),
      padding: const EdgeInsets.all(AppSpace.m),
      decoration: BoxDecoration(
        color: AppTheme.surface,
        borderRadius: BorderRadius.circular(AppRadius.l),
      ),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.center,
        children: [
          SizedBox(width: 132, child: _buildClip()),
          const SizedBox(width: AppSpace.l),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              mainAxisSize: MainAxisSize.min,
              children: [
                Text(widget.title, style: AppType.headline),
                const SizedBox(height: AppSpace.xs),
                Text(widget.body, style: AppType.caption),
                const SizedBox(height: AppSpace.l),
                SizedBox(
                  width: double.infinity,
                  child: FilledButton.tonal(
                    key: const Key('home-showcase-caption-mine'),
                    onPressed: widget.onCaptionMine,
                    style: FilledButton.styleFrom(
                      padding: const EdgeInsets.symmetric(
                        horizontal: AppSpace.m,
                      ),
                    ),
                    // Always one line: the column beside the clip is narrow.
                    child: FittedBox(
                      fit: BoxFit.scaleDown,
                      child: Text(widget.buttonLabel, maxLines: 1),
                    ),
                  ),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildClip() {
    return MutedLoopClip(
      aspectRatio: ShowcaseClip.frameAspect,
      open: () => VideoPlayerController.asset(
        ShowcaseClip.assetPath,
        videoPlayerOptions: VideoPlayerOptions(mixWithOthers: true),
      ),
      onPosition: _onPosition,
      children: [
            Positioned(
              left: 6,
              top: 6,
              child: Container(
                padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 2),
                decoration: BoxDecoration(
                  color: AppTheme.accent,
                  borderRadius: BorderRadius.circular(AppRadius.pill),
                ),
                child: Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    const Icon(
                      Icons.auto_awesome_rounded,
                      size: 11,
                      color: Colors.white,
                    ),
                    const SizedBox(width: 3),
                    Text(
                      widget.badge,
                      style: const TextStyle(
                        color: Colors.white,
                        fontSize: 10,
                        fontWeight: FontWeight.w700,
                      ),
                    ),
                  ],
                ),
              ),
            ),
            if (_caption != null)
              Positioned(
                left: 6,
                right: 6,
                bottom: 18,
                child: AnimatedSwitcher(
                  duration: const Duration(milliseconds: 200),
                  child: Text(
                    _caption!,
                    key: ValueKey(_caption),
                    textAlign: TextAlign.center,
                    style: const TextStyle(
                      color: Colors.white,
                      fontSize: 12,
                      height: 1.25,
                      fontWeight: FontWeight.w800,
                      shadows: [
                        Shadow(blurRadius: 4, color: Colors.black),
                        Shadow(blurRadius: 1, color: Colors.black),
                      ],
                    ),
                  ),
                ),
              ),
      ],
    );
  }
}

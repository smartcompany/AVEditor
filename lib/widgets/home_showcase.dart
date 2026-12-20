import 'dart:async';

import 'package:aveditor/navigation/app_navigator.dart';
import 'package:aveditor/services/showcase_sample_service.dart';
import 'package:aveditor/theme/app_theme.dart';
import 'package:flutter/material.dart';
import 'package:video_player/video_player.dart';

/// First-run home (no projects yet): the bundled travel clip plays muted on
/// a loop with its captions, so people see what the app makes before they
/// pick anything. One button opens the same clip as an editable project.
class HomeShowcase extends StatefulWidget {
  const HomeShowcase({
    super.key,
    required this.title,
    required this.body,
    required this.sampleLabel,
    required this.badge,
    required this.cues,
    required this.onTrySample,
    this.busy = false,
  });

  final String title;
  final String body;
  final String sampleLabel;

  /// Small tag over the clip ("AI 자막").
  final String badge;
  final List<ShowcaseCue> cues;
  final VoidCallback? onTrySample;
  final bool busy;

  @override
  State<HomeShowcase> createState() => _HomeShowcaseState();
}

class _HomeShowcaseState extends State<HomeShowcase> with RouteAware {
  VideoPlayerController? _controller;
  String? _caption;

  @override
  void initState() {
    super.initState();
    final controller = VideoPlayerController.asset(
      ShowcaseSample.assetPath,
      videoPlayerOptions: VideoPlayerOptions(mixWithOthers: true),
    );
    _controller = controller;
    controller.addListener(_onTick);
    controller.initialize().then((_) async {
      if (!mounted) return;
      await controller.setVolume(0);
      await controller.setLooping(true);
      await controller.play();
      if (mounted) setState(() {});
    }).catchError((Object _) {
      // No clip (asset missing / decoder busy): the card still works.
    });
  }

  void _onTick() {
    final controller = _controller;
    if (controller == null) return;
    final next = ShowcaseSample.textAt(
      widget.cues,
      controller.value.position,
    );
    if (next != _caption && mounted) setState(() => _caption = next);
  }

  ModalRoute<void>? _route;

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    final route = ModalRoute.of(context);
    if (route == _route) return;
    if (_route != null) AppNavigator.routeObserver.unsubscribe(this);
    _route = route;
    if (route != null) AppNavigator.routeObserver.subscribe(this, route);
  }

  // Another screen on top (editor, settings…): stop decoding underneath.
  @override
  void didPushNext() => unawaited(_controller?.pause());

  @override
  void didPopNext() {
    final controller = _controller;
    if (controller != null && controller.value.isInitialized) {
      unawaited(controller.play());
    }
  }

  @override
  void dispose() {
    if (_route != null) AppNavigator.routeObserver.unsubscribe(this);
    _controller?.removeListener(_onTick);
    _controller?.dispose();
    super.dispose();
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
                  child: FilledButton.tonalIcon(
                    key: const Key('home-showcase-try'),
                    onPressed: widget.busy ? null : widget.onTrySample,
                    icon: widget.busy
                        ? const SizedBox(
                            width: 16,
                            height: 16,
                            child: CircularProgressIndicator(strokeWidth: 2),
                          )
                        : const Icon(Icons.auto_awesome_rounded, size: 18),
                    label: Text(widget.sampleLabel),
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
    final controller = _controller;
    final ready = controller != null && controller.value.isInitialized;
    return ClipRRect(
      borderRadius: BorderRadius.circular(AppRadius.m),
      child: AspectRatio(
        aspectRatio: ShowcaseSample.frameAspect,
        child: Stack(
          fit: StackFit.expand,
          children: [
            const ColoredBox(color: Colors.black),
            if (ready)
              FittedBox(
                fit: BoxFit.cover,
                clipBehavior: Clip.hardEdge,
                child: SizedBox(
                  width: controller.value.size.width,
                  height: controller.value.size.height,
                  child: VideoPlayer(controller),
                ),
              ),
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
        ),
      ),
    );
  }
}

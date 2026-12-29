import 'dart:async';

import 'package:aveditor/navigation/app_navigator.dart';
import 'package:aveditor/theme/app_theme.dart';
import 'package:flutter/material.dart';
import 'package:video_player/video_player.dart';

/// A small video that plays without sound on a loop, and rests while another
/// screen (editor, settings…) covers it.
class MutedLoopClip extends StatefulWidget {
  const MutedLoopClip({
    super.key,
    required this.open,
    required this.aspectRatio,
    this.onPosition,
    this.still,
    this.colorFilter,
    this.children = const [],
  });

  /// Makes the player; called once.
  final VideoPlayerController Function() open;
  final double aspectRatio;
  final ValueChanged<Duration>? onPosition;

  /// Picture shown until the video is there.
  final Uri? still;

  /// Put on the video and [still], not on [children].
  final ColorFilter? colorFilter;

  /// On top of the video, in a [Stack].
  final List<Widget> children;

  @override
  State<MutedLoopClip> createState() => _MutedLoopClipState();
}

class _MutedLoopClipState extends State<MutedLoopClip> with RouteAware {
  late final VideoPlayerController _controller = widget.open();
  ModalRoute<void>? _route;

  @override
  void initState() {
    super.initState();
    _controller.addListener(_onTick);
    unawaited(_start());
  }

  Future<void> _start() async {
    try {
      await _controller.initialize();
      if (!mounted) return;
      await _controller.setVolume(0);
      await _controller.setLooping(true);
      if (_route?.isCurrent ?? true) await _controller.play();
      if (mounted) setState(() {});
    } catch (error) {
      // File gone or decoder busy: what is around the clip still works.
      debugPrint('[MutedLoopClip] $error');
    }
  }

  void _onTick() => widget.onPosition?.call(_controller.value.position);

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    final route = ModalRoute.of(context);
    if (route == _route) return;
    if (_route != null) AppNavigator.routeObserver.unsubscribe(this);
    _route = route;
    if (route != null) AppNavigator.routeObserver.subscribe(this, route);
  }

  @override
  void didPushNext() => unawaited(_controller.pause());

  @override
  void didPopNext() {
    if (_controller.value.isInitialized) unawaited(_controller.play());
  }

  @override
  void dispose() {
    if (_route != null) AppNavigator.routeObserver.unsubscribe(this);
    _controller.removeListener(_onTick);
    unawaited(_controller.dispose());
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final value = _controller.value;
    final still = widget.still;
    final picture = value.isInitialized
        ? FittedBox(
            fit: BoxFit.cover,
            clipBehavior: Clip.hardEdge,
            child: SizedBox(
              width: value.size.width,
              height: value.size.height,
              child: VideoPlayer(_controller),
            ),
          )
        : still == null
        ? null
        : Image.network(
            '$still',
            fit: BoxFit.cover,
            errorBuilder: (_, _, _) => const SizedBox.shrink(),
          );
    final filter = widget.colorFilter;
    return ClipRRect(
      borderRadius: BorderRadius.circular(AppRadius.m),
      child: AspectRatio(
        aspectRatio: widget.aspectRatio,
        child: Stack(
          fit: StackFit.expand,
          children: [
            const ColoredBox(color: Colors.black),
            if (picture != null)
              filter == null
                  ? picture
                  : ColorFiltered(colorFilter: filter, child: picture),
            ...widget.children,
          ],
        ),
      ),
    );
  }
}

import 'package:aveditor/l10n/l10n_extensions.dart';
import 'package:aveditor/models/auto_cut_example.dart';
import 'package:aveditor/models/video_effect.dart';
import 'package:aveditor/theme/app_theme.dart';
import 'package:aveditor/widgets/app_ui.dart';
import 'package:aveditor/widgets/muted_loop_clip.dart';
import 'package:aveditor/widgets/video_effect_paint.dart';
import 'package:flutter/material.dart';
import 'package:flutter/scheduler.dart';
import 'package:video_player/video_player.dart';

/// Where the user's video goes: until then the example plays there in the
/// colours and under the effect of the chosen theme, with the button to add
/// their own.
class AutoCutExampleCard extends StatelessWidget {
  const AutoCutExampleCard({
    super.key,
    required this.example,
    required this.look,
    required this.effect,
    required this.busy,
    required this.onAdd,
  });

  final AutoCutExample example;
  final VideoLook? look;
  final VideoEffect? effect;

  /// The gallery is open, or what was picked is still on its way.
  final bool busy;
  final VoidCallback onAdd;

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    return Padding(
      padding: const EdgeInsets.fromLTRB(
        AppSpace.page,
        AppSpace.s,
        AppSpace.page,
        AppSpace.s,
      ),
      child: Center(
        child: MutedLoopClip(
          aspectRatio: 9 / 16,
          open: () => VideoPlayerController.networkUrl(
            example.video,
            videoPlayerOptions: VideoPlayerOptions(mixWithOthers: true),
          ),
          // Until the video is there, and when it cannot be played.
          still: example.pictures.firstOrNull,
          colorFilter: switch (look) {
            final look? => ColorFilter.matrix(look.matrix),
            null => null,
          },
          children: [
            if (effect case final effect?)
              _RunningEffect(key: ValueKey(effect.id), effect: effect),
            Positioned(
              left: AppSpace.s,
              top: AppSpace.s,
              child: DecoratedBox(
                decoration: BoxDecoration(
                  color: Colors.black54,
                  borderRadius: BorderRadius.circular(AppRadius.pill),
                ),
                child: Padding(
                  padding: const EdgeInsets.symmetric(
                    horizontal: AppSpace.s,
                    vertical: AppSpace.xs,
                  ),
                  child: Text(
                    l10n.videoCutExample,
                    style: AppType.caption.copyWith(color: Colors.white),
                  ),
                ),
              ),
            ),
            // The whole picture adds a video, the button says so.
            Positioned.fill(
              child: GestureDetector(
                behavior: HitTestBehavior.opaque,
                onTap: busy ? null : onAdd,
              ),
            ),
            Positioned(
              left: AppSpace.m,
              right: AppSpace.m,
              bottom: AppSpace.m,
              child: Center(
                child: FilledButton.icon(
                  key: const Key('auto-cut-add'),
                  onPressed: busy ? null : onAdd,
                  icon: busy
                      ? const SizedBox.square(
                          dimension: 18,
                          child: CircularProgressIndicator(strokeWidth: 2.5),
                        )
                      : const Icon(Icons.add_rounded),
                  label: OneLineText(l10n.videoCutAdd),
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

/// [effect] by its own clock: the player tells its position too seldom for
/// smooth motion.
class _RunningEffect extends StatefulWidget {
  const _RunningEffect({super.key, required this.effect});

  final VideoEffect effect;

  @override
  State<_RunningEffect> createState() => _RunningEffectState();
}

class _RunningEffectState extends State<_RunningEffect>
    with SingleTickerProviderStateMixin {
  final _elapsed = ValueNotifier(Duration.zero);
  late final Ticker _ticker = createTicker((at) => _elapsed.value = at);

  @override
  void initState() {
    super.initState();
    _ticker.start();
  }

  @override
  void dispose() {
    _ticker.dispose();
    _elapsed.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => ValueListenableBuilder(
    valueListenable: _elapsed,
    builder: (_, elapsed, _) =>
        VideoEffectView(effect: widget.effect, elapsed: elapsed),
  );
}

import 'dart:io';

import 'package:aveditor/l10n/l10n_extensions.dart';
import 'package:aveditor/services/auto_cut/auto_cut_suggestion_service.dart';
import 'package:aveditor/theme/app_theme.dart';
import 'package:aveditor/widgets/muted_loop_clip.dart';
import 'package:flutter/material.dart';
import 'package:video_player/video_player.dart';

/// Home: a video made of the user's latest clips, playing without sound.
/// While it is being made the card says so in the same place and size.
class AutoCutSuggestionCard extends StatelessWidget {
  const AutoCutSuggestionCard({
    super.key,
    required this.cut,
    required this.onOpen,
    required this.onHide,
  });

  /// Null while it is being made.
  final SuggestedCut? cut;
  final VoidCallback? onOpen;
  final VoidCallback onHide;

  static const _clipWidth = 116.0;
  static const _clipAspect = 4 / 5;

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    final cut = this.cut;
    return Container(
      key: const Key('auto-cut-suggestion'),
      padding: const EdgeInsets.all(AppSpace.m),
      decoration: BoxDecoration(
        color: AppTheme.surface,
        borderRadius: BorderRadius.circular(AppRadius.l),
      ),
      child: Row(
        children: [
          SizedBox(
            width: _clipWidth,
            child: cut == null
                ? const _Making(aspectRatio: _clipAspect)
                : GestureDetector(
                    onTap: onOpen,
                    child: MutedLoopClip(
                      key: ValueKey(cut.previewPath),
                      aspectRatio: _clipAspect,
                      open: () => VideoPlayerController.file(
                        File(cut.previewPath),
                        videoPlayerOptions: VideoPlayerOptions(
                          mixWithOthers: true,
                        ),
                      ),
                    ),
                  ),
          ),
          const SizedBox(width: AppSpace.l),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              mainAxisSize: MainAxisSize.min,
              children: [
                Text(
                  cut == null
                      ? l10n.autoCutSuggestMaking
                      : l10n.autoCutSuggestTitle,
                  style: AppType.headline,
                ),
                const SizedBox(height: AppSpace.xs),
                Text(
                  cut == null
                      ? l10n.autoCutSuggestMakingNote
                      : l10n.autoCutSuggestBody,
                  style: AppType.caption,
                ),
                if (cut != null) ...[
                  const SizedBox(height: AppSpace.s),
                  SizedBox(
                    width: double.infinity,
                    child: FilledButton.tonal(
                      key: const Key('auto-cut-suggestion-open'),
                      onPressed: onOpen,
                      child: FittedBox(
                        fit: BoxFit.scaleDown,
                        child: Text(l10n.autoCutSuggestOpen, maxLines: 1),
                      ),
                    ),
                  ),
                  SizedBox(
                    width: double.infinity,
                    child: TextButton(
                      key: const Key('auto-cut-suggestion-hide'),
                      onPressed: onHide,
                      style: TextButton.styleFrom(
                        foregroundColor: AppTheme.muted,
                      ),
                      child: Text(l10n.autoCutSuggestHide),
                    ),
                  ),
                ],
              ],
            ),
          ),
        ],
      ),
    );
  }
}

class _Making extends StatelessWidget {
  const _Making({required this.aspectRatio});

  final double aspectRatio;

  @override
  Widget build(BuildContext context) => AspectRatio(
    aspectRatio: aspectRatio,
    child: DecoratedBox(
      decoration: BoxDecoration(
        color: AppTheme.surfaceElevated,
        borderRadius: BorderRadius.circular(AppRadius.m),
      ),
      child: const Center(
        child: SizedBox.square(
          dimension: 24,
          child: CircularProgressIndicator(strokeWidth: 2),
        ),
      ),
    ),
  );
}

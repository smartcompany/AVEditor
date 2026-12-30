import 'package:aveditor/l10n/l10n_extensions.dart';
import 'package:aveditor/models/showcase_clip.dart';
import 'package:aveditor/services/auto_caption_service.dart';
import 'package:aveditor/theme/app_theme.dart';
import 'package:aveditor/widgets/app_ui.dart';
import 'package:flutter/material.dart';

/// First step of AI captions: captions the AI writes, or captions of what is
/// said, each shown by a picture of what comes out. Null when dismissed.
Future<CaptionMode?> showCaptionKindDialog(BuildContext context) =>
    showDialog<CaptionMode>(
      context: context,
      builder: (dialogContext) {
        final l10n = dialogContext.l10n;
        void pick(CaptionMode mode) => Navigator.of(dialogContext).pop(mode);
        return Dialog(
          key: const Key('caption-kinds'),
          backgroundColor: AppTheme.surface,
          insetPadding: const EdgeInsets.all(AppSpace.page),
          child: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 400),
            child: SingleChildScrollView(
              padding: const EdgeInsets.fromLTRB(
                AppSpace.m,
                AppSpace.xl,
                AppSpace.m,
                AppSpace.m,
              ),
              child: Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  Text(
                    l10n.captionKindTitle,
                    textAlign: TextAlign.center,
                    style: AppType.title,
                  ),
                  const SizedBox(height: AppSpace.l),
                  Row(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Expanded(
                        child: _KindCard(
                          key: const Key('caption-kind-scene'),
                          title: l10n.captionKindScene,
                          body: l10n.captionKindSceneBody,
                          caption: l10n.showcaseCaption1,
                          picture: Image.asset(
                            ShowcaseClip.stillPath,
                            fit: BoxFit.cover,
                          ),
                          onTap: () => pick(CaptionMode.scene),
                        ),
                      ),
                      Expanded(
                        child: _KindCard(
                          key: const Key('caption-kind-speech'),
                          title: l10n.captionKindSpeech,
                          body: l10n.captionKindSpeechBody,
                          caption: l10n.captionKindSpeechSample,
                          picture: const _VoicePicture(),
                          onTap: () => pick(CaptionMode.speech),
                        ),
                      ),
                    ],
                  ),
                ],
              ),
            ),
          ),
        );
      },
    );

/// A small frame with its caption, and what makes it under it.
class _KindCard extends StatelessWidget {
  const _KindCard({
    super.key,
    required this.title,
    required this.body,
    required this.caption,
    required this.picture,
    required this.onTap,
  });

  final String title;
  final String body;

  /// Drawn on [picture] the way the app puts captions on a video.
  final String caption;
  final Widget picture;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) => Material(
    color: Colors.transparent,
    borderRadius: BorderRadius.circular(AppRadius.l),
    clipBehavior: Clip.antiAlias,
    child: InkWell(
      onTap: onTap,
      child: Padding(
        padding: const EdgeInsets.all(AppSpace.s),
        child: Column(
          children: [
            AspectRatio(
              aspectRatio: 3 / 4,
              child: ClipRRect(
                borderRadius: BorderRadius.circular(AppRadius.m),
                child: Stack(
                  fit: StackFit.expand,
                  children: [
                    picture,
                    Positioned(
                      left: AppSpace.s,
                      right: AppSpace.s,
                      bottom: AppSpace.l,
                      child: Text(
                        caption,
                        textAlign: TextAlign.center,
                        style: AppType.caption.copyWith(
                          color: Colors.white,
                          fontWeight: FontWeight.w800,
                          shadows: const [
                            Shadow(blurRadius: 4),
                            Shadow(blurRadius: 1),
                          ],
                        ),
                      ),
                    ),
                  ],
                ),
              ),
            ),
            const SizedBox(height: AppSpace.m),
            OneLineText(title, style: AppType.headline.copyWith(fontSize: 15)),
            const SizedBox(height: AppSpace.xs),
            OneLineText(body, style: AppType.caption),
            const SizedBox(height: AppSpace.xs),
          ],
        ),
      ),
    ),
  );
}

/// A voice: sound bars over the app's own pink to violet.
class _VoicePicture extends StatelessWidget {
  const _VoicePicture();

  /// Heights of the bars, as parts of the tallest.
  static const _bars = [0.25, 0.5, 0.85, 0.45, 1.0, 0.65, 0.9, 0.4, 0.2];

  @override
  Widget build(BuildContext context) => DecoratedBox(
    decoration: const BoxDecoration(gradient: AppTheme.magic),
    child: DecoratedBox(
      // Dims it so white bars and captions stand out.
      decoration: const BoxDecoration(color: Color(0x73000000)),
      child: Align(
        alignment: const Alignment(0, -0.25),
        child: SizedBox(
          height: 64,
          child: Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              for (final bar in _bars)
                Container(
                  width: 5,
                  height: 64 * bar,
                  margin: const EdgeInsets.symmetric(horizontal: 2.5),
                  decoration: BoxDecoration(
                    color: Colors.white,
                    borderRadius: BorderRadius.circular(AppRadius.pill),
                  ),
                ),
            ],
          ),
        ),
      ),
    ),
  );
}

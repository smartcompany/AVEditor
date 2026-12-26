import 'package:aveditor/l10n/app_localizations.dart';
import 'package:aveditor/theme/app_theme.dart';
import 'package:flutter/material.dart';

/// Thumbnail and description of a video about to be uploaded. The thumbnail
/// always has the shape of the video: wide ones fill the row with the
/// description below, others leave room for it beside them.
class UploadVideoCard extends StatelessWidget {
  const UploadVideoCard({
    super.key,
    required this.aspect,
    required this.picture,
    required this.duration,
    required this.onEdit,
    this.editLabel,
    required this.description,
  });

  /// Width / height of the video.
  final double aspect;
  final Widget picture;
  final String duration;

  /// Null while the thumbnail cannot be changed.
  final VoidCallback? onEdit;

  /// Instead of "Edit thumbnail", where one can only be chosen.
  final String? editLabel;
  final Widget description;

  static const _besideHeight = 138.0;

  /// Keeps a wide thumbnail from filling a tablet or desktop window.
  static const _mostHeight = 280.0;

  @override
  Widget build(BuildContext context) {
    final wide = aspect > 1.05;
    final thumbnail = AspectRatio(
      aspectRatio: aspect,
      child: _thumbnail(context, wide: wide),
    );
    // One Flex for both, so a description being typed survives a change.
    return Flex(
      direction: wide ? Axis.vertical : Axis.horizontal,
      mainAxisSize: wide ? MainAxisSize.min : MainAxisSize.max,
      crossAxisAlignment: wide
          ? CrossAxisAlignment.start
          : CrossAxisAlignment.center,
      children: [
        ConstrainedBox(
          constraints: BoxConstraints(
            maxHeight: wide ? _mostHeight : _besideHeight,
          ),
          child: thumbnail,
        ),
        const SizedBox.square(dimension: 16),
        Flexible(
          flex: wide ? 0 : 1,
          child: SizedBox(width: double.infinity, child: description),
        ),
      ],
    );
  }

  Widget _thumbnail(BuildContext context, {required bool wide}) {
    // The whole picture opens the editor; the button only says so.
    return GestureDetector(
      onTap: onEdit,
      excludeFromSemantics: true,
      child: ClipRRect(
        borderRadius: BorderRadius.circular(10),
        child: Stack(
          fit: StackFit.expand,
          children: [
            ColoredBox(color: AppTheme.surface, child: picture),
            // Along the bottom: titles are mostly at the top.
            Positioned(
              left: 6,
              right: 6,
              bottom: 6,
              child: Row(
                mainAxisAlignment: MainAxisAlignment.spaceBetween,
                children: [
                  _editButton(AppLocalizations.of(context), wide: wide),
                  const SizedBox(width: 2),
                  Flexible(
                    child: FittedBox(fit: BoxFit.scaleDown, child: _duration()),
                  ),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _editButton(AppLocalizations l10n, {required bool wide}) {
    final label = editLabel ?? l10n.uploadThumbnailEdit;
    return Material(
      color: Colors.black.withValues(alpha: 0.6),
      shape: const StadiumBorder(),
      clipBehavior: Clip.antiAlias,
      child: InkWell(
        onTap: onEdit,
        child: Padding(
          padding: wide
              ? const EdgeInsets.symmetric(horizontal: 12, vertical: 7)
              : const EdgeInsets.all(5.5),
          child: Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              Icon(
                Icons.edit,
                size: 15,
                color: Colors.white,
                semanticLabel: wide ? null : label,
              ),
              if (wide) ...[
                const SizedBox(width: 6),
                Text(
                  label,
                  style: const TextStyle(
                    color: Colors.white,
                    fontSize: 13,
                    fontWeight: FontWeight.w600,
                    height: 1.2,
                  ),
                ),
              ],
            ],
          ),
        ),
      ),
    );
  }

  Widget _duration() {
    return DecoratedBox(
      decoration: BoxDecoration(
        color: Colors.black.withValues(alpha: 0.72),
        borderRadius: BorderRadius.circular(6),
      ),
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 2),
        child: Text(
          duration,
          style: const TextStyle(
            color: Colors.white,
            fontSize: 12,
            fontWeight: FontWeight.w700,
            height: 1.2,
          ),
        ),
      ),
    );
  }
}

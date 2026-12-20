import 'package:aveditor/services/share_catalog_service.dart';
import 'package:aveditor/theme/app_theme.dart';
import 'package:flutter/material.dart';

/// One share destination button (Instagram, Facebook, …) used by the video
/// and photo share pages.
class ShareTargetTile extends StatelessWidget {
  const ShareTargetTile({
    super.key,
    required this.label,
    required this.glyph,
    required this.onTap,
    this.subtitle,
    this.enabled = true,
  });

  final String label;
  final Widget glyph;
  final VoidCallback onTap;
  final String? subtitle;
  final bool enabled;

  @override
  Widget build(BuildContext context) {
    final subtitle = this.subtitle;
    final hasSubtitle = subtitle != null && subtitle.isNotEmpty;
    return Opacity(
      opacity: enabled ? 1 : 0.4,
      child: Material(
        color: AppTheme.surface,
        borderRadius: BorderRadius.circular(AppRadius.m),
        child: InkWell(
          onTap: enabled ? onTap : null,
          borderRadius: BorderRadius.circular(AppRadius.m),
          child: SizedBox(
            height: hasSubtitle ? 64 : 56,
            child: Padding(
              padding: const EdgeInsets.symmetric(horizontal: 12),
              child: Row(
                children: [
                  glyph,
                  const SizedBox(width: 10),
                  Expanded(
                    child: Column(
                      mainAxisAlignment: MainAxisAlignment.center,
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          label,
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: const TextStyle(
                            fontSize: 14,
                            fontWeight: FontWeight.w600,
                          ),
                        ),
                        if (hasSubtitle) ...[
                          const SizedBox(height: 2),
                          Text(
                            subtitle,
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: TextStyle(
                              fontSize: 11,
                              fontWeight: FontWeight.w500,
                              color: AppTheme.ink.withValues(alpha: 0.55),
                            ),
                          ),
                        ],
                      ],
                    ),
                  ),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }
}

/// App name when the server catalog has no label.
String shareTargetFallbackLabel(ShareTargetKind kind) {
  return switch (kind) {
    ShareTargetKind.youtube => 'YouTube',
    ShareTargetKind.instagram => 'Instagram',
    ShareTargetKind.facebook => 'Facebook',
    ShareTargetKind.tiktok => 'TikTok',
  };
}

/// App mark for a share destination.
Widget shareTargetGlyph(ShareTargetKind kind, {required double size}) {
  return switch (kind) {
    ShareTargetKind.youtube => Icon(
      Icons.smart_display,
      size: size,
      color: const Color(0xFFFF0033),
    ),
    ShareTargetKind.instagram => Icon(
      Icons.photo_camera,
      size: size,
      color: const Color(0xFFE1306C),
    ),
    ShareTargetKind.facebook => Icon(
      Icons.facebook,
      size: size,
      color: const Color(0xFF1877F2),
    ),
    ShareTargetKind.tiktok => Icon(
      Icons.music_note,
      size: size,
      color: const Color(0xFFF5F5F5),
    ),
  };
}

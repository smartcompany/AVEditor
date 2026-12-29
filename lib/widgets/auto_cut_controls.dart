import 'package:aveditor/l10n/app_localizations.dart';
import 'package:aveditor/l10n/l10n_extensions.dart';
import 'package:aveditor/models/auto_cut_theme.dart';
import 'package:aveditor/models/effect_access_tier.dart';
import 'package:aveditor/models/video_effect.dart';
import 'package:aveditor/services/auto_cut/auto_cut_service.dart';
import 'package:aveditor/theme/app_theme.dart';
import 'package:aveditor/utils/duration_format.dart';
import 'package:aveditor/widgets/access_badge.dart';
import 'package:aveditor/widgets/video_effect_paint.dart';
import 'package:flutter/material.dart';

/// What can be done with a finished cut. [onAgain]: same theme (or the AI
/// again), other scenes and music.
typedef AutoCutVideoActions = ({
  VoidCallback onTogglePlay,
  VoidCallback onAgain,
  VoidCallback onEdit,
  VoidCallback onExport,
});

/// Under the preview of a fresh auto cut: the themes to try on it, then on to
/// the timeline or straight to the export. Before there is a video, only the
/// themes work.
class AutoCutThemePanel extends StatelessWidget {
  const AutoCutThemePanel({
    super.key,
    required this.themes,
    required this.selectedId,
    required this.loadingId,
    required this.expected,
    required this.made,
    required this.pictures,
    required this.lookOf,
    required this.effectOf,
    required this.playing,
    required this.position,
    required this.duration,
    required this.onSelect,
    required this.aiRunning,
    required this.aiFree,
    required this.onAi,
    required this.video,
  });

  final List<AutoCutTheme> themes;

  /// Theme of the cut that is playing.
  final String? selectedId;

  /// Theme being made; the previous cut plays on meanwhile.
  final String? loadingId;

  /// How long the video gets, by theme id: about, before a theme was tried,
  /// and exactly, once its cut is [made].
  final Map<String, Duration> expected;
  final Map<String, Duration> made;

  /// The user's own footage to show each theme on, by theme id.
  final Map<String, ImageProvider> pictures;
  final VideoLook? Function(AutoCutTheme theme) lookOf;
  final VideoEffect? Function(AutoCutTheme theme) effectOf;

  final bool playing;
  final Duration position;
  final Duration duration;
  final ValueChanged<AutoCutTheme> onSelect;

  /// The AI is making its cut, also while another theme plays.
  final bool aiRunning;

  /// The next AI cut costs nothing.
  final bool aiFree;

  /// The AI tile: make its cut, or play the one it made.
  final VoidCallback onAi;

  /// Null while there is no video.
  final AutoCutVideoActions? video;

  String? _length(AppLocalizations l10n, String themeId) {
    if (made[themeId] case final exact?) {
      return l10n.autoCutSeconds((exact.inMilliseconds / 1000).round());
    }
    if (expected[themeId] case final about?) {
      return l10n.autoCutAboutSeconds((about.inMilliseconds / 1000).round());
    }
    return null;
  }

  Widget _themeTile(
    BuildContext context,
    AutoCutTheme theme, {
    required String? length,
    required VoidCallback onTap,
  }) {
    final effect = effectOf(theme);
    final tier = effect?.accessTier ?? EffectAccessTier.free;
    return _Tile(
      id: theme.id,
      title: theme.title(Localizations.localeOf(context).languageCode),
      scene: _ThemeScene(
        theme: theme,
        picture: pictures[theme.id],
        look: lookOf(theme),
        effect: effect,
      ),
      selected: theme.id == (loadingId ?? selectedId),
      loading: theme.id == loadingId,
      editable: video != null,
      tried: made.containsKey(theme.id),
      length: length,
      badge: tier.isPaid ? AccessBadge(tier) : null,
      badgeLabel: tier.isPaid ? tier.badgeLabel : null,
      onTap: onTap,
    );
  }

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    // What plays is not what was just picked: wait before going on with it.
    final waiting = loadingId != null;
    final video = this.video;
    // The one that plays: tapped again, on to its timeline.
    VoidCallback? editOf(String id) =>
        !waiting && id == selectedId ? video?.onEdit : null;
    return ColoredBox(
      color: AppTheme.background,
      child: SafeArea(
        top: false,
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            LinearProgressIndicator(
              minHeight: 3,
              value: duration > Duration.zero
                  ? (position.inMicroseconds / duration.inMicroseconds).clamp(
                      0.0,
                      1.0,
                    )
                  : 0,
              backgroundColor: Colors.white24,
            ),
            Padding(
              padding: const EdgeInsets.symmetric(horizontal: 4),
              child: Row(
                children: [
                  IconButton(
                    key: const Key('auto-cut-play'),
                    onPressed: video?.onTogglePlay,
                    icon: Icon(
                      playing ? Icons.pause_rounded : Icons.play_arrow_rounded,
                      size: 28,
                    ),
                    color: AppTheme.ink,
                    tooltip: playing ? l10n.autoCutPause : l10n.autoCutPlay,
                  ),
                  Expanded(
                    child: Text(
                      video == null
                          ? l10n.autoCutThemeTitle
                          : loadingId == AutoCut.aiId
                          ? l10n.autoCutAiMaking
                          : waiting
                          ? l10n.autoCutMaking
                          : '${formatDuration(position)} / '
                                '${formatDuration(duration)}',
                      key: const Key('auto-cut-clock'),
                      style: AppType.caption.copyWith(
                        fontFeatures: const [FontFeature.tabularFigures()],
                      ),
                      maxLines: 2,
                      overflow: TextOverflow.ellipsis,
                    ),
                  ),
                  TextButton.icon(
                    key: const Key('auto-cut-again'),
                    onPressed: waiting ? null : video?.onAgain,
                    icon: const Icon(Icons.refresh_rounded, size: 18),
                    label: Text(l10n.autoCutAgain),
                  ),
                ],
              ),
            ),
            SingleChildScrollView(
              scrollDirection: Axis.horizontal,
              padding: const EdgeInsets.symmetric(horizontal: AppSpace.m),
              child: Row(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  _Tile(
                    id: AutoCut.aiId,
                    title: l10n.autoCutAi,
                    scene: const _AiScene(),
                    selected: AutoCut.aiId == (loadingId ?? selectedId),
                    loading: aiRunning,
                    editable: video != null,
                    tried: made.containsKey(AutoCut.aiId),
                    length: _length(l10n, AutoCut.aiId),
                    badge: aiFree && !made.containsKey(AutoCut.aiId)
                        ? _Pill(l10n.autoCutAiFree)
                        : null,
                    badgeLabel: aiFree ? l10n.autoCutAiFree : null,
                    onTap: editOf(AutoCut.aiId) ?? onAi,
                  ),
                  for (final theme in themes)
                    _themeTile(
                      context,
                      theme,
                      length: _length(l10n, theme.id),
                      onTap: editOf(theme.id) ?? () => onSelect(theme),
                    ),
                ],
              ),
            ),
            Padding(
              padding: const EdgeInsets.all(AppSpace.l),
              child: Row(
                children: [
                  Expanded(
                    child: OutlinedButton(
                      key: const Key('auto-cut-edit'),
                      onPressed: waiting ? null : video?.onEdit,
                      child: Text(l10n.autoCutEdit, maxLines: 1),
                    ),
                  ),
                  const SizedBox(width: AppSpace.m),
                  Expanded(
                    child: FilledButton(
                      key: const Key('auto-cut-export'),
                      onPressed: waiting ? null : video?.onExport,
                      child: Text(l10n.export, maxLines: 1),
                    ),
                  ),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _Tile extends StatelessWidget {
  const _Tile({
    required this.id,
    required this.title,
    required this.scene,
    required this.selected,
    required this.loading,
    required this.editable,
    required this.tried,
    required this.length,
    required this.badge,
    required this.badgeLabel,
    required this.onTap,
  });

  final String id;
  final String? title;

  /// Fills the tile.
  final Widget scene;
  final bool selected;
  final bool loading;

  /// There is a video to edit once this one is selected.
  final bool editable;
  final bool tried;
  final String? length;

  /// In the corner, and how it is read out.
  final Widget? badge;
  final String? badgeLabel;
  final VoidCallback onTap;

  static const _width = 72.0;
  static const _height = 96.0;

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    final editable = this.editable && selected && !loading;
    return Semantics(
      button: true,
      selected: selected,
      label: [
        ?title,
        ?badgeLabel,
        ?length,
        if (editable) l10n.editorToolEdit,
      ].join(', '),
      excludeSemantics: true,
      onTap: onTap,
      child: GestureDetector(
        key: Key('auto-cut-theme-$id'),
        behavior: HitTestBehavior.opaque,
        onTap: onTap,
        child: SizedBox(
          width: _width + AppSpace.l,
          child: Column(
            children: [
              Container(
                width: _width + 8,
                height: _height + 8,
                padding: const EdgeInsets.all(2),
                decoration: BoxDecoration(
                  borderRadius: BorderRadius.circular(AppRadius.l),
                  border: Border.all(
                    color: selected ? AppTheme.ink : Colors.transparent,
                    width: 2,
                  ),
                ),
                child: ClipRRect(
                  borderRadius: BorderRadius.circular(AppRadius.m),
                  child: Stack(
                    fit: StackFit.expand,
                    children: [
                      scene,
                      if (loading)
                        const ColoredBox(
                          color: Colors.black45,
                          child: Center(
                            child: SizedBox.square(
                              dimension: 26,
                              child: CircularProgressIndicator(
                                strokeWidth: 3,
                                color: Colors.white,
                              ),
                            ),
                          ),
                        )
                      else if (editable)
                        _EditCover(label: l10n.editorToolEdit)
                      else if (tried)
                        const Positioned(
                          top: 4,
                          right: 4,
                          child: Icon(
                            Icons.check_circle_rounded,
                            key: Key('auto-cut-tried'),
                            size: 18,
                            color: Colors.white,
                            shadows: [Shadow(blurRadius: 4)],
                          ),
                        ),
                      if (badge case final badge?)
                        Positioned(left: 4, top: 4, child: badge),
                      if (length case final length?)
                        Positioned(right: 4, bottom: 4, child: _Pill(length)),
                    ],
                  ),
                ),
              ),
              const SizedBox(height: AppSpace.xs),
              if (title case final title?)
                Text(
                  title,
                  style: AppType.caption.copyWith(
                    color: selected ? AppTheme.ink : AppTheme.muted,
                  ),
                  maxLines: 2,
                  textAlign: TextAlign.center,
                  overflow: TextOverflow.ellipsis,
                ),
            ],
          ),
        ),
      ),
    );
  }
}

/// The user's picture in the theme's colours and under its effect; the theme's
/// own sign while there is no picture.
class _ThemeScene extends StatelessWidget {
  const _ThemeScene({
    required this.theme,
    required this.picture,
    required this.look,
    required this.effect,
  });

  final AutoCutTheme theme;
  final ImageProvider? picture;
  final VideoLook? look;
  final VideoEffect? effect;

  @override
  Widget build(BuildContext context) => Stack(
    fit: StackFit.expand,
    children: [
      _picture(),
      if (effect case final effect?) VideoEffectThumbnail(effect),
    ],
  );

  Widget _picture() {
    final sign = DecoratedBox(
      decoration: BoxDecoration(
        gradient: LinearGradient(
          begin: Alignment.topLeft,
          end: Alignment.bottomRight,
          colors: theme.colors,
        ),
      ),
      child: Center(
        child: Text(
          theme.emoji,
          // Without it iOS draws ✈️ as a plain black sign.
          style: const TextStyle(
            fontSize: 30,
            fontFamilyFallback: ['Apple Color Emoji'],
          ),
          textScaler: TextScaler.noScaling,
        ),
      ),
    );
    final picture = this.picture;
    if (picture == null) return sign;
    final image = Image(
      image: picture,
      fit: BoxFit.cover,
      gaplessPlayback: true,
      errorBuilder: (_, _, _) => sign,
    );
    final look = this.look;
    if (look == null) return image;
    return ColorFiltered(
      colorFilter: ColorFilter.matrix(look.matrix),
      child: image,
    );
  }
}

class _AiScene extends StatelessWidget {
  const _AiScene();

  @override
  Widget build(BuildContext context) => const DecoratedBox(
    decoration: BoxDecoration(
      gradient: LinearGradient(
        begin: Alignment.topLeft,
        end: Alignment.bottomRight,
        colors: [Color(0xFF7C5CFF), Color(0xFFFF5C9E)],
      ),
    ),
    child: Center(
      child: Icon(Icons.auto_awesome_rounded, size: 32, color: Colors.white),
    ),
  );
}

class _EditCover extends StatelessWidget {
  const _EditCover({required this.label});

  final String label;

  @override
  Widget build(BuildContext context) => ColoredBox(
    color: Colors.black45,
    child: Column(
      mainAxisAlignment: MainAxisAlignment.center,
      children: [
        const Icon(Icons.edit_rounded, size: 22, color: Colors.white),
        const SizedBox(height: 2),
        Text(
          label,
          style: const TextStyle(
            fontSize: 12,
            fontWeight: FontWeight.w600,
            color: Colors.white,
          ),
          textScaler: TextScaler.noScaling,
        ),
      ],
    ),
  );
}

class _Pill extends StatelessWidget {
  const _Pill(this.text);

  final String text;

  @override
  Widget build(BuildContext context) => Container(
    padding: const EdgeInsets.symmetric(horizontal: 5, vertical: 1),
    decoration: BoxDecoration(
      color: Colors.black54,
      borderRadius: BorderRadius.circular(AppRadius.pill),
    ),
    child: Text(
      text,
      style: const TextStyle(
        fontSize: 10.5,
        fontWeight: FontWeight.w600,
        color: Colors.white,
      ),
      textScaler: TextScaler.noScaling,
    ),
  );
}

/// Over the picture while themes or effects are tried: a play mark when it
/// stands still and, unless a clock is shown elsewhere, how far it has played.
/// Taps go through to the preview.
class AutoCutPlaybackMark extends StatelessWidget {
  const AutoCutPlaybackMark({
    super.key,
    required this.playing,
    required this.progress,
  });

  final bool playing;

  /// 0–1; null shows no line.
  final double? progress;

  @override
  Widget build(BuildContext context) {
    return IgnorePointer(
      child: Stack(
        children: [
          if (!playing)
            const Center(
              child: Icon(
                Icons.play_circle_fill_rounded,
                size: 64,
                color: Colors.white70,
              ),
            ),
          if (progress case final progress?)
            Align(
              alignment: Alignment.bottomCenter,
              child: LinearProgressIndicator(
                minHeight: 3,
                value: progress,
                backgroundColor: Colors.white24,
              ),
            ),
        ],
      ),
    );
  }
}

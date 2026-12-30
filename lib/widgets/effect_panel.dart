import 'package:aveditor/l10n/l10n_extensions.dart';
import 'package:aveditor/models/effect_access_tier.dart';
import 'package:aveditor/models/video_effect.dart';
import 'package:aveditor/theme/app_theme.dart';
import 'package:aveditor/widgets/access_badge.dart';
import 'package:aveditor/widgets/video_effect_paint.dart';
import 'package:flutter/material.dart';

/// Under the video: moving effects and colour looks to put on it. A tap shows
/// it on the video right away.
class EffectPanel extends StatefulWidget {
  const EffectPanel({
    super.key,
    required this.effects,
    required this.looks,
    required this.effectId,
    required this.lookId,
    required this.onEffect,
    required this.onLook,
    required this.onClose,
  });

  final List<VideoEffect> effects;
  final List<VideoLook> looks;

  /// What the video has now; null = none.
  final String? effectId;
  final String? lookId;

  /// Null takes it off.
  final ValueChanged<VideoEffect?> onEffect;
  final ValueChanged<VideoLook?> onLook;
  final VoidCallback onClose;

  @override
  State<EffectPanel> createState() => _EffectPanelState();
}

class _EffectPanelState extends State<EffectPanel>
    with SingleTickerProviderStateMixin {
  late final _tabs = TabController(length: 2, vsync: this);

  @override
  void dispose() {
    _tabs.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    final language = Localizations.localeOf(context).languageCode;
    return ColoredBox(
      color: AppTheme.background,
      child: SafeArea(
        top: false,
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Row(
              children: [
                Expanded(
                  child: TabBar(
                    controller: _tabs,
                    isScrollable: true,
                    tabAlignment: TabAlignment.start,
                    dividerColor: Colors.transparent,
                    tabs: [
                      Tab(text: l10n.editorToolEffect),
                      Tab(text: l10n.effectTabLooks),
                    ],
                  ),
                ),
                IconButton(
                  key: const Key('effect-panel-close'),
                  onPressed: widget.onClose,
                  icon: const Icon(Icons.close),
                  color: AppTheme.ink,
                  tooltip: MaterialLocalizations.of(context).closeButtonTooltip,
                ),
              ],
            ),
            SizedBox(
              // Two lines of names, which grow with the phone's text size.
              height: 94 + MediaQuery.textScalerOf(context).scale(34),
              child: TabBarView(
                controller: _tabs,
                children: [
                  _strip([
                    _Tile(
                      key: const Key('effect-none'),
                      label: l10n.effectNone,
                      selected: widget.effectId == null,
                      onTap: () => widget.onEffect(null),
                      child: const _NonePicture(),
                    ),
                    for (final effect in widget.effects)
                      _Tile(
                        key: Key('effect-${effect.id}'),
                        label: effect.title(language) ?? '',
                        tier: effect.accessTier,
                        selected: effect.id == widget.effectId,
                        onTap: () => widget.onEffect(effect),
                        child: _EffectPicture(effect),
                      ),
                  ]),
                  _strip([
                    _Tile(
                      key: const Key('look-none'),
                      label: l10n.effectNone,
                      selected: widget.lookId == null,
                      onTap: () => widget.onLook(null),
                      child: const _LookPicture(null),
                    ),
                    for (final look in widget.looks)
                      _Tile(
                        key: Key('look-${look.id}'),
                        label: look.title(language) ?? '',
                        tier: look.accessTier,
                        selected: look.id == widget.lookId,
                        onTap: () => widget.onLook(look),
                        child: _LookPicture(look),
                      ),
                  ]),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _strip(List<Widget> tiles) => SingleChildScrollView(
    scrollDirection: Axis.horizontal,
    padding: const EdgeInsets.fromLTRB(AppSpace.m, AppSpace.m, AppSpace.m, 0),
    child: Row(crossAxisAlignment: CrossAxisAlignment.start, children: tiles),
  );
}

class _Tile extends StatelessWidget {
  const _Tile({
    super.key,
    required this.label,
    required this.selected,
    required this.onTap,
    required this.child,
    this.tier = EffectAccessTier.free,
  });

  final String label;
  final EffectAccessTier tier;
  final bool selected;
  final VoidCallback onTap;
  final Widget child;

  static const _size = 64.0;

  @override
  Widget build(BuildContext context) => Semantics(
    button: true,
    selected: selected,
    label: tier.isPaid ? '$label, ${tier.badgeLabel}' : label,
    excludeSemantics: true,
    onTap: onTap,
    child: GestureDetector(
      behavior: HitTestBehavior.opaque,
      onTap: onTap,
      child: SizedBox(
        width: _size + AppSpace.l,
        child: Column(
          children: [
            Container(
              width: _size + 8,
              height: _size + 8,
              padding: const EdgeInsets.all(2),
              decoration: BoxDecoration(
                borderRadius: BorderRadius.circular(AppRadius.l),
                border: Border.all(
                  color: selected ? AppTheme.accent : Colors.transparent,
                  width: 2,
                ),
              ),
              child: ClipRRect(
                borderRadius: BorderRadius.circular(AppRadius.m),
                child: Stack(
                  fit: StackFit.expand,
                  children: [
                    child,
                    if (tier.isPaid)
                      Positioned(left: 4, top: 4, child: AccessBadge(tier)),
                  ],
                ),
              ),
            ),
            const SizedBox(height: AppSpace.xs),
            Text(
              label,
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

class _NonePicture extends StatelessWidget {
  const _NonePicture();

  @override
  Widget build(BuildContext context) => const ColoredBox(
    color: AppTheme.surfaceElevated,
    child: Center(child: Icon(Icons.block_rounded, color: AppTheme.muted)),
  );
}

class _EffectPicture extends StatelessWidget {
  const _EffectPicture(this.effect);

  final VideoEffect effect;

  @override
  Widget build(BuildContext context) => DecoratedBox(
    decoration: BoxDecoration(
      gradient: LinearGradient(
        begin: Alignment.topLeft,
        end: Alignment.bottomRight,
        colors: effect.colors,
      ),
    ),
    child: VideoEffectThumbnail(effect),
  );
}

/// A little sky, skin and leaf to judge a look by.
class _LookPicture extends StatelessWidget {
  const _LookPicture(this.look);

  final VideoLook? look;

  static const _picture = DecoratedBox(
    decoration: BoxDecoration(
      gradient: LinearGradient(
        begin: Alignment.topCenter,
        end: Alignment.bottomCenter,
        colors: [
          Color(0xFF5B9BD5),
          Color(0xFFBFD9EA),
          Color(0xFFE8B592),
          Color(0xFF6E9B57),
          Color(0xFF26331F),
        ],
      ),
    ),
    child: SizedBox.expand(),
  );

  @override
  Widget build(BuildContext context) {
    final look = this.look;
    if (look == null) return _picture;
    return ColorFiltered(
      colorFilter: ColorFilter.matrix(look.matrix),
      child: _picture,
    );
  }
}

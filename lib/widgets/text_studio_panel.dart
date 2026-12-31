import 'dart:async';

import 'package:aveditor/utils/text_fx_eval.dart';
import 'package:aveditor/models/text_fx.dart';
import 'package:aveditor/l10n/app_localizations.dart';
import 'package:aveditor/l10n/l10n_extensions.dart';
import 'package:aveditor/models/text_composition.dart';
import 'package:aveditor/models/text_entrance_animation.dart';
import 'package:aveditor/models/text_overlay.dart';
import 'package:aveditor/models/text_overlay_style.dart';
import 'package:aveditor/models/text_style_template.dart';
import 'package:aveditor/models/text_template_pack.dart';
import 'package:aveditor/services/text_template_pack_service.dart';
import 'package:aveditor/theme/app_theme.dart';
import 'package:aveditor/widgets/editor_dock_chrome.dart';
import 'package:aveditor/widgets/overlay_fonts.dart';
import 'package:aveditor/widgets/overlay_text_layout.dart';
import 'package:aveditor/widgets/text_entrance.dart';
import 'package:aveditor/utils/logged_snackbar.dart';
import 'package:aveditor/utils/pack_text_seed.dart';
import 'package:aveditor/widgets/text_template_pack_browser.dart';
import 'package:aveditor/widgets/studio_grid_delegate.dart';
import 'package:flutter/material.dart';

enum TextStudioTab { templates, textTemplates }

/// CapCut-style docked text studio: Text effects + text templates.
/// Dock height is owned by the editor; close with the header X ([onConfirm]).
class TextStudioPanel extends StatefulWidget {
  const TextStudioPanel({
    super.key,
    required this.overlay,
    required this.onChanged,
    this.onPackPicked,
    this.onConfirm,
    this.textTabKey,
    this.textTemplatesTabKey,
    this.tabs = TextStudioTab.values,
    this.chrome = true,
    this.belowTabs,
  });

  /// Tabs + close control.
  static const headerHeight = 48.0;
  static const _belowTabsHeight = 40.0;

  final TextOverlay overlay;
  final ValueChanged<TextOverlay> onChanged;

  /// A pack tile was tapped and applied — also when it was already the look,
  /// so the host can replay its motion. Gets the overlay id.
  final ValueChanged<String>? onPackPicked;

  /// Header X. Null hides it (the host sheet has its own).
  final VoidCallback? onConfirm;

  /// Coach-mark targets for the Text / Text Template tab labels.
  final GlobalKey? textTabKey;
  final GlobalKey? textTemplatesTabKey;

  /// Tabs to offer (all by default).
  final List<TextStudioTab> tabs;

  /// Draws the dock's own rounded panel background. Off when the panel is
  /// placed inside a sheet that already has one (caption style picker).
  final bool chrome;

  /// A setting for every tab, on its own row under the tabs. Next to them it
  /// would cover their names on a phone.
  final Widget? belowTabs;

  @override
  State<TextStudioPanel> createState() => TextStudioPanelState();
}

class TextStudioPanelState extends State<TextStudioPanel> {
  late TextStudioTab _tab;

  final _packService = TextTemplatePackService.instance;
  final _tabBarKey = GlobalKey();

  /// Used by editor coach marks to spotlight the matching tab body.
  void selectTab(TextStudioTab tab) {
    if (!mounted || _tab == tab) return;
    setState(() => _tab = tab);
  }

  /// True once bundled/cache is ready to paint (before silent version check).
  var _cacheVisible = false;

  static TextStudioTab tabForOverlay(TextOverlay overlay) {
    final pack = TextTemplatePackService.instance.itemById(overlay.packItemId);
    if (pack != null && pack.kind == 'template') {
      return TextStudioTab.textTemplates;
    }
    return TextStudioTab.templates;
  }

  @override
  void initState() {
    super.initState();
    _tab = _allowed(tabForOverlay(widget.overlay));
    _packService.addListener(_onPackService);
    // Cache first → silent version check → loading bar only if replacing.
    unawaited(_syncCatalogOnOpen());
  }

  Future<void> _syncCatalogOnOpen() async {
    await _packService.ensureInitialized();
    if (!mounted) return;
    // Never reset [_tab] here — catalog reload must not undo the user's tab.
    setState(() => _cacheVisible = _packService.hasItems);
    _prefetchPackFonts();
    await _packService.syncOnPanelOpen();
    if (!mounted) return;
    setState(() => _cacheVisible = _packService.hasItems);
    _prefetchPackFonts();
  }

  @override
  void didUpdateWidget(covariant TextStudioPanel oldWidget) {
    super.didUpdateWidget(oldWidget);
    // Only follow overlay when the selection changes — not on pack apply /
    // catalog refresh, which would yank the tab out from under the user.
    if (oldWidget.overlay.id != widget.overlay.id) {
      final next = _allowed(tabForOverlay(widget.overlay));
      if (next != _tab) _tab = next;
    }
  }

  TextStudioTab _allowed(TextStudioTab tab) =>
      widget.tabs.contains(tab) ? tab : widget.tabs.first;

  void _prefetchPackFonts() {
    for (final item in _packService.catalog.allItems) {
      final fontId = item.style.preferredFontId;
      if (fontId == null) continue;
      unawaited(
        OverlayFonts.ensureLoaded(fontId).then((_) {
          if (mounted) setState(() {});
        }),
      );
    }
  }

  @override
  void dispose() {
    _packService.removeListener(_onPackService);
    super.dispose();
  }

  void _onPackService() {
    if (mounted) {
      setState(() {});
      _prefetchPackFonts();
    }
  }

  void _emitOverlay(TextOverlay next) {
    widget.onChanged(
      fitOverlayBoxToText(next, emptyPlaceholder: context.l10n.textOverlayHint),
    );
  }

  void _selectDefaultLook() {
    // Warm Noto Sans KR so DM Sans Hangul fallbacks resolve on first paint.
    unawaited(
      OverlayFonts.ensureLoaded(OverlayFonts.defaultId).then((_) {
        if (mounted) setState(() {});
      }),
    );
    // Intrinsic default look — never keep pack font/color from the last tile.
    _emitOverlay(
      widget.overlay.copyWith(
        packItemId: null,
        templateId: null,
        style: TextOverlayStyle.plain,
        fontFamily: null,
        color: Colors.white,
        colorPicked: false,
        // Clear pack-driven entrance; static basic text has none.
        animationId: null,
        animationDurationMs: null,
      ),
    );
  }

  /// Catalog swatch color for a pack tile — independent of the live overlay.
  static Color _catalogPreviewAccent(TextStyleTemplate style) =>
      style.defaultAccent ?? Colors.white;

  /// [overlay] in [item]'s own look, as its tile shows it: nothing from the
  /// previous template or the user's edits on it carries over. The color tray
  /// and the A button restyle it from there.
  @visibleForTesting
  static TextOverlay withPackLook(
    TextOverlay overlay,
    TextTemplatePackItem item,
  ) => overlay.copyWith(
    packItemId: item.id,
    templateId: null,
    style: TextOverlayStyle.plain,
    fontFamily: item.style.preferredFontId,
    color: _catalogPreviewAccent(item.style),
    colorPicked: false,
    // Clear override so pack animation (templates) can apply;
    // static effects ship with no animation.
    animationId: null,
    animationDurationMs: null,
  );

  Future<void> _selectPack(TextTemplatePackItem item) async {
    // Tapping the applied tile again only replays its motion: the user's
    // font / color / A-button look over the template stay.
    if (item.id == widget.overlay.packItemId) {
      widget.onPackPicked?.call(widget.overlay.id);
      return;
    }
    if (!_packService.isInstalled(item)) {
      try {
        await _packService.install(item);
      } catch (e, st) {
        if (!mounted) return;
        showLoggedSnackBar(
          context,
          'Download failed',
          error: e,
          stackTrace: st,
        );
        return;
      }
    }
    if (!mounted) return;
    final current = widget.overlay;
    var nextEnd = current.end;
    if (item.animation.isContinuous) {
      final spanMs = item.animation.durationMs.clamp(1000, 30000);
      nextEnd = current.start + Duration(milliseconds: spanMs);
      if (nextEnd <= current.start) {
        nextEnd = current.start + const Duration(seconds: 18);
      }
    }
    // Templates seed their sample words only where the user wrote nothing;
    // effects keep the text as typed. Rules: seededPackText.
    final seededText = seededPackText(
      item: item,
      current: current.text,
      previous: _packService.itemById(current.packItemId),
      placeholders: [
        kEmptyOverlayLayoutSample,
        context.l10n.textOverlayHint,
        context.l10n.addText,
      ],
    );
    _emitOverlay(
      withPackLook(
        current,
        item,
      ).copyWith(end: nextEnd, text: seededText ?? current.text),
    );
    widget.onPackPicked?.call(widget.overlay.id);
    // The tap shows at once; the pack's face may still have to be downloaded,
    // and a box measured without it comes out in the wrong size.
    await ensureOverlayFonts(withPackLook(current, item));
    if (!mounted) return;
    final shown = widget.overlay;
    if (shown.id == current.id && shown.packItemId == item.id) {
      _emitOverlay(shown);
    }
  }

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;

    final body = LayoutBuilder(
      builder: (context, constraints) {
        final maxH = constraints.maxHeight;
        if (!maxH.isFinite || maxH < 1) {
          return const SizedBox.shrink();
        }

        final header = KeyedSubtree(key: _tabBarKey, child: _buildHeader(l10n));

        // Dock can be dragged under the preferred header height; clip instead
        // of asserting (IconButton / tab bar want ~48px).
        if (maxH < TextStudioPanel.headerHeight) {
          return ClipRect(
            child: Align(
              alignment: Alignment.topCenter,
              heightFactor: maxH / TextStudioPanel.headerHeight,
              child: SizedBox(
                height: TextStudioPanel.headerHeight,
                width: constraints.maxWidth,
                child: header,
              ),
            ),
          );
        }

        final applyingUpdate = _packService.isSyncing;
        final showCache = _cacheVisible && _packService.hasItems;
        return Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            SizedBox(height: TextStudioPanel.headerHeight, child: header),
            // Dragged down to little more than the tabs: no room for it.
            if (widget.belowTabs case final below?
                when maxH >=
                    TextStudioPanel.headerHeight +
                        TextStudioPanel._belowTabsHeight)
              Container(
                height: TextStudioPanel._belowTabsHeight,
                alignment: Alignment.centerLeft,
                padding: const EdgeInsets.symmetric(horizontal: 12),
                child: FittedBox(fit: BoxFit.scaleDown, child: below),
              ),
            if (applyingUpdate) EditorDockChrome.progressBar(),
            Expanded(
              child: !showCache || applyingUpdate
                  ? EditorDockChrome.loadingSpinner()
                  : _buildTabBody(l10n),
            ),
          ],
        );
      },
    );
    return widget.chrome
        ? EditorDockChrome.shell(child: body)
        : Material(type: MaterialType.transparency, child: body);
  }

  Widget _buildHeader(AppLocalizations l10n) {
    return Row(
      children: [
        Expanded(child: _buildTabBar(l10n)),
        if (widget.onConfirm case final onConfirm?)
          EditorDockChrome.closeButton(
            onPressed: onConfirm,
            tooltip: MaterialLocalizations.of(context).closeButtonTooltip,
          ),
        const SizedBox(width: 4),
      ],
    );
  }

  Widget _buildTabBar(AppLocalizations l10n) {
    final labeled = <(TextStudioTab, String)>[
      if (widget.tabs.contains(TextStudioTab.templates))
        (TextStudioTab.templates, l10n.textStudioTabTemplates),
      if (widget.tabs.contains(TextStudioTab.textTemplates))
        (TextStudioTab.textTemplates, l10n.textStudioTabTextTemplates),
    ];

    return ListView.separated(
      scrollDirection: Axis.horizontal,
      padding: const EdgeInsets.only(left: 12),
      itemCount: labeled.length,
      separatorBuilder: (_, _) => const SizedBox(width: 4),
      itemBuilder: (context, index) {
        final (tab, label) = labeled[index];
        final key = switch (tab) {
          TextStudioTab.templates => widget.textTabKey,
          TextStudioTab.textTemplates => widget.textTemplatesTabKey,
        };
        return KeyedSubtree(
          key: key,
          child: EditorDockTabLabel(
            label: label,
            selected: _tab == tab,
            onTap: () => setState(() => _tab = tab),
          ),
        );
      },
    );
  }

  Widget _buildTabBody(AppLocalizations l10n) {
    switch (_tab) {
      case TextStudioTab.templates:
        return _buildPackGrid(l10n, kind: 'effect', includeDefault: true);
      case TextStudioTab.textTemplates:
        return _buildPackGrid(l10n, kind: 'template', animated: true);
    }
  }

  Widget _buildPackGrid(
    AppLocalizations l10n, {
    required String kind,
    bool animated = false,
    bool includeDefault = false,
  }) {
    // Category id matches the dashboard split; kind is coerced on parse.
    final wantTemplates = kind == 'template';
    final packItems = <TextTemplatePackItem>[
      for (final category in _packService.catalog.categories)
        if (wantTemplates == (category.id == 'templates')) ...category.items,
    ];
    final defaultOffset = includeDefault ? 1 : 0;
    final defaultTileText = kind == 'template'
        ? TextTemplatePackItem.defaultTemplateSampleText
        : TextTemplatePackItem.defaultEffectSampleText;

    if (packItems.isEmpty && !includeDefault) {
      final err = _packService.lastError;
      return Center(
        child: Padding(
          padding: const EdgeInsets.all(24),
          child: Text(
            err == null || err.isEmpty
                ? 'No catalog items'
                : 'Catalog unavailable\n$err',
            textAlign: TextAlign.center,
            style: TextStyle(color: AppTheme.muted, fontSize: 13),
          ),
        ),
      );
    }

    return GridView.builder(
      padding: const EdgeInsets.fromLTRB(12, 10, 12, 16),
      gridDelegate: const StudioGridDelegate(
        mainAxisSpacing: 10,
        crossAxisSpacing: 10,
        childAspectRatio: 0.85,
      ),
      itemCount: packItems.length + defaultOffset,
      itemBuilder: (context, index) {
        if (includeDefault && index == 0) {
          final selected = widget.overlay.packItemId == null;
          return EditorDockTile(
            selected: selected,
            label: l10n.textStudioDefault,
            onTap: _selectDefaultLook,
            child: OverlayTextDisplay(
              text: defaultTileText,
              // Fixed catalog look — do not bind to the live overlay color/font
              // or every tile jumps when another pack is selected.
              color: AppTheme.ink,
              fontSize: 22,
              maxWidth: 64,
              template: templateForBasicStyle(TextOverlayStyle.plain),
            ),
          );
        }
        final pack = packItems[index - defaultOffset];
        final selected = widget.overlay.packItemId == pack.id;
        final downloading = _packService.isDownloading(pack.id);
        final installed = _packService.isInstalled(pack);
        final tileText = pack.tilePreviewText;
        return EditorDockTile(
          selected: selected,
          label: pack.title,
          badge: pack.accessTier.isPaid
              ? Text(
                  pack.accessTier.badgeLabel,
                  style: TextStyle(
                    fontSize: 9,
                    fontWeight: FontWeight.w700,
                    color: AppTheme.muted,
                  ),
                )
              : downloading
              ? const SizedBox(
                  width: 12,
                  height: 12,
                  child: CircularProgressIndicator(
                    strokeWidth: 1.5,
                    color: AppTheme.accent,
                  ),
                )
              : !installed
              ? Icon(
                  Icons.download_rounded,
                  size: 12,
                  color: AppTheme.muted.withValues(alpha: 0.85),
                )
              : null,
          onTap: downloading ? null : () => _selectPack(pack),
          child: Stack(
            alignment: Alignment.center,
            clipBehavior: Clip.none,
            children: [
              if (pack.hasLottie && installed)
                PackLottieDecoration(
                  packItemId: pack.id,
                  width: 70,
                  height: 44,
                ),
              RepaintBoundary(
                child: _PackAaPreview(
                  text: tileText,
                  color: _catalogPreviewAccent(pack.style),
                  fontFamily: pack.style.preferredFontId,
                  template: pack.style,
                  composition: pack.composition,
                  animation: pack.animation,
                  fx: pack.fx,
                  loopAnimation: animated,
                ),
              ),
            ],
          ),
        );
      },
    );
  }
}

class _PackAaPreview extends StatefulWidget {
  const _PackAaPreview({
    required this.text,
    required this.color,
    required this.template,
    this.fontFamily,
    this.composition,
    this.animation = TextEntranceAnimation.none,
    this.fx,
    this.loopAnimation = false,
  });

  final String text;
  final Color color;
  final TextStyleTemplate template;
  final String? fontFamily;
  final TextComposition? composition;
  final TextEntranceAnimation animation;

  /// Text FX: the tile loops intro → rest → outro; idle tiles show the rest.
  final TextFx? fx;
  final bool loopAnimation;

  @override
  State<_PackAaPreview> createState() => _PackAaPreviewState();
}

class _PackAaPreviewState extends State<_PackAaPreview>
    with SingleTickerProviderStateMixin {
  var _fontReady = false;
  late final AnimationController _loop;

  /// Where [_loop] is, in pictures of [_perSecond]. Every tile in view moves: drawn
  /// at the full rate of the screen they would slow the video above them.
  final _step = ValueNotifier(0);

  /// Half of what a 60 Hz screen shows, so that each stays equally long.
  static const _perSecond = 30;

  /// The words stay long enough to be read between two rounds.
  static const _holdMs = 1400;

  /// Star Crawl / Credits are ~16–18s on the canvas; compress for the tile.
  static const _continuousTileMs = 4200;

  @override
  void initState() {
    super.initState();
    _loop = AnimationController(vsync: this)..addListener(_onTick);
    _loadFont();
    _syncLoop();
  }

  @override
  void didUpdateWidget(covariant _PackAaPreview oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.fontFamily != widget.fontFamily) {
      _fontReady = false;
      _loadFont();
    }
    if (oldWidget.loopAnimation != widget.loopAnimation ||
        !identical(oldWidget.fx, widget.fx) ||
        oldWidget.animation.id != widget.animation.id ||
        oldWidget.animation.durationMs != widget.animation.durationMs) {
      _syncLoop();
    }
  }

  void _onTick() => _step.value = _loop.value * _loopMs * _perSecond ~/ 1000;

  double get _position =>
      (_step.value * 1000 / _perSecond / _loopMs).clamp(0.0, 1.0);

  @override
  void dispose() {
    _loop.dispose();
    _step.dispose();
    super.dispose();
  }

  Future<void> _loadFont() async {
    final id = widget.fontFamily;
    if (id == null || id.isEmpty) {
      if (mounted) setState(() => _fontReady = true);
      return;
    }
    await OverlayFonts.ensureLoaded(id);
    if (mounted) setState(() => _fontReady = true);
  }

  /// Text FX tile: intro, a short rest, outro, then a beat of empty tile.
  int get _fxSpanMs {
    final fx = widget.fx!;
    return textFxMotionMs(fx, widget.text) + _holdMs + 300;
  }

  static const _fxGapMs = 400;

  int get _loopMs {
    if (widget.fx != null) return _fxSpanMs + _fxGapMs;
    final anim = widget.animation;
    if (anim.isContinuous) return _continuousTileMs;
    return anim.durationMs.clamp(100, 10000) + _holdMs;
  }

  /// Full crawl factors throw text far outside a ~70px tile; shrink for preview.
  TextEntranceAnimation get _tileAnimation {
    final anim = widget.animation;
    if (!anim.isContinuous) return anim;
    return anim.copyWith(
      durationMs: _continuousTileMs,
      scrollStartFactor: 2.8,
      scrollEndFactor: -3.6,
    );
  }

  void _syncLoop() {
    final anim = widget.animation;
    if (widget.loopAnimation && (!anim.isNone || widget.fx != null)) {
      _loop.duration = Duration(milliseconds: _loopMs);
      _loop
        ..stop()
        ..repeat();
    } else {
      _loop.stop();
      _loop.value = 1;
    }
  }

  TextEntranceState _entranceAt(double controllerValue, double fontSize) {
    final anim = widget.animation;
    if (!widget.loopAnimation || anim.isNone) {
      return TextEntranceState.fullyVisible;
    }
    final preview = _tileAnimation;
    final entranceMs = anim.isContinuous
        ? _continuousTileMs.toDouble()
        : anim.durationMs.clamp(100, 10000).toDouble();
    final totalMs = anim.isContinuous ? entranceMs : entranceMs + _holdMs;
    final elapsed = controllerValue * totalMs;
    final progress = (elapsed / entranceMs).clamp(0.0, 1.0);
    return evaluateTextEntrance(
      animationId: preview.id,
      animation: preview,
      text: widget.text,
      progress: progress,
      fontSize: fontSize,
      slotCount: widget.composition?.paintedSlotCount(widget.text),
    );
  }

  @override
  Widget build(BuildContext context) {
    final multiline = widget.text.contains('\n');
    final fontSize = multiline ? 11.0 : (widget.text.length > 2 ? 14.0 : 18.0);
    final maxWidth = multiline ? 78.0 : (widget.text.length > 2 ? 72.0 : 64.0);

    // Until Google Fonts finish loading, paint with the bundled overlay font
    // so tiles like Pastel are never blank.
    Widget preview(TextEntranceState? entrance, {TextFxFrame? fx}) {
      return OverlayTextDisplay(
        text: widget.text,
        color: widget.color,
        fontSize: fontSize,
        maxWidth: maxWidth,
        fontFamily: _fontReady ? widget.fontFamily : null,
        template: widget.template,
        composition: widget.composition,
        entrance: entrance,
        fx: fx,
      );
    }

    final fx = widget.fx;
    if (fx != null) {
      TextFxFrame frameAt({required bool rest}) => evaluateTextFx(
        fx: fx,
        text: widget.text,
        elapsedMs: (_position * _loopMs).round(),
        spanMs: _fxSpanMs,
        fontSize: fontSize,
        rest: rest,
      );
      if (!widget.loopAnimation) return preview(null, fx: frameAt(rest: true));
      return AnimatedBuilder(
        animation: _step,
        builder: (context, _) => preview(null, fx: frameAt(rest: false)),
      );
    }

    if (!widget.loopAnimation || widget.animation.isNone) {
      return preview(TextEntranceState.fullyVisible);
    }

    return AnimatedBuilder(
      animation: _step,
      builder: (context, _) => preview(_entranceAt(_position, fontSize)),
    );
  }
}

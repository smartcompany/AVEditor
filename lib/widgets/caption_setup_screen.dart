import 'dart:ui' as ui;

import 'package:aveditor/l10n/l10n_extensions.dart';
import 'package:aveditor/models/text_overlay.dart';
import 'package:aveditor/services/text_template_pack_service.dart';
import 'package:aveditor/theme/app_theme.dart';
import 'package:aveditor/utils/caption_range.dart';
import 'package:aveditor/widgets/basic_text_edit_toolbar.dart';
import 'package:aveditor/widgets/caption_range_panel.dart';
import 'package:aveditor/widgets/overlay_fonts.dart';
import 'package:aveditor/widgets/overlay_text_layout.dart';
import 'package:aveditor/widgets/text_studio_panel.dart';
import 'package:aveditor/widgets/video_preview.dart';
import 'package:flutter/material.dart';

/// What to caption, and a sample caption in the look, size and place wanted.
typedef CaptionSetup = ({CaptionRange range, TextOverlay sample});

/// Sets up AI captions over the editor: a sample caption on the video to drag,
/// resize and restyle, and below it the range to caption.
///
/// The editor stays visible behind. [previewSlot] is where its preview is on
/// screen (the frame, [canvasAspect] wide, is centred in it); the panel fills
/// everything below. Null when left without "done".
Future<CaptionSetup?> showCaptionSetup(
  BuildContext context, {
  required Rect? Function() previewSlot,
  required double canvasAspect,
  required CaptionRange range,
  required TextOverlay sample,
  required Duration total,
  required Duration here,
  required int maxMinutes,
  required CaptionRangeFits fits,
  required ValueChanged<Duration> onSeek,
  required ValueChanged<Duration> onHereChanged,
  required ui.Image? Function(Duration at) frameAt,
}) => Navigator.of(context).push(
  PageRouteBuilder<CaptionSetup>(
    opaque: false,
    transitionsBuilder: (_, animation, _, child) =>
        FadeTransition(opacity: animation, child: child),
    pageBuilder: (_, _, _) => _CaptionSetupScreen(
      previewSlot: previewSlot,
      canvasAspect: canvasAspect,
      range: range,
      sample: sample,
      total: total,
      here: here,
      maxMinutes: maxMinutes,
      fits: fits,
      onSeek: onSeek,
      onHereChanged: onHereChanged,
      frameAt: frameAt,
    ),
  ),
);

class _CaptionSetupScreen extends StatefulWidget {
  const _CaptionSetupScreen({
    required this.previewSlot,
    required this.canvasAspect,
    required this.range,
    required this.sample,
    required this.total,
    required this.here,
    required this.maxMinutes,
    required this.fits,
    required this.onSeek,
    required this.onHereChanged,
    required this.frameAt,
  });

  final Rect? Function() previewSlot;
  final double canvasAspect;
  final CaptionRange range;
  final TextOverlay sample;
  final Duration total;
  final Duration here;
  final int maxMinutes;
  final CaptionRangeFits fits;
  final ValueChanged<Duration> onSeek;
  final ValueChanged<Duration> onHereChanged;
  final ui.Image? Function(Duration at) frameAt;

  @override
  State<_CaptionSetupScreen> createState() => _CaptionSetupScreenState();
}

class _CaptionSetupScreenState extends State<_CaptionSetupScreen>
    with SingleTickerProviderStateMixin {
  final _previewKey = GlobalKey<VideoPreviewWithOverlaysState>();

  late var _sample = widget.sample;
  var _styling = false;
  Rect? _slot;

  /// Plays the picked template's entrance, then rests in the middle of the
  /// sample, where every look is fully on screen.
  late final _motion = AnimationController(
    vsync: this,
    duration: _length * 0.5,
    value: 1,
  );

  Duration get _length => _sample.end - _sample.start;

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    // The editor behind is laid out in the same frame as this one: look again
    // after it (first time, and whenever the window changes size).
    MediaQuery.sizeOf(context);
    _slot ??= widget.previewSlot();
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted) return;
      final slot = widget.previewSlot();
      if (slot != null && slot != _slot) setState(() => _slot = slot);
    });
  }

  @override
  void dispose() {
    _motion.dispose();
    super.dispose();
  }

  String get _styleName =>
      TextTemplatePackService.instance.itemById(_sample.packItemId)?.title ??
      context.l10n.autoCaptionsStyleDefault;

  /// Takes [next]'s look and size. Not its words or length: templates would
  /// swap in their sample text, and scrolling ones a longer duration.
  void _restyle(TextOverlay next) {
    final fontChanged = next.fontFamily != _sample.fontFamily;
    void apply(TextOverlay look) => setState(
      () => _sample = fitOverlayBoxToText(
        _sample.withLookOf(look).copyWith(fontSize: look.fontSize),
      ),
    );
    apply(next);
    if (!fontChanged) return;
    // The box was measured before the new face was there.
    OverlayFonts.ensureLoaded(next.fontFamily).then((_) {
      if (mounted) apply(_sample);
    });
  }

  void _setStyling(bool on) => setState(() => _styling = on);

  Widget _buildSample(Rect slot) {
    final width = slot.width;
    return Listener(
      behavior: HitTestBehavior.opaque,
      onPointerDown: (e) => _previewKey.currentState?.handlePointerDown(e),
      onPointerMove: (e) => _previewKey.currentState?.handlePointerMove(e),
      onPointerUp: (e) => _previewKey.currentState?.handlePointerUp(e.pointer),
      onPointerCancel: (e) =>
          _previewKey.currentState?.handlePointerCancel(e.pointer),
      child: ClipRect(
        child: FittedBox(
          fit: BoxFit.contain,
          child: SizedBox(
            width: width,
            height: width / widget.canvasAspect,
            child: AnimatedBuilder(
              animation: _motion,
              builder: (context, _) => VideoPreviewWithOverlays(
                key: _previewKey,
                videoChild: null,
                videoAspectRatio: widget.canvasAspect,
                canvasAspectRatio: widget.canvasAspect,
                overlays: [_sample],
                position: _sample.start + _length * (0.5 * _motion.value),
                isPlaying: _motion.isAnimating,
                selectedOverlayId: _sample.id,
                hostViewportSize: slot.size,
                canDeleteAndCopy: false,
                onOverlayOffsetChanged: (_, offset) =>
                    setState(() => _sample = _sample.copyWith(offset: offset)),
                onOverlayBoxChanged: (_, box) => setState(
                  () => _sample = _sample.copyWith(
                    boxWidth: box.width,
                    boxHeight: box.height,
                    fontSize: box.fontSize,
                    offset: box.offset,
                    rotation: box.rotation,
                  ),
                ),
                onOverlayEdit: (_) => _setStyling(true),
                onRequestEdit: (_) => _setStyling(true),
              ),
            ),
          ),
        ),
      ),
    );
  }

  Widget _buildPanel() {
    return Stack(
      fit: StackFit.expand,
      children: [
        Offstage(
          offstage: _styling,
          child: CaptionRangePanel(
            initial: widget.range,
            total: widget.total,
            here: widget.here,
            maxMinutes: widget.maxMinutes,
            fits: widget.fits,
            onSeek: widget.onSeek,
            onHereChanged: widget.onHereChanged,
            frameAt: widget.frameAt,
            styleName: _styleName,
            onStyle: () => _setStyling(true),
            onDone: (range) =>
                Navigator.of(context).pop((range: range, sample: _sample)),
          ),
        ),
        if (_styling)
          SafeArea(
            top: false,
            child: Stack(
              children: [
                Positioned.fill(
                  top: BasicTextEditToolbar.barHeight,
                  child: TextStudioPanel(
                    key: const Key('caption-style-panel'),
                    overlay: _sample,
                    chrome: false,
                    onChanged: _restyle,
                    onPackPicked: (_) => _motion.forward(from: 0),
                    onConfirm: () => _setStyling(false),
                  ),
                ),
                // Over the panel: custom colors open on top of the templates.
                Positioned(
                  left: 0,
                  right: 0,
                  top: 0,
                  child: BasicTextEditToolbar(
                    key: const Key('caption-style-toolbar'),
                    overlay: _sample,
                    customColorBelow: true,
                    onChanged: _restyle,
                  ),
                ),
              ],
            ),
          ),
      ],
    );
  }

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    final slot = _slot;
    final top = MediaQuery.paddingOf(context).top;
    return PopScope(
      canPop: !_styling,
      onPopInvokedWithResult: (didPop, _) {
        if (!didPop) _setStyling(false);
      },
      child: Material(
        key: const Key('caption-setup'),
        type: MaterialType.transparency,
        child: slot == null
            ? const SizedBox.shrink()
            : Stack(
                children: [
                  Positioned.fromRect(rect: slot, child: _buildSample(slot)),
                  Positioned(
                    left: 0,
                    right: 0,
                    top: 0,
                    height: slot.top,
                    child: ColoredBox(
                      color: AppTheme.background,
                      child: Padding(
                        padding: EdgeInsets.only(top: top),
                        child: Row(
                          children: [
                            IconButton(
                              key: const Key('caption-setup-close'),
                              tooltip: MaterialLocalizations.of(
                                context,
                              ).closeButtonTooltip,
                              icon: const Icon(Icons.close_rounded),
                              onPressed: () => Navigator.of(context).pop(),
                            ),
                            Expanded(
                              child: Text(
                                l10n.captionSetupHint,
                                maxLines: 2,
                                overflow: TextOverflow.ellipsis,
                                style: Theme.of(context).textTheme.bodyMedium,
                              ),
                            ),
                            const SizedBox(width: 16),
                          ],
                        ),
                      ),
                    ),
                  ),
                  Positioned(
                    left: 0,
                    right: 0,
                    top: slot.bottom,
                    bottom: 0,
                    child: ColoredBox(
                      color: AppTheme.surface,
                      child: _buildPanel(),
                    ),
                  ),
                ],
              ),
      ),
    );
  }
}

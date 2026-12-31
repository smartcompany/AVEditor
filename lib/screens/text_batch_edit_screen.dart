import 'package:aveditor/l10n/l10n_extensions.dart';
import 'package:aveditor/models/text_overlay.dart';
import 'package:aveditor/theme/app_theme.dart';
import 'package:aveditor/services/analytics_service.dart';
import 'package:aveditor/services/narration_service.dart';
import 'package:aveditor/widgets/caption_style_picker.dart';
import 'package:aveditor/widgets/narration_sheet.dart';
import 'package:aveditor/widgets/overlay_fonts.dart';
import 'package:flutter/material.dart';

/// Text list for one timeline text lane (e.g. fixing auto captions): time on the
/// left, text and its style button on the right, in timeline order. Stickers
/// are listed by time but cannot be edited here.
///
/// Pops with a [TextBatchEditResult] (the changed words by overlay id; boxes
/// not refitted yet), or null. A style button pops too, naming its clip: the
/// editor then edits that clip on the video (position, size, look), with
/// "apply to all texts", and opens this list again. The button on top does the
/// same with the first text, for all of them.
///
/// "음성으로 만들기" (bottom bar) reads the texts (as edited so far)
/// aloud and hands the files and the edits to [onNarration], which puts both
/// in the project; the list then closes. With [review] it is the step right
/// after AI captions: check the words first, the voice comes last.
/// What the text list closed with.
@immutable
class TextBatchEditResult {
  const TextBatchEditResult({
    required this.changes,
    this.editId,
    this.applyToAll = false,
    this.narrated = false,
  });

  /// Clips with new words, by overlay id.
  final Map<String, TextOverlay> changes;

  /// A style button was tapped: edit this clip on the video next.
  final String? editId;

  /// The button for all captions was tapped: [editId] is only the one shown,
  /// "apply to other captions" starts ticked.
  final bool applyToAll;

  /// A voice was added; the new words went with it, so [changes] is empty.
  final bool narrated;
}

/// AI captions that were just made, to be checked in the text list.
@immutable
class CaptionReview {
  const CaptionReview({required this.doneText, required this.offerNarration});

  /// How many were added, and what to look out for.
  final String doneText;

  /// False for captions of what is said: the voice is in the video already.
  final bool offerNarration;
}

class TextBatchEditScreen extends StatefulWidget {
  const TextBatchEditScreen({
    super.key,
    required this.overlays,
    required this.onNarration,
    this.review,
  });

  final List<TextOverlay> overlays;

  /// Saves the new words (by overlay id) and places the spoken texts as audio
  /// clips; returns how many were placed. Null hides the button.
  final Future<int> Function(
    List<NarrationAudio> audios,
    Map<String, TextOverlay> changes,
  )?
  onNarration;

  /// Set when the list opens by itself after AI captions.
  final CaptionReview? review;

  @override
  State<TextBatchEditScreen> createState() => _TextBatchEditScreenState();
}

class _TextBatchEditScreenState extends State<TextBatchEditScreen>
    with AnalyticsScreen {
  @override
  String get analyticsScreen => 'text_batch';

  late final List<TextOverlay> _items;
  final Map<String, TextEditingController> _controllers = {};

  @override
  void initState() {
    super.initState();
    _items = [...widget.overlays.where((o) => !o.isEffect)]
      ..sort((a, b) {
        final byStart = a.start.compareTo(b.start);
        return byStart != 0 ? byStart : a.lane.compareTo(b.lane);
      });
    for (final o in _items) {
      if (o.isSticker) continue;
      _controllers[o.id] = TextEditingController(text: o.text)
        ..addListener(_onChanged);
    }
    _loadFonts();
  }

  /// The style buttons draw each clip's own font.
  Future<void> _loadFonts() async {
    final fonts = {for (final o in _items) ?o.fontFamily};
    await Future.wait(fonts.map(OverlayFonts.ensureLoaded));
    if (mounted) setState(() {});
  }

  @override
  void dispose() {
    for (final c in _controllers.values) {
      c.dispose();
    }
    super.dispose();
  }

  void _onChanged() => setState(() {});

  /// [o] as edited so far (an emptied field keeps the original words).
  TextOverlay _edited(TextOverlay o) {
    final text = _controllers[o.id]?.text.trim() ?? '';
    return text.isEmpty ? o : o.copyWith(text: text);
  }

  Map<String, TextOverlay> get _changes {
    final out = <String, TextOverlay>{};
    for (final o in _items) {
      if (o.isSticker) continue;
      final edited = _edited(o);
      if (edited.text != o.text) {
        out[o.id] = edited;
      }
    }
    return out;
  }

  /// Edits [o] on the video in the editor; the words typed so far go along.
  void _editOnVideo(TextOverlay o, {bool applyToAll = false}) {
    FocusManager.instance.primaryFocus?.unfocus();
    Navigator.of(context).pop(
      TextBatchEditResult(
        changes: _changes,
        editId: o.id,
        applyToAll: applyToAll,
      ),
    );
  }

  bool _narrating = false;

  Future<void> _makeNarration() async {
    final place = widget.onNarration;
    if (place == null || _narrating) return;
    FocusManager.instance.primaryFocus?.unfocus();
    setState(() => _narrating = true);
    try {
      // In timeline order, as edited so far.
      final changes = _changes;
      final narrated = await narrateOverlays(
        context,
        _items.map(_edited),
        place: (audios) => place(audios, changes),
      );
      if (!narrated || !mounted) return;
      Navigator.of(
        context,
      ).pop(const TextBatchEditResult(changes: {}, narrated: true));
    } finally {
      if (mounted) setState(() => _narrating = false);
    }
  }

  void _save() {
    FocusManager.instance.primaryFocus?.unfocus();
    Navigator.of(context).pop(TextBatchEditResult(changes: _changes));
  }

  /// The voice, and after AI captions the way out next to it. Null = no bar.
  Widget? _bottomBar(ThemeData theme) {
    final l10n = context.l10n;
    final review = widget.review;
    final narration =
        widget.onNarration != null && (review?.offerNarration ?? true);
    if (!narration && review == null) return null;
    const finish = Key('text-batch-finish');
    const height = Size.fromHeight(52);
    return SafeArea(
      top: false,
      child: Container(
        padding: const EdgeInsets.fromLTRB(16, 10, 16, 12),
        decoration: BoxDecoration(
          color: theme.scaffoldBackgroundColor,
          border: Border(
            top: BorderSide(color: AppTheme.muted.withValues(alpha: 0.2)),
          ),
        ),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            if (narration) ...[
              FilledButton.icon(
                key: const Key('text-batch-narration'),
                style: FilledButton.styleFrom(minimumSize: height),
                onPressed: _narrating ? null : _makeNarration,
                icon: const Icon(Icons.record_voice_over_outlined),
                label: Text(l10n.textBatchNarration),
              ),
              const SizedBox(height: 6),
              Text(
                l10n.textBatchNarrationHint,
                textAlign: TextAlign.center,
                style: theme.textTheme.bodySmall?.copyWith(
                  color: AppTheme.muted,
                ),
              ),
              if (review != null) ...[
                const SizedBox(height: 8),
                OutlinedButton(
                  key: finish,
                  style: OutlinedButton.styleFrom(minimumSize: height),
                  onPressed: _narrating ? null : _save,
                  child: Text(l10n.captionReviewFinish),
                ),
              ],
            ] else
              FilledButton(
                key: finish,
                style: FilledButton.styleFrom(minimumSize: height),
                onPressed: _save,
                child: Text(l10n.captionReviewDone),
              ),
          ],
        ),
      ),
    );
  }

  Future<bool> _confirmDiscard() async {
    final l10n = context.l10n;
    final discard = await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        title: Text(l10n.textBatchEditDiscardTitle),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context, false),
            child: Text(l10n.textBatchEditKeepEditing),
          ),
          TextButton(
            key: const Key('text-batch-discard'),
            onPressed: () => Navigator.pop(context, true),
            child: Text(l10n.textBatchEditDiscard),
          ),
        ],
      ),
    );
    return discard ?? false;
  }

  static String _clock(Duration d) {
    final ms = d.inMilliseconds.clamp(0, 1 << 31);
    final m = ms ~/ 60000;
    final s = (ms % 60000) / 1000;
    return '${m.toString().padLeft(2, '0')}:${s.toStringAsFixed(1).padLeft(4, '0')}';
  }

  /// What can be done here: words in the field, the look with the button.
  Widget _hint(String text) {
    return Padding(
      key: const Key('text-batch-hint'),
      padding: const EdgeInsets.fromLTRB(4, 4, 0, 10),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          const Icon(Icons.info_outline, size: 18, color: AppTheme.muted),
          const SizedBox(width: 8),
          Expanded(
            child: Text(
              text,
              style: Theme.of(
                context,
              ).textTheme.bodySmall?.copyWith(color: AppTheme.muted),
            ),
          ),
        ],
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    final changes = _changes;
    final review = widget.review;
    final theme = Theme.of(context);
    final texts = [..._items.where((o) => o.isText)];
    return PopScope(
      canPop: changes.isEmpty,
      onPopInvokedWithResult: (didPop, _) async {
        if (didPop) return;
        final nav = Navigator.of(context);
        if (await _confirmDiscard() && mounted) nav.pop();
      },
      child: Scaffold(
        key: const Key('text-batch-edit'),
        appBar: AppBar(
          title: Text(
            review == null ? l10n.textBatchEditTitle : l10n.captionReviewTitle,
          ),
          actions: [
            // After AI captions the bar below saves.
            if (review == null)
              TextButton(
                key: const Key('text-batch-save'),
                onPressed: changes.isEmpty ? null : _save,
                child: Text(l10n.textBatchEditSave),
              ),
          ],
        ),
        // Hidden while typing so it doesn't ride up on the keyboard.
        bottomNavigationBar: MediaQuery.viewInsetsOf(context).bottom > 0
            ? null
            : _bottomBar(theme),
        body: SafeArea(
          child: ListView.builder(
            padding: const EdgeInsets.fromLTRB(12, 8, 16, 24),
            keyboardDismissBehavior: ScrollViewKeyboardDismissBehavior.onDrag,
            itemCount: _items.length + 1,
            itemBuilder: (context, row) {
              if (row == 0) {
                return Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    _hint(
                      review == null
                          ? l10n.textBatchHint
                          : '${review.doneText}\n${l10n.textBatchHint}',
                    ),
                    if (texts.length > 1)
                      Padding(
                        padding: const EdgeInsets.only(left: 4, bottom: 10),
                        child: OutlinedButton.icon(
                          key: const Key('text-batch-move-all'),
                          onPressed: _narrating
                              ? null
                              : () =>
                                    _editOnVideo(texts.first, applyToAll: true),
                          icon: const Icon(Icons.open_with_rounded),
                          label: Text(l10n.textBatchMoveAll),
                        ),
                      ),
                  ],
                );
              }
              final index = row - 1;
              final o = _items[index];
              final isLast = index == _items.length - 1;
              return IntrinsicHeight(
                child: Row(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    // Timeline rail: time + dot on a vertical line.
                    SizedBox(
                      width: 92,
                      child: Row(
                        crossAxisAlignment: CrossAxisAlignment.stretch,
                        children: [
                          Expanded(
                            child: Padding(
                              padding: const EdgeInsets.only(top: 14, right: 8),
                              child: Column(
                                crossAxisAlignment: CrossAxisAlignment.end,
                                children: [
                                  // One line always, also with large system text.
                                  FittedBox(
                                    fit: BoxFit.scaleDown,
                                    child: Text(
                                      _clock(o.start),
                                      style: theme.textTheme.bodyMedium
                                          ?.copyWith(
                                            fontFeatures: const [
                                              FontFeature.tabularFigures(),
                                            ],
                                          ),
                                    ),
                                  ),
                                  // One line always, also with large system text.
                                  FittedBox(
                                    fit: BoxFit.scaleDown,
                                    child: Text(
                                      _clock(o.end),
                                      style: theme.textTheme.bodySmall
                                          ?.copyWith(
                                            color: AppTheme.muted,
                                            fontFeatures: const [
                                              FontFeature.tabularFigures(),
                                            ],
                                          ),
                                    ),
                                  ),
                                ],
                              ),
                            ),
                          ),
                          SizedBox(
                            width: 12,
                            child: Stack(
                              alignment: Alignment.topCenter,
                              children: [
                                Positioned(
                                  top: index == 0 ? 20 : 0,
                                  bottom: isLast ? null : 0,
                                  height: isLast ? 20 : null,
                                  child: Container(
                                    width: 2,
                                    color: AppTheme.muted.withValues(
                                      alpha: 0.35,
                                    ),
                                  ),
                                ),
                                Positioned(
                                  top: 15,
                                  child: Container(
                                    width: 10,
                                    height: 10,
                                    decoration: BoxDecoration(
                                      shape: BoxShape.circle,
                                      color: o.isSticker
                                          ? AppTheme.muted
                                          : AppTheme.accent,
                                    ),
                                  ),
                                ),
                              ],
                            ),
                          ),
                        ],
                      ),
                    ),
                    const SizedBox(width: 10),
                    Expanded(
                      child: Padding(
                        padding: const EdgeInsets.symmetric(vertical: 6),
                        child: o.isSticker
                            ? _StickerRow(label: l10n.textBatchEditSticker)
                            : Row(
                                crossAxisAlignment: CrossAxisAlignment.start,
                                children: [
                                  Expanded(
                                    child: TextField(
                                      key: Key('text-batch-field-${o.id}'),
                                      controller: _controllers[o.id],
                                      minLines: 1,
                                      maxLines: null,
                                      keyboardType: TextInputType.multiline,
                                      decoration: InputDecoration(
                                        isDense: true,
                                        filled: true,
                                        fillColor: AppTheme.surface,
                                        border: OutlineInputBorder(
                                          borderRadius: BorderRadius.circular(
                                            AppRadius.m,
                                          ),
                                          borderSide: BorderSide.none,
                                        ),
                                        hintText: o.text,
                                      ),
                                    ),
                                  ),
                                  const SizedBox(width: 8),
                                  TextStyleButton(
                                    key: Key('text-batch-style-${o.id}'),
                                    overlay: o,
                                    onPressed: () => _editOnVideo(o),
                                  ),
                                ],
                              ),
                      ),
                    ),
                  ],
                ),
              );
            },
          ),
        ),
      ),
    );
  }
}

class _StickerRow extends StatelessWidget {
  const _StickerRow({required this.label});

  final String label;

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 12),
      decoration: BoxDecoration(
        borderRadius: BorderRadius.circular(4),
        border: Border.all(color: AppTheme.muted.withValues(alpha: 0.3)),
      ),
      child: Row(
        children: [
          const Icon(Icons.emoji_emotions_outlined, size: 18),
          const SizedBox(width: 8),
          Text(label, style: const TextStyle(color: AppTheme.muted)),
        ],
      ),
    );
  }
}

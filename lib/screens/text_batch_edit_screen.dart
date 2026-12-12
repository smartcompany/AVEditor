import 'package:aveditor/l10n/l10n_extensions.dart';
import 'package:aveditor/models/text_overlay.dart';
import 'package:aveditor/theme/app_theme.dart';
import 'package:aveditor/services/analytics_service.dart';
import 'package:flutter/material.dart';

/// Edits the words of every text clip at once (e.g. fixing auto captions):
/// time on the left, text on the right, in timeline order. Styles are not
/// touched. Stickers are listed by time but cannot be edited here.
///
/// Pops with `{overlayId: newText}` for the clips that changed, or null.
class TextBatchEditScreen extends StatefulWidget {
  const TextBatchEditScreen({super.key, required this.overlays});

  final List<TextOverlay> overlays;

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
    _items = [...widget.overlays]
      ..sort((a, b) {
        final byStart = a.start.compareTo(b.start);
        return byStart != 0 ? byStart : a.lane.compareTo(b.lane);
      });
    for (final o in _items) {
      if (o.isSticker) continue;
      _controllers[o.id] = TextEditingController(text: o.text)
        ..addListener(_onChanged);
    }
  }

  @override
  void dispose() {
    for (final c in _controllers.values) {
      c.dispose();
    }
    super.dispose();
  }

  void _onChanged() => setState(() {});

  /// Changed, non-empty texts (an emptied field keeps the original).
  Map<String, String> get _changes {
    final out = <String, String>{};
    for (final o in _items) {
      final c = _controllers[o.id];
      if (c == null) continue;
      final text = c.text.trim();
      if (text.isNotEmpty && text != o.text) out[o.id] = text;
    }
    return out;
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

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    final changes = _changes;
    final theme = Theme.of(context);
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
          title: Text(l10n.textBatchEditTitle),
          actions: [
            TextButton(
              key: const Key('text-batch-save'),
              onPressed: changes.isEmpty
                  ? null
                  : () => Navigator.of(context).pop(changes),
              child: Text(l10n.textBatchEditSave),
            ),
          ],
        ),
        body: SafeArea(
          child: ListView.builder(
            padding: const EdgeInsets.fromLTRB(12, 8, 16, 24),
            keyboardDismissBehavior: ScrollViewKeyboardDismissBehavior.onDrag,
            itemCount: _items.length,
            itemBuilder: (context, index) {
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
                                  Text(
                                    _clock(o.start),
                                    style: theme.textTheme.bodyMedium?.copyWith(
                                      fontFeatures: const [
                                        FontFeature.tabularFigures(),
                                      ],
                                    ),
                                  ),
                                  Text(
                                    _clock(o.end),
                                    style: theme.textTheme.bodySmall?.copyWith(
                                      color: AppTheme.muted,
                                      fontFeatures: const [
                                        FontFeature.tabularFigures(),
                                      ],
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
                            : TextField(
                                key: Key('text-batch-field-${o.id}'),
                                controller: _controllers[o.id],
                                minLines: 1,
                                maxLines: null,
                                keyboardType: TextInputType.multiline,
                                decoration: InputDecoration(
                                  isDense: true,
                                  border: const OutlineInputBorder(),
                                  hintText: o.text,
                                ),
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

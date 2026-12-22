import 'package:aveditor/models/text_template_pack.dart';

/// Server [TextTemplatePackItem.sampleText], else composition defaults, else
/// the template fallback.
String packSampleBody(TextTemplatePackItem item) {
  final sample = item.sampleText?.trim();
  if (sample != null && sample.isNotEmpty) return item.sampleText!;
  if (item.hasComposition) return item.composition!.sampleText;
  return TextTemplatePackItem.defaultTemplateSampleText;
}

/// Body text when an overlay switches to [item]; null keeps [current].
///
/// Only text templates seed words, and never over what the user wrote:
/// - nothing written yet ([placeholders] count as nothing) → the sample;
/// - still the previous template's untouched sample → the new sample;
/// - fields the previous template filled with its sample words and the user
///   left alone are dropped, so they don't follow into the new look;
/// - one line into a template with several fields → that line goes in the
///   first field and the other fields get their sample words.
String? seededPackText({
  required TextTemplatePackItem item,
  required String current,
  required TextTemplatePackItem? previous,
  required Iterable<String> placeholders,
}) {
  if (item.kind != 'template') return null;
  final t = current.trim();
  if (t.isEmpty || placeholders.any((p) => p.trim() == t)) {
    return packSampleBody(item);
  }
  if (previous != null &&
      previous.kind == 'template' &&
      previous.id != item.id &&
      t == packSampleBody(previous).trim()) {
    return packSampleBody(item);
  }
  final own = previous?.id == item.id ? t : _withoutSampleFields(t, previous);
  final composition = item.composition;
  final slots = composition?.slots ?? const [];
  final fields = composition == null || composition.repeatSlots
      ? 0
      : slots.length;
  if (fields < 2 || own.contains('\n')) return own == t ? null : own;
  return [own, for (final slot in slots.skip(1)) slot.defaultText].join('\n');
}

/// [text] without the lines [previous] filled with its own sample words,
/// when only the first field holds the user's words.
String _withoutSampleFields(String text, TextTemplatePackItem? previous) {
  final composition = previous?.composition;
  if (composition == null || composition.repeatSlots) return text;
  final slots = composition.slots;
  final lines = text.replaceAll('\r\n', '\n').split('\n');
  if (slots.length < 2 || lines.length != slots.length) return text;
  for (var i = 1; i < slots.length; i++) {
    if (lines[i].trim() != slots[i].defaultText.trim()) return text;
  }
  return lines.first.trim();
}

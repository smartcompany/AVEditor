import 'package:aveditor/l10n/app_localizations.dart';
import 'package:aveditor/widgets/overlay_ink_metrics.dart';
import 'package:aveditor/widgets/overlay_text_layout.dart';
import 'package:flutter/material.dart';
import 'package:google_fonts/google_fonts.dart';

/// Curated fonts for basic (Shorts-style) text editing.
class OverlayFontOption {
  const OverlayFontOption({
    required this.id,
    required this.label,
    required this.load,
    this.remote = true,
  });

  final String id;

  /// English fallback label (tests / logs). UI should use [localizedLabel].
  final String label;

  /// Fetched by google_fonts (network on first use) rather than bundled.
  final bool remote;

  /// Raw face loader; use [apply], which backs off after a failed download.
  final TextStyle Function(TextStyle base) load;

  /// The face applied to [base]. A remote face whose download just failed
  /// gives the bundled fallback for a while instead of fetching again.
  TextStyle apply(TextStyle base) =>
      remote ? OverlayFonts._guarded(this, base) : load(base);

  String localizedLabel(AppLocalizations l10n) {
    return switch (id) {
      OverlayFonts.defaultId => l10n.overlayFontBasic,
      'jua' => l10n.overlayFontJua,
      'blackHanSans' => l10n.overlayFontBlackHan,
      'bagelFatOne' => l10n.overlayFontBagelFat,
      'songMyung' => l10n.overlayFontSongMyung,
      'hiMelody' => l10n.overlayFontHiMelody,
      'stylish' => l10n.overlayFontStylish,
      'nanumPenScript' => l10n.overlayFontNanumPen,
      'gasoekOne' => l10n.overlayFontGasoek,
      'gaegu' => l10n.overlayFontGaegu,
      'doHyeon' => l10n.overlayFontDoHyeon,
      // Legacy pack ids — still resolvable, rarely shown in the picker.
      'notoSansKr' => l10n.overlayFontNotoSans,
      'gothicA1' => l10n.overlayFontGothicA1,
      'roboto' => l10n.overlayFontRoboto,
      _ => label,
    };
  }
}

class OverlayFonts {
  OverlayFonts._();

  static const defaultId = 'overlay';

  /// Faces shown in the Font menu — display-first Korean Google Fonts.
  static final List<OverlayFontOption> all = [
    OverlayFontOption(
      id: defaultId,
      label: 'Basic',
      // DM Sans for Latin; system/Noto KR fill Hangul so hints are not `????`.
      remote: false,
      load: (base) => base.copyWith(
        fontFamily: overlayFontFamily,
        fontFamilyFallback: overlayCjkFontFallback,
      ),
    ),
    OverlayFontOption(
      id: 'jua',
      label: 'Jua',
      load: (base) => GoogleFonts.jua(textStyle: base),
    ),
    OverlayFontOption(
      id: 'blackHanSans',
      label: 'Black Han',
      load: (base) => GoogleFonts.blackHanSans(textStyle: base),
    ),
    OverlayFontOption(
      id: 'bagelFatOne',
      label: 'Bagel Fat',
      load: (base) => GoogleFonts.bagelFatOne(textStyle: base),
    ),
    OverlayFontOption(
      id: 'songMyung',
      label: 'Song Myung',
      load: (base) => GoogleFonts.songMyung(textStyle: base),
    ),
    OverlayFontOption(
      id: 'hiMelody',
      label: 'Hi Melody',
      load: (base) => GoogleFonts.hiMelody(textStyle: base),
    ),
    OverlayFontOption(
      id: 'stylish',
      label: 'Stylish',
      load: (base) => GoogleFonts.stylish(textStyle: base),
    ),
    OverlayFontOption(
      id: 'nanumPenScript',
      label: 'Nanum Pen',
      load: (base) => GoogleFonts.nanumPenScript(textStyle: base),
    ),
    OverlayFontOption(
      id: 'gasoekOne',
      label: 'Gasoek',
      load: (base) => GoogleFonts.gasoekOne(textStyle: base),
    ),
    OverlayFontOption(
      id: 'gaegu',
      label: 'Gaegu',
      load: (base) => GoogleFonts.gaegu(
        textStyle: base.copyWith(fontWeight: FontWeight.w700),
      ),
    ),
    OverlayFontOption(
      id: 'doHyeon',
      label: 'Do Hyeon',
      load: (base) => GoogleFonts.doHyeon(textStyle: base),
    ),
  ];

  /// Older pack / project ids kept so [byId] still resolves them.
  static final List<OverlayFontOption> _legacy = [
    OverlayFontOption(
      id: 'notoSansKr',
      label: 'Noto Sans',
      load: (base) => GoogleFonts.notoSansKr(textStyle: base),
    ),
    OverlayFontOption(
      id: 'gothicA1',
      label: 'Gothic A1',
      load: (base) => GoogleFonts.gothicA1(textStyle: base),
    ),
    OverlayFontOption(
      id: 'roboto',
      label: 'Roboto',
      load: (base) => GoogleFonts.roboto(textStyle: base),
    ),
  ];

  static OverlayFontOption byId(String? id) {
    for (final font in all) {
      if (font.id == id) return font;
    }
    for (final font in _legacy) {
      if (font.id == id) return font;
    }
    return all.first;
  }

  static TextStyle resolve(String? id, TextStyle base) => byId(id).apply(base);

  // google_fonts forgets a font whose download failed, so every rebuild that
  // asks for it fetches again: offline that is several attempts a second, each
  // one an uncaught error. It kept the editor's main thread busy enough that
  // the keyboard took seconds to open. Back off after a failure instead.
  static const _retryAfter = Duration(seconds: 30);

  static final Map<String, DateTime> _failedUntil = {};
  static final Set<String> _loaded = {};
  static final Set<String> _probing = {};

  static TextStyle _fallback(TextStyle base) => base.copyWith(
    fontFamily: overlayFontFamily,
    fontFamilyFallback: overlayCjkFontFallback,
  );

  static TextStyle _guarded(OverlayFontOption option, TextStyle base) {
    final id = option.id;
    if (_loaded.contains(id)) return option.load(base);
    final until = _failedUntil[id];
    if (until != null && DateTime.now().isBefore(until)) return _fallback(base);
    final style = option.load(base);
    if (_probing.add(id)) {
      // pendingFonts covers every font in flight, so a failure may belong to
      // another face; the cost of a wrong guess is one back-off period.
      GoogleFonts.pendingFonts().then(
        (_) {
          _probing.remove(id);
          _loaded.add(id);
          _failedUntil.remove(id);
        },
        onError: (Object error) {
          _probing.remove(id);
          _failedUntil[id] = DateTime.now().add(_retryAfter);
          debugPrint('OverlayFonts: $id unavailable, retry in 30s ($error)');
        },
      );
    }
    return style;
  }

  /// Waits for [faces] ([ensureLoaded]) before something the user is waiting
  /// for. google_fonts waits forever on a stalled network: after a while that
  /// goes on with the fallback instead.
  static Future<void> waitFor(Future<void> faces) async {
    // On a future of its own: [faces] may be of a list, and then `timeout`
    // takes no empty answer.
    Future<void> wait() async => faces;
    await wait().timeout(const Duration(seconds: 15), onTimeout: () {});
  }

  /// Never throws: offline (or a failed fetch) leaves the platform fallback
  /// face in place, and callers such as pack selection carry on applying the
  /// rest of the style instead of aborting.
  ///
  /// [weights] are separate downloads: the ones about to be painted, or the
  /// first frame comes out in another face.
  static Future<void> ensureLoaded(
    String? id, {
    Iterable<FontWeight> weights = const [overlayTextWeight],
  }) async {
    final option = byId(id);
    try {
      if (option.id == defaultId) {
        // Register Noto Sans KR so the CJK fallback chain resolves in export
        // when the OS face is missing (some Android / simulator images).
        for (final weight in weights) {
          byId('notoSansKr').apply(TextStyle(fontSize: 16, fontWeight: weight));
        }
        await GoogleFonts.pendingFonts();
        return;
      }
      // Warm the Google Fonts registry so CustomPainter / export match preview.
      for (final weight in weights) {
        option.apply(TextStyle(fontSize: 16, fontWeight: weight));
      }
      await GoogleFonts.pendingFonts();
    } catch (error) {
      debugPrint('OverlayFonts.ensureLoaded($id) failed: $error');
    } finally {
      // Export paints once: have the face's ink measured before it does.
      // Bounded: a missing measurement only falls back to the metrics nudge.
      await OverlayInkMetrics.ensure(
        overlayInkProbeStyle(id),
      ).timeout(const Duration(seconds: 2), onTimeout: () {});
    }
  }
}

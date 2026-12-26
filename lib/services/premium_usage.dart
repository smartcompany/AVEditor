import 'dart:ui';

import 'package:aveditor/models/effect_access_tier.dart';
import 'package:aveditor/models/text_overlay.dart';
import 'package:aveditor/models/video_effect.dart';
import 'package:aveditor/models/video_project.dart';
import 'package:aveditor/services/auto_cut/auto_cut_theme_service.dart';
import 'package:aveditor/services/pro_service.dart';
import 'package:aveditor/services/text_template_pack_service.dart';
import 'package:aveditor/services/transition_catalog_service.dart';

/// A paid catalog item used in a project that may be locked for the user.
class PremiumUse {
  const PremiumUse({
    required this.kind,
    required this.itemId,
    required this.title,
    required this.accessTier,
  });

  final PremiumUseKind kind;
  final String itemId;
  final String title;
  final EffectAccessTier accessTier;
}

enum PremiumUseKind { transition, text, effect, look }

/// Name and tier of a paid item.
typedef PaidAccess = ({String title, EffectAccessTier tier});

/// Looks up catalog access tiers. Injected so tests do not need live catalogs.
class PremiumCatalog {
  const PremiumCatalog({
    required this.transitionAccess,
    required this.textAccess,
    required this.effectAccess,
    required this.lookAccess,
  });

  factory PremiumCatalog.live() {
    final server = AutoCutThemeService.shared;
    final language = PlatformDispatcher.instance.locale.languageCode;
    return PremiumCatalog(
      transitionAccess: (id) {
        final item = TransitionCatalogService.instance.itemById(id);
        if (item == null || !item.accessTier.isPaid) return null;
        return (title: item.title, tier: item.accessTier);
      },
      textAccess: (id) {
        final item = TextTemplatePackService.instance.itemById(id);
        if (item == null || !item.accessTier.isPaid) return null;
        return (title: item.title, tier: item.accessTier);
      },
      effectAccess: (effect) => _keptAccess(
        effect.title(language) ?? effect.id,
        effect.accessTier,
        server.effectById(effect.id)?.accessTier,
      ),
      lookAccess: (look) => _keptAccess(
        look.title(language) ?? look.id,
        look.accessTier,
        server.lookById(look.id)?.accessTier,
      ),
    );
  }

  /// Projects keep their own copy of effects and looks. One picked while it
  /// was free stays free; one the server has made free since is free as well.
  static PaidAccess? _keptAccess(
    String title,
    EffectAccessTier kept,
    EffectAccessTier? now,
  ) => kept.isPaid && (now ?? kept).isPaid ? (title: title, tier: kept) : null;

  /// Paid transition metadata, or null when free / unknown.
  final PaidAccess? Function(String id) transitionAccess;

  /// Paid text-look metadata, or null when free / unknown.
  final PaidAccess? Function(String id) textAccess;

  /// Paid video effect metadata, or null when free.
  final PaidAccess? Function(VideoEffect effect) effectAccess;

  /// Paid colour look metadata, or null when free.
  final PaidAccess? Function(VideoLook look) lookAccess;
}

/// Every distinct paid item the project uses (one entry per catalog id).
List<PremiumUse> premiumUsesIn(VideoProject project, PremiumCatalog catalog) {
  final uses = <String, PremiumUse>{};
  void add(PremiumUseKind kind, String id, PaidAccess? access) {
    if (access == null) return;
    uses.putIfAbsent(
      '${kind.name}:$id',
      () => PremiumUse(
        kind: kind,
        itemId: id,
        title: access.title,
        accessTier: access.tier,
      ),
    );
  }

  for (final segment in project.segments) {
    final transition = segment.transition;
    if (transition == null || transition.isNone) continue;
    add(
      PremiumUseKind.transition,
      transition.id,
      catalog.transitionAccess(transition.id),
    );
  }
  for (final overlay in project.overlays) {
    for (final id in [overlay.packItemId, overlay.templateId]) {
      if (id == null) continue;
      add(PremiumUseKind.text, id, catalog.textAccess(id));
    }
    if (overlay.effect case final effect?) {
      add(PremiumUseKind.effect, effect.id, catalog.effectAccess(effect));
    }
  }
  if (project.look case final look?) {
    add(PremiumUseKind.look, look.id, catalog.lookAccess(look));
  }
  return uses.values.toList();
}

/// Paid items the user's plan does not cover (effects never cost credits).
///
/// [isAdUnlocked] skips items already unlocked by watching an ad.
List<PremiumUse> lockedUsesIn(
  VideoProject project,
  PremiumCatalog catalog,
  PlanTier userTier, {
  bool Function(PremiumUse use)? isAdUnlocked,
}) {
  return [
    for (final use in premiumUsesIn(project, catalog))
      if (!planCoversEffect(userTier, use.accessTier) &&
          !(isAdUnlocked?.call(use) ?? false))
        use,
  ];
}

/// Most ads one save asks for when the server has not said (older server,
/// settings not loaded).
const kFallbackMaxAdsPerExport = 3;

/// Most ads one save ever asks for, however many paid effects it uses:
/// `export_max_ads` of `/api/settings`, set on the dashboard's 수익 tab.
int maxAdsPerExport(Map<String, dynamic>? settings) {
  final value = settings?['export_max_ads'];
  return value is int && value > 0 ? value : kFallbackMaxAdsPerExport;
}

/// The uses that need an ad each; the rest of [locked] come along for free
/// once these are watched.
List<PremiumUse> adRequiredUses(List<PremiumUse> locked, int maxAds) =>
    locked.take(maxAds).toList();

/// Removes items above [userTier] that are not ad-unlocked: Plus/Pro
/// transitions become cuts; paid text looks fall back to the basic style; paid
/// video effects and colour looks go.
/// Content and timing stay.
VideoProject withoutLocked(
  VideoProject project,
  PremiumCatalog catalog,
  PlanTier userTier, {
  bool Function(PremiumUse use)? isAdUnlocked,
}) {
  final locked = {
    for (final use in lockedUsesIn(
      project,
      catalog,
      userTier,
      isAdUnlocked: isAdUnlocked,
    ))
      (use.kind, use.itemId),
  };
  bool isLocked(PremiumUseKind kind, String? id) => locked.contains((kind, id));

  final segments = [
    for (final segment in project.segments)
      if (isLocked(PremiumUseKind.transition, segment.transition?.id))
        segment.copyWith(clearTransition: true)
      else
        segment.copyWith(),
  ];
  final overlays = [
    for (final overlay in project.overlays)
      if (isLocked(PremiumUseKind.effect, overlay.effect?.id))
        ...const <TextOverlay>[]
      else if (isLocked(PremiumUseKind.text, overlay.packItemId) ||
          isLocked(PremiumUseKind.text, overlay.templateId))
        overlay.copyWith(templateId: null, packItemId: null, animationId: null)
      else
        overlay,
  ];
  final stripped = project.copyWith(segments: segments, overlays: overlays);
  if (isLocked(PremiumUseKind.look, project.look?.id)) stripped.look = null;
  return stripped;
}

/// @Deprecated Prefer [withoutLocked] with the user's plan.
VideoProject withoutPremium(VideoProject project, PremiumCatalog catalog) =>
    withoutLocked(project, catalog, PlanTier.free);

import 'dart:async';
import 'dart:io';

import 'package:aveditor/services/ad_trace.dart';
import 'package:aveditor/services/analytics_service.dart';
import 'package:aveditor/l10n/l10n_extensions.dart';
import 'package:aveditor/services/effect_ad_unlock_service.dart';
import 'package:aveditor/services/premium_usage.dart';
import 'package:aveditor/theme/app_theme.dart';
import 'package:aveditor/utils/logged_snackbar.dart';
import 'package:aveditor/utils/platform_helper.dart';
import 'package:flutter/material.dart';
import 'package:share_lib/share_lib.dart';

enum PremiumExportChoice { subscribe, strip, continueWithUnlocks, freeToday }

/// Bottom sheet when export uses effects above the user's plan.
///
/// Per-effect: watch an ad to unlock, for at most [maxAds] effects;
/// the others show as ready from the start. Or subscribe for the whole tier.
/// Effects never cost credits.
///
/// Without ads (Mac): subscribe, or once a day [freeTodayAvailable] lets the
/// export keep its paid effects (DailyFreeExportService).
Future<PremiumExportChoice?> showPremiumExportSheet(
  BuildContext context, {
  required List<PremiumUse> uses,
  required int maxAds,
  bool freeTodayAvailable = false,
  @visibleForTesting
  Future<AdUnlockResult> Function() watchAd = watchAdToUnlockEffect,
}) {
  return showModalBottomSheet<PremiumExportChoice>(
    context: context,
    isScrollControlled: true,
    useSafeArea: true,
    showDragHandle: true,
    backgroundColor: AppTheme.surface,
    builder: (sheetContext) => _PremiumExportSheet(
      uses: uses,
      maxAds: maxAds,
      watchAd: watchAd,
      freeTodayAvailable: freeTodayAvailable,
    ),
  );
}

class _PremiumExportSheet extends StatefulWidget {
  const _PremiumExportSheet({
    required this.uses,
    required this.maxAds,
    required this.watchAd,
    required this.freeTodayAvailable,
  });

  final List<PremiumUse> uses;
  final int maxAds;
  final Future<AdUnlockResult> Function() watchAd;
  final bool freeTodayAvailable;

  @override
  State<_PremiumExportSheet> createState() => _PremiumExportSheetState();
}

class _PremiumExportSheetState extends State<_PremiumExportSheet> {
  final _unlocks = EffectAdUnlockService.instance;
  late final _adRequired = adRequiredUses(widget.uses, widget.maxAds);
  String? _busyKey;

  /// The last ad could not be loaded. The next miss in a row lets the effect
  /// through, so a long ad outage never blocks saving.
  bool _missedAd = false;

  @override
  void initState() {
    super.initState();
    _unlocks.addListener(_onUnlocksChanged);
  }

  @override
  void dispose() {
    _unlocks.removeListener(_onUnlocksChanged);
    super.dispose();
  }

  void _onUnlocksChanged() {
    if (mounted) setState(() {});
  }

  bool _isUnlocked(PremiumUse use) => _unlocks.isUnlocked(use);

  /// Shown as ready: watched, or past the ad limit. The latter are only
  /// really unlocked with the last ad, so "save without" still drops them.
  /// Mac (no ads): nothing unlocks here, only a plan does.
  bool _showsReady(PremiumUse use) =>
      PlatformHelper.supportsAds &&
      (!_adRequired.contains(use) || _isUnlocked(use));

  Future<bool> _askRetryOffline() async {
    final l10n = context.l10n;
    final retry = await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        key: const ValueKey('ad-offline-dialog'),
        icon: const Icon(Icons.wifi_off_rounded),
        title: Text(l10n.adNeedsNetworkTitle),
        content: Text(l10n.adNeedsNetwork),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(context).pop(false),
            child: Text(l10n.cancel),
          ),
          FilledButton(
            onPressed: () => Navigator.of(context).pop(true),
            child: Text(l10n.retry),
          ),
        ],
      ),
    );
    return retry ?? false;
  }

  Future<void> _watchAdFor(PremiumUse use) async {
    if (_busyKey != null) return;
    final key = EffectAdUnlockService.keyFor(use);
    setState(() => _busyKey = key);
    final result = await widget.watchAd();
    if (!mounted) return;
    if (result == AdUnlockResult.offline) {
      setState(() => _busyKey = null);
      final retry = await _askRetryOffline();
      if (retry && mounted) await _watchAdFor(use);
      return;
    }
    if (result == AdUnlockResult.notFinished) {
      setState(() => _busyKey = null);
      showLoggedSnackBar(context, context.l10n.premiumAdNotFinished);
      return;
    }
    if (result == AdUnlockResult.unavailable) {
      if (!_missedAd) {
        setState(() {
          _busyKey = null;
          _missedAd = true;
        });
        showLoggedSnackBar(context, context.l10n.premiumAdUnavailable);
        return;
      }
      AnalyticsService.instance.log('premium_ad_waived', {'item': use.itemId});
    }
    _missedAd = false;
    await _unlocks.unlock(use);
    if (!mounted) return;
    // Last required ad → continue export without a separate confirm button.
    if (_adRequired.every(_isUnlocked)) {
      for (final free in widget.uses) {
        await _unlocks.unlock(free);
      }
      if (!mounted) return;
      Navigator.of(context).pop(PremiumExportChoice.continueWithUnlocks);
      return;
    }
    setState(() => _busyKey = null);
  }

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    final bottom = MediaQuery.paddingOf(context).bottom;
    final ads = PlatformHelper.supportsAds;
    final freeToday = !ads && widget.freeTodayAvailable;
    void choose(PremiumExportChoice c) => Navigator.of(context).pop(c);

    return SafeArea(
      child: Padding(
        padding: EdgeInsets.fromLTRB(20, 0, 20, 12 + bottom),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Text(l10n.premiumExportTitle, style: AppType.title),
            const SizedBox(height: AppSpace.s),
            Text(
              ads
                  ? l10n.premiumExportBody(widget.maxAds)
                  : freeToday
                  ? l10n.premiumExportBodyFreeToday
                  : '${l10n.premiumExportBodySubscription} '
                        '${l10n.premiumExportFreeTodayUsed}',
              style: AppType.caption,
            ),
            const SizedBox(height: 14),
            // Gives way first when long labels fill a small phone.
            Flexible(
              child: ConstrainedBox(
                constraints: BoxConstraints(
                  maxHeight: MediaQuery.sizeOf(context).height * 0.38,
                ),
                child: ListView.separated(
                  shrinkWrap: true,
                  itemCount: widget.uses.length,
                  separatorBuilder: (_, _) => const SizedBox(height: 8),
                  itemBuilder: (context, index) {
                    final use = widget.uses[index];
                    final unlocked = _showsReady(use);
                    final key = EffectAdUnlockService.keyFor(use);
                    final busy = _busyKey == key;
                    return _EffectUnlockRow(
                      use: use,
                      unlocked: unlocked,
                      busy: busy,
                      enabled: _busyKey == null && !unlocked,
                      showWatch: ads,
                      watchLabel: l10n.premiumExportWatchAd,
                      unlockedLabel: l10n.premiumExportEffectUnlocked,
                      onWatch: () => _watchAdFor(use),
                    );
                  },
                ),
              ),
            ),
            const SizedBox(height: 16),
            if (freeToday) ...[
              FilledButton(
                key: const Key('premium-export-free-today'),
                onPressed: () => choose(PremiumExportChoice.freeToday),
                child: Text(l10n.premiumExportFreeToday),
              ),
              const SizedBox(height: 8),
              OutlinedButton(
                onPressed: () => choose(PremiumExportChoice.subscribe),
                child: Text(l10n.subscribeAndSave),
              ),
            ] else
              FilledButton(
                onPressed: _busyKey == null
                    ? () => choose(PremiumExportChoice.subscribe)
                    : null,
                child: Text(
                  ads ? l10n.premiumExportWithPro : l10n.subscribeAndSave,
                ),
              ),
            const SizedBox(height: 4),
            TextButton(
              onPressed: _busyKey == null
                  ? () => choose(PremiumExportChoice.strip)
                  : null,
              child: Text(
                ads ? l10n.premiumExportStrip : l10n.premiumExportStripPaid,
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _EffectUnlockRow extends StatelessWidget {
  const _EffectUnlockRow({
    required this.use,
    required this.unlocked,
    required this.busy,
    required this.enabled,
    required this.showWatch,
    required this.watchLabel,
    required this.unlockedLabel,
    required this.onWatch,
  });

  final PremiumUse use;
  final bool unlocked;
  final bool busy;
  final bool enabled;

  /// False on Mac (no ads): the row only names the effect and its plan.
  final bool showWatch;
  final String watchLabel;
  final String unlockedLabel;
  final VoidCallback onWatch;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final tier = use.accessTier.badgeLabel;

    return Container(
      padding: const EdgeInsets.fromLTRB(12, 10, 10, 10),
      decoration: BoxDecoration(
        color: AppTheme.surfaceElevated,
        borderRadius: BorderRadius.circular(AppRadius.m),
      ),
      child: Row(
        children: [
          Icon(
            switch (use.kind) {
              PremiumUseKind.transition => Icons.auto_awesome_motion,
              PremiumUseKind.text => Icons.text_fields,
              PremiumUseKind.effect => Icons.auto_awesome,
              PremiumUseKind.look => Icons.palette_outlined,
            },
            size: 20,
            color: AppTheme.ink,
          ),
          const SizedBox(width: 10),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  use.title,
                  style: theme.textTheme.bodyMedium?.copyWith(
                    fontWeight: FontWeight.w600,
                  ),
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                ),
                if (tier.isNotEmpty) ...[
                  const SizedBox(height: 2),
                  Text(
                    tier,
                    style: theme.textTheme.labelSmall?.copyWith(
                      color: AppTheme.muted,
                      fontWeight: FontWeight.w700,
                    ),
                  ),
                ],
              ],
            ),
          ),
          const SizedBox(width: 8),
          if (unlocked)
            Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                const Icon(
                  Icons.check_circle,
                  size: 16,
                  color: AppTheme.success,
                ),
                const SizedBox(width: 4),
                Text(
                  unlockedLabel,
                  style: theme.textTheme.labelMedium?.copyWith(
                    color: AppTheme.success,
                    fontWeight: FontWeight.w600,
                  ),
                ),
              ],
            )
          else if (showWatch)
            OutlinedButton.icon(
              onPressed: enabled ? onWatch : null,
              icon: busy
                  ? const SizedBox(
                      width: 14,
                      height: 14,
                      child: CircularProgressIndicator(strokeWidth: 2),
                    )
                  : const Icon(Icons.play_circle_outline, size: 18),
              label: Text(watchLabel),
              style: OutlinedButton.styleFrom(
                visualDensity: VisualDensity.compact,
                padding: const EdgeInsets.symmetric(horizontal: 10),
              ),
            ),
        ],
      ),
    );
  }
}

/// [unavailable]: online, but there was no ad to show.
enum AdUnlockResult { unlocked, notFinished, offline, unavailable }

/// Shows an ad through share_lib's [AdService] to unlock one effect.
///
/// - Rewarded: unlocked only when the reward is earned.
/// - Interstitial-only: unlocked once shown and closed.
/// - Offline (ad settings / ad can't load and the server is unreachable):
///   [AdUnlockResult.offline] — caller shows "no connection" + retry; the
///   effect is NOT unlocked for free.
/// - Online but no ad could be shown (no fill, show error — [AdService] has
///   already retried with a fresh ad): [AdUnlockResult.unavailable], never
///   counted as watched here; the caller decides.
/// - Ads turned off on the server: unlocked.
Future<AdUnlockResult> watchAdToUnlockEffect({
  String placement = 'export_premium',
  String? action,
}) async {
  final trace = AdTrace(placement, action: action);
  // Settings are fetched once at launch; if that failed (offline / DNS),
  // retry now so a reconnected device actually shows the ad.
  final ads = AdService.shared;
  bool configured() =>
      (ads.rewardedAdId?.isNotEmpty ?? false) ||
      (ads.initialAdId?.isNotEmpty ?? false);
  if (!configured()) {
    debugPrint('[ads] settings missing — reloading before showAd');
    final ok = await ads.loadSettings().timeout(
      const Duration(seconds: 6),
      onTimeout: () => false,
    );
    debugPrint('[ads] settings reload: $ok');
    if (!configured() && !await _adNetworkReachable()) {
      trace.failed('offline');
      return AdUnlockResult.offline;
    }
    if (!configured()) return AdUnlockResult.unlocked;
  }
  final completer = Completer<bool?>();
  var shown = false;
  var earned = false;
  void finish(bool? value) {
    if (!completer.isCompleted) completer.complete(value);
  }

  unawaited(
    ads.showAd(
      onAdShown: () {
        shown = true;
        final rewarded = ads.rewardedAdId?.isNotEmpty ?? false;
        trace.shown(
          rewarded ? 'rewarded' : 'interstitial',
          error: ads.lastAdError,
        );
      },
      onAdPaid: trace.paid,
      onUserEarnedReward: (_) => earned = true,
      onAdDismissed: () {
        if (!shown) {
          trace.failed('no_fill');
          finish(null);
        } else {
          final rewardedConfigured = ads.rewardedAdId?.isNotEmpty ?? false;
          trace.closed(earned: earned || !rewardedConfigured);
          finish(earned || !rewardedConfigured);
        }
      },
      onAdFailedToShow: () {
        final error = ads.lastAdError;
        trace.failed(
          error != null && error.startsWith('load') ? 'no_fill' : 'show_error',
          error: error,
        );
        finish(null);
      },
    ),
  );
  final watched = await completer.future;
  if (watched != null) {
    return watched ? AdUnlockResult.unlocked : AdUnlockResult.notFinished;
  }
  // No ad was shown: offline → ask to reconnect.
  if (!await _adNetworkReachable()) return AdUnlockResult.offline;
  return AdUnlockResult.unavailable;
}

Future<bool> _adNetworkReachable() async {
  try {
    final result = await InternetAddress.lookup(
      'googleads.g.doubleclick.net',
    ).timeout(const Duration(seconds: 3));
    return result.isNotEmpty && result.first.rawAddress.isNotEmpty;
  } catch (_) {
    return false;
  }
}

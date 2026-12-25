import 'package:aveditor/l10n/l10n_extensions.dart';
import 'package:aveditor/screens/paywall_screen.dart';
import 'package:aveditor/services/analytics_service.dart';
import 'package:aveditor/services/pro_service.dart';
import 'package:aveditor/theme/app_theme.dart';
import 'package:aveditor/utils/logged_snackbar.dart';
import 'package:aveditor/utils/platform_helper.dart';
import 'package:aveditor/widgets/premium_export_sheet.dart';
import 'package:flutter/material.dart';

enum _GateChoice { ad, subscribe }

/// Before a photo tool saves: Plus and up save right away (everyone on Mac,
/// which has no ads); free users pick
/// "watch an ad" (the default ad from server settings, shown in rotation by
/// share_lib's AdService) or "subscribe".
abstract final class PhotoSaveGate {
  /// Tests that only check the save itself skip the gate.
  @visibleForTesting
  static bool bypass = false;

  /// The last ad could not be loaded.
  static bool _missedAd = false;

  /// True when the save may go ahead.
  static Future<bool> pass(BuildContext context, {required String tool}) async {
    if (bypass) return true;
    // Mac (no ads): the photo tools are free for everyone.
    if (!PlatformHelper.supportsAds) return true;
    final pro = ProService.instance;
    if (pro.tier != PlanTier.free) return true;
    final analytics = AnalyticsService.instance;
    analytics.log('photo_save_gate_shown', {'tool': tool});
    final choice = await showModalBottomSheet<_GateChoice>(
      context: context,
      showDragHandle: true,
      backgroundColor: AppTheme.surface,
      builder: (_) => const _PhotoSaveGateSheet(),
    );
    if (!context.mounted || choice == null) {
      analytics.log('photo_save_gate_closed', {'tool': tool});
      return false;
    }
    analytics.log('photo_save_choice', {'tool': tool, 'choice': choice.name});
    final l10n = context.l10n;
    switch (choice) {
      case _GateChoice.ad:
        final result = await watchAdToUnlockEffect(placement: 'photo_save');
        if (!context.mounted) return false;
        switch (result) {
          case AdUnlockResult.unlocked:
            _missedAd = false;
            return true;
          case AdUnlockResult.notFinished:
            showLoggedSnackBar(context, l10n.photoSaveAdNotFinished);
            return false;
          case AdUnlockResult.unavailable:
            // The second miss in a row saves anyway: never blocked for long.
            if (_missedAd) {
              _missedAd = false;
              return true;
            }
            _missedAd = true;
            showLoggedSnackBar(context, l10n.premiumAdUnavailable);
            return false;
          case AdUnlockResult.offline:
            showLoggedSnackBar(context, l10n.adNeedsNetwork);
            return false;
        }
      case _GateChoice.subscribe:
        final active = await PaywallScreen.open(context, source: 'photo_save');
        return active && pro.tier != PlanTier.free;
    }
  }
}

class _PhotoSaveGateSheet extends StatelessWidget {
  const _PhotoSaveGateSheet();

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    return SafeArea(
      child: Padding(
        padding: const EdgeInsets.fromLTRB(
          AppSpace.page,
          0,
          AppSpace.page,
          AppSpace.l,
        ),
        child: Column(
          key: const Key('photo-save-gate'),
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Text(l10n.photoSaveGateTitle, style: AppType.title),
            const SizedBox(height: AppSpace.xs),
            Text(l10n.photoSaveGateBody, style: AppType.caption),
            const SizedBox(height: AppSpace.xl),
            SizedBox(
              height: 52,
              child: FilledButton.icon(
                key: const Key('photo-save-gate-ad'),
                onPressed: () => Navigator.of(context).pop(_GateChoice.ad),
                icon: const Icon(Icons.play_circle_outline_rounded),
                label: Text(l10n.photoSaveWithAd),
              ),
            ),
            const SizedBox(height: AppSpace.m),
            SizedBox(
              height: 52,
              child: OutlinedButton.icon(
                key: const Key('photo-save-gate-subscribe'),
                onPressed: () =>
                    Navigator.of(context).pop(_GateChoice.subscribe),
                icon: const Icon(Icons.workspace_premium_outlined),
                label: Text(l10n.photoSaveSubscribe),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

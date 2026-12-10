import 'package:aveditor/l10n/l10n_extensions.dart';
import 'package:aveditor/services/pro_service.dart';
import 'package:flutter/material.dart';
import 'package:url_launcher/url_launcher.dart';

/// Device / store names for the platform a subscription was bought on.
({String device, String store}) storeNamesFor(String platform) =>
    platform == 'ios'
    ? (device: 'iPhone', store: 'App Store')
    : (device: 'Android', store: 'Google Play');

/// Opens this store's subscription page, or explains that the subscription
/// lives on the other platform's store (only that store can change/cancel).
Future<void> openManageSubscription(BuildContext context) async {
  final pro = ProService.instance;
  final uri = pro.manageSubscriptionUri;
  if (uri != null) {
    final ok = await launchUrl(uri, mode: LaunchMode.externalApplication);
    if (ok || !context.mounted) return;
  }
  if (!context.mounted) return;
  final l10n = context.l10n;
  final names = storeNamesFor(pro.activePlatform ?? ProService.devicePlatform);
  await showDialog<void>(
    context: context,
    builder: (dialogContext) => AlertDialog(
      key: const Key('subscription-other-store-dialog'),
      title: Text(l10n.subscriptionOtherStoreTitle(names.device)),
      content: Text(l10n.subscriptionOtherStore(names.device, names.store)),
      actions: [
        TextButton(
          onPressed: () => Navigator.of(dialogContext).pop(),
          child: Text(MaterialLocalizations.of(dialogContext).okButtonLabel),
        ),
      ],
    ),
  );
}

import 'dart:async';

import 'package:aveditor/l10n/l10n_extensions.dart';
import 'package:aveditor/services/ai_run_payment.dart';
import 'package:aveditor/services/auto_caption_ad.dart';
import 'package:aveditor/services/credit_service.dart';
import 'package:aveditor/theme/app_theme.dart';
import 'package:aveditor/utils/platform_helper.dart';
import 'package:aveditor/widgets/auto_captions_sheet.dart';
import 'package:aveditor/widgets/sheet_body.dart';
import 'package:flutter/material.dart';

/// How to pay for an AI auto cut: an ad or credits. Opened by a tap on the AI
/// tile once the free run is used. Null when dismissed.
Future<AutoCaptionPayment?> showAiCutPaySheet(BuildContext context) {
  final credits = CreditService.instance;
  // The cost or the balance may have changed since the app started.
  unawaited(credits.refresh());
  if (PlatformHelper.supportsAds) preloadAutoCaptionAd();
  return showModalBottomSheet<AutoCaptionPayment>(
    context: context,
    showDragHandle: true,
    isScrollControlled: true,
    useSafeArea: true,
    builder: (sheetContext) {
      final l10n = sheetContext.l10n;
      return SheetBody(
        key: const Key('ai-cut-sheet'),
        title: l10n.autoCutAi,
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Text(
              l10n.autoCutAiHint,
              style: AppType.body.copyWith(color: AppTheme.muted),
            ),
            const SizedBox(height: 20),
            StatefulBuilder(
              builder: (context, setSheetState) => ListenableBuilder(
                listenable: credits,
                builder: (context, _) => Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: aiPayButtons(
                    context,
                    sheetContext,
                    keyPrefix: 'ai-cut',
                    labels: AiPayLabels(
                      watchAd: l10n.autoCutAiWatchAd,
                      subscribeToUse: l10n.autoCutAiSubscribeToUse,
                      subscribersOnly: l10n.autoCutAiSubscribersOnly,
                    ),
                    featureId: autoCutAiFeatureId,
                    units: 1,
                    adAllowed: true,
                    onStart: Navigator.of(sheetContext).pop,
                    // A free run starts at the tap, without this sheet.
                    freeRun: null,
                    onCreditsChanged: () => setSheetState(() {}),
                  ),
                ),
              ),
            ),
          ],
        ),
      );
    },
  );
}

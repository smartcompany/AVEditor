import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:aveditor/services/credit_service.dart';
import 'package:aveditor/widgets/premium_export_sheet.dart';
import 'package:flutter/foundation.dart';
import 'package:google_mobile_ads/google_mobile_ads.dart';
import 'package:http/http.dart' as http;

/// The ad shown before cloud auto captions.
///
/// `/api/settings` → `auto_subtitle_ads` names a key in `ref.{ios|android}`
/// (e.g. `reward_ad`). A key containing `reward` loads a rewarded ad
/// (captions only when the reward is earned); anything else an
/// interstitial. Without that setting, falls back to the app's normal
/// rotation ([watchAdToUnlockEffect]).
///
/// [onLoading] is called with true while the ad loads and false once it is
/// on screen or has failed, so the caller can show a spinner.
Future<AdUnlockResult> watchAutoCaptionAd({
  void Function(bool loading)? onLoading,
}) async {
  // Integration tests can't tap through a native full-screen ad.
  if (const bool.fromEnvironment('IT_SKIP_CAPTION_AD')) {
    return AdUnlockResult.unlocked;
  }
  onLoading?.call(true);
  final unit = await _autoCaptionAdUnit();
  if (unit == null) {
    debugPrint('[ads] auto_subtitle_ads missing — using default rotation');
    onLoading?.call(false);
    return watchAdToUnlockEffect();
  }
  final result = Completer<bool?>();
  var shown = false;
  var earned = false;
  void finish(bool? value) {
    onLoading?.call(false);
    if (!result.isCompleted) result.complete(value);
  }

  FullScreenContentCallback<T> callbacks<T extends Ad>() =>
      FullScreenContentCallback<T>(
        onAdShowedFullScreenContent: (_) {
          shown = true;
          onLoading?.call(false);
        },
        onAdDismissedFullScreenContent: (ad) {
          ad.dispose();
          finish(shown ? (unit.rewarded ? earned : true) : null);
        },
        onAdFailedToShowFullScreenContent: (ad, error) {
          ad.dispose();
          debugPrint('[ads] auto caption ad failed to show: $error');
          finish(null);
        },
      );

  if (unit.rewarded) {
    unawaited(
      RewardedAd.load(
        adUnitId: unit.id,
        request: const AdRequest(),
        rewardedAdLoadCallback: RewardedAdLoadCallback(
          onAdLoaded: (ad) {
            ad.fullScreenContentCallback = callbacks<RewardedAd>();
            ad.show(onUserEarnedReward: (_, _) => earned = true);
          },
          onAdFailedToLoad: (error) {
            debugPrint('[ads] auto caption rewarded load failed: $error');
            finish(null);
          },
        ),
      ),
    );
  } else {
    unawaited(
      InterstitialAd.load(
        adUnitId: unit.id,
        request: const AdRequest(),
        adLoadCallback: InterstitialAdLoadCallback(
          onAdLoaded: (ad) {
            ad.fullScreenContentCallback = callbacks<InterstitialAd>();
            ad.show();
          },
          onAdFailedToLoad: (error) {
            debugPrint('[ads] auto caption interstitial load failed: $error');
            finish(null);
          },
        ),
      ),
    );
  }

  final watched = await result.future.timeout(
    const Duration(minutes: 3),
    onTimeout: () => null,
  );
  if (watched != null) {
    return watched ? AdUnlockResult.unlocked : AdUnlockResult.notFinished;
  }
  // No ad shown: offline → ask to reconnect; online (no fill) → don't block.
  if (!await _reachable()) return AdUnlockResult.offline;
  return AdUnlockResult.unlocked;
}

Future<({String id, bool rewarded})?> _autoCaptionAdUnit() async {
  try {
    final res = await http
        .get(Uri.parse('${CreditService.baseUrl}/api/settings'))
        .timeout(const Duration(seconds: 6));
    if (res.statusCode != 200) return null;
    final data = jsonDecode(utf8.decode(res.bodyBytes));
    if (data is! Map) return null;
    final key = data['auto_subtitle_ads'];
    final ref = data['ref'];
    if (key is! String || key.trim().isEmpty || ref is! Map) return null;
    final platform = ref[Platform.isIOS ? 'ios' : 'android'];
    if (platform is! Map) return null;
    final id = platform[key.trim()];
    if (id is! String || id.trim().isEmpty) return null;
    return (id: id.trim(), rewarded: key.toLowerCase().contains('reward'));
  } catch (e) {
    debugPrint('[ads] settings fetch failed: $e');
    return null;
  }
}

Future<bool> _reachable() async {
  try {
    final r = await InternetAddress.lookup(
      'googleads.g.doubleclick.net',
    ).timeout(const Duration(seconds: 3));
    return r.isNotEmpty && r.first.rawAddress.isNotEmpty;
  } catch (_) {
    return false;
  }
}

import 'dart:async';
import 'dart:io';

import 'package:aveditor/services/ad_trace.dart';
import 'package:aveditor/widgets/premium_export_sheet.dart';
import 'package:flutter/foundation.dart';
import 'package:google_mobile_ads/google_mobile_ads.dart';
import 'package:share_lib/share_lib.dart';

typedef _AdUnit = ({String id, bool rewarded});

/// An ad loaded ahead of the tap ([preloadAutoCaptionAd]).
Future<Ad?>? _preloaded;
_AdUnit? _preloadedUnit;
DateTime? _preloadedAt;

/// Loads the auto captions ad in the background (call when the auto
/// captions sheet opens), so "자막 생성하는 동안 광고 시청" shows it at once
/// instead of fetching the settings and the ad after the tap. An unused ad
/// is kept for the next run (AdMob ads stay valid about an hour).
void preloadAutoCaptionAd() {
  if (const bool.fromEnvironment('IT_SKIP_CAPTION_AD')) return;
  final at = _preloadedAt;
  if (_preloaded != null &&
      at != null &&
      DateTime.now().difference(at) < const Duration(minutes: 50)) {
    return;
  }
  _discardPreloaded();
  _preloadedAt = DateTime.now();
  _preloaded = () async {
    final unit = await _autoCaptionAdUnit();
    if (unit == null) return null;
    _preloadedUnit = unit;
    return _loadAd(unit);
  }();
}

void _discardPreloaded() {
  final old = _preloaded;
  _preloaded = null;
  _preloadedUnit = null;
  _preloadedAt = null;
  unawaited(old?.then((ad) => ad?.dispose()));
}

/// The preloaded ad for [unit] (waiting for it if still loading), or null.
Future<Ad?> _takePreloaded(_AdUnit unit) async {
  final pending = _preloaded;
  final at = _preloadedAt;
  if (pending == null || at == null) return null;
  _preloaded = null;
  _preloadedAt = null;
  final ad = await pending;
  final sameUnit = _preloadedUnit?.id == unit.id;
  _preloadedUnit = null;
  if (ad == null) return null;
  if (!sameUnit ||
      DateTime.now().difference(at) > const Duration(minutes: 50)) {
    unawaited(ad.dispose());
    return null;
  }
  return ad;
}

Future<Ad?> _loadAd(_AdUnit unit) {
  final done = Completer<Ad?>();
  if (unit.rewarded) {
    RewardedAd.load(
      adUnitId: unit.id,
      request: const AdRequest(),
      rewardedAdLoadCallback: RewardedAdLoadCallback(
        onAdLoaded: done.complete,
        onAdFailedToLoad: (error) {
          debugPrint('[ads] auto caption rewarded load failed: $error');
          done.complete(null);
        },
      ),
    );
  } else {
    InterstitialAd.load(
      adUnitId: unit.id,
      request: const AdRequest(),
      adLoadCallback: InterstitialAdLoadCallback(
        onAdLoaded: done.complete,
        onAdFailedToLoad: (error) {
          debugPrint('[ads] auto caption interstitial load failed: $error');
          done.complete(null);
        },
      ),
    );
  }
  return done.future.timeout(
    const Duration(seconds: 20),
    onTimeout: () => null,
  );
}

/// The ad shown before cloud auto captions.
///
/// `/api/settings` → `auto_subtitle_ads` names a key in `ref.{ios|android}`
/// (e.g. `reward_ad`). A key containing `reward` loads a rewarded ad
/// (captions only when the reward is earned); anything else an
/// interstitial. Without that setting, falls back to the app's normal
/// rotation ([watchAdToUnlockEffect]).
///
/// [action] is the AI feature the ad pays for (its id on the server).
///
/// [onShown] fires when the ad covers the screen. [onEarned] fires as soon
/// as a rewarded ad grants its reward (often while its end card is still on
/// screen), so captions made meanwhile can be placed without waiting for
/// the ad to close.
Future<AdUnlockResult> watchAutoCaptionAd({
  required String action,
  VoidCallback? onShown,
  VoidCallback? onEarned,
}) async {
  // Integration tests can't tap through a native full-screen ad.
  if (const bool.fromEnvironment('IT_SKIP_CAPTION_AD')) {
    return AdUnlockResult.unlocked;
  }
  final unit = await _autoCaptionAdUnit();
  if (unit == null) {
    debugPrint('[ads] auto_subtitle_ads missing — using default rotation');
    final result = await watchAdToUnlockEffect(
      placement: 'auto_captions',
      action: action,
    );
    // Online but no ad: captions are never blocked by a missing ad.
    return result == AdUnlockResult.unavailable
        ? AdUnlockResult.unlocked
        : result;
  }
  final trace = AdTrace('auto_captions', action: action);
  final result = Completer<bool?>();
  var shown = false;
  var earned = false;
  void finish(bool? value) {
    if (!result.isCompleted) result.complete(value);
  }

  // A loaded ad can still fail to show; one more try with a fresh one.
  String? firstError;
  late final Future<void> Function() present;

  FullScreenContentCallback<T> callbacks<T extends Ad>() =>
      FullScreenContentCallback<T>(
        onAdShowedFullScreenContent: (_) {
          shown = true;
          trace.shown(
            unit.rewarded ? 'rewarded' : 'interstitial',
            error: firstError,
          );
          onShown?.call();
        },
        onAdDismissedFullScreenContent: (ad) {
          ad.dispose();
          trace.closed(earned: unit.rewarded ? earned : true);
          finish(shown ? (unit.rewarded ? earned : true) : null);
        },
        onAdFailedToShowFullScreenContent: (ad, error) {
          ad.dispose();
          debugPrint('[ads] auto caption ad failed to show: $error');
          if (firstError == null) {
            firstError = 'show:${error.code}';
            unawaited(present());
            return;
          }
          trace.failed('show_error', error: 'show:${error.code}');
          finish(null);
        },
      );

  present = () async {
    final ad = await _takePreloaded(unit) ?? await _loadAd(unit);
    if (ad is RewardedAd) {
      ad.onPaidEvent = trace.paid;
      ad.fullScreenContentCallback = callbacks<RewardedAd>();
      unawaited(
        ad.show(
          onUserEarnedReward: (_, _) {
            earned = true;
            onEarned?.call();
          },
        ),
      );
    } else if (ad is InterstitialAd) {
      ad.onPaidEvent = trace.paid;
      ad.fullScreenContentCallback = callbacks<InterstitialAd>();
      unawaited(ad.show());
    } else {
      trace.failed('no_fill', error: firstError);
      finish(null);
    }
    // Ready for the next run.
    preloadAutoCaptionAd();
  };
  await present();

  final watched = await result.future.timeout(
    const Duration(minutes: 3),
    onTimeout: () {
      trace.failed('timeout');
      return null;
    },
  );
  if (watched != null) {
    return watched ? AdUnlockResult.unlocked : AdUnlockResult.notFinished;
  }
  // No ad shown: offline → ask to reconnect; online (no fill) → don't block.
  if (!await _reachable()) {
    trace.failed('offline');
    return AdUnlockResult.offline;
  }
  return AdUnlockResult.unlocked;
}

/// The auto captions ad unit from `/api/settings`, which the app loads once
/// at start (share_lib `AdService.loadSettings()` keeps the response).
/// `auto_subtitle_ads` names a field in `ref.{ios|android}` holding the unit
/// id. Loaded here only if the startup fetch failed.
Future<_AdUnit?> _autoCaptionAdUnit() async {
  final ads = AdService.shared;
  if (ads.settings == null) await ads.loadSettings();
  final data = ads.settings;
  if (data == null) return null;
  final key = data['auto_subtitle_ads'];
  final ref = data['ref'];
  if (key is! String || key.trim().isEmpty || ref is! Map) return null;
  final platform = ref[Platform.isIOS ? 'ios' : 'android'];
  if (platform is! Map) return null;
  final id = platform[key.trim()];
  if (id is! String || id.trim().isEmpty) return null;
  return (id: id.trim(), rewarded: key.toLowerCase().contains('reward'));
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

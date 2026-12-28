import 'dart:async';

import 'package:aveditor/services/ai_retry_pass.dart';
import 'package:aveditor/services/auto_caption_ad.dart';
import 'package:aveditor/services/first_free_run.dart';
import 'package:aveditor/widgets/premium_export_sheet.dart';
import 'package:flutter/foundation.dart';

/// How a run of an AI feature is paid for. Names are sent to the server.
enum AutoCaptionPayment {
  ad,
  credits,

  /// Free retry after an ad run that gave nothing.
  pass,

  /// The feature's first run on this phone.
  free,
}

/// The ad that plays while the AI works.
class AiRunAd {
  /// Paid another way: nothing to wait for.
  AiRunAd.none() {
    _unlocked.complete(AdUnlockResult.unlocked);
    _closed.complete();
  }

  /// Shows the ad for [action] (the feature's id on the server) at once.
  AiRunAd.watch({required String action}) {
    unawaited(
      watchAutoCaptionAd(
            action: action,
            onShown: () {
              if (!_shown.isCompleted) _shown.complete();
            },
            onEarned: () => _unlock(AdUnlockResult.unlocked),
          )
          .then(_unlock)
          .catchError((Object e) {
            debugPrint('[AiRunAd] ad failed: $e');
            _unlock(AdUnlockResult.unlocked);
          })
          .whenComplete(_closed.complete),
    );
  }

  /// Tests end it themselves with [debugClose].
  @visibleForTesting
  AiRunAd.manual() {
    _shown.complete();
  }

  @visibleForTesting
  void debugClose(AdUnlockResult result) {
    _unlock(result);
    _closed.complete();
  }

  final _unlocked = Completer<AdUnlockResult>();
  final _shown = Completer<void>();
  final _closed = Completer<void>();

  void _unlock(AdUnlockResult result) {
    if (!_unlocked.isCompleted) _unlocked.complete(result);
  }

  /// At the reward, or when the ad ends or can't be shown.
  Future<AdUnlockResult> get unlocked => _unlocked.future;

  /// The ad covers the screen.
  Future<void> get shown => _shown.future;

  /// The ad is off the screen.
  Future<void> get closed => _closed.future;

  /// The ad was watched already. False while it still plays.
  Future<bool> get isWatched async =>
      _unlocked.isCompleted && await unlocked == AdUnlockResult.unlocked;
}

/// After a run paid with [payment] that gave nothing: keeps a free run when
/// something was paid for it, so the next try costs nothing. Returns whether
/// one is kept.
///
/// A free run that itself ends with recognition finding nothing usable
/// ([recognized], e.g. captions for music) is used up, never granted again:
/// otherwise one payment let the same clip be re-sent forever at our API
/// cost. Credits are refunded by the server only when recognition itself
/// failed.
Future<bool> keepAiRun({
  required AutoCaptionPayment payment,
  required AiRunAd ad,
  required FirstFreeRun firstRun,
  required AiRetryPass pass,
  bool recognized = false,
}) async {
  switch (payment) {
    case AutoCaptionPayment.free:
      // Nothing was given for it, so there is nothing to say is kept.
      await firstRun.failed();
      return false;
    case AutoCaptionPayment.pass:
      if (!recognized) return pass.failed();
      await pass.use();
      return false;
    case AutoCaptionPayment.credits:
      if (!recognized) return false; // refunded by the server
      await pass.grant();
      return true;
    case AutoCaptionPayment.ad:
      if (!await ad.isWatched) return false;
      await pass.grant();
      return true;
  }
}

import 'package:flutter/foundation.dart';
import 'package:in_app_review/in_app_review.dart';
import 'package:shared_preferences/shared_preferences.dart';

/// Asks the store for its own rating dialog (App Store / Google Play) when the
/// share page of a finished export closes, from the very first export on.
///
/// No question of ours comes first: the store decides whether its dialog
/// appears and never says so, which left our button looking dead. Both stores
/// also ask apps not to put one in front. At most one request every
/// [cooldown].
class ReviewPromptService {
  ReviewPromptService._();

  static final ReviewPromptService instance = ReviewPromptService._();

  static const cooldown = Duration(days: 90);

  static const _lastPromptMsKey = 'review_last_prompt_ms';

  final InAppReview _review = InAppReview.instance;

  /// Safe to call often.
  Future<void> maybeAsk() async {
    if (!await _isEligible()) return;
    try {
      if (!await _review.isAvailable()) {
        debugPrint('[ReviewPrompt] in-app review unavailable');
        return;
      }
      await _markPrompted();
      await _review.requestReview();
      debugPrint('[ReviewPrompt] requestReview called');
    } catch (error, stack) {
      debugPrint('[ReviewPrompt] requestReview failed: $error\n$stack');
    }
  }

  Future<bool> _isEligible() async {
    final prefs = await SharedPreferences.getInstance();
    final lastPrompt = prefs.getInt(_lastPromptMsKey);
    if (lastPrompt == null) return true;
    final elapsed = DateTime.now().millisecondsSinceEpoch - lastPrompt;
    if (elapsed >= cooldown.inMilliseconds) return true;
    debugPrint('[ReviewPrompt] cooldown active');
    return false;
  }

  Future<void> _markPrompted() async {
    final prefs = await SharedPreferences.getInstance();
    await prefs.setInt(_lastPromptMsKey, DateTime.now().millisecondsSinceEpoch);
  }
}

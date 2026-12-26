import 'package:aveditor/services/auto_caption_pass.dart';
import 'package:aveditor/utils/platform_helper.dart';
import 'package:shared_preferences/shared_preferences.dart';

/// The first AI captions on a phone need no ad: people see the result before
/// they are asked for anything. Over once captions were made, or after
/// [_maxTries] runs that gave none, so one phone cannot send videos to the
/// paid AI for free again and again.
class FirstFreeCaptions {
  FirstFreeCaptions._();

  static final FirstFreeCaptions shared = FirstFreeCaptions._();

  static const _maxTries = 3;
  static const _triesKey = 'auto_captions_first_free_tries';

  Future<int> _left() async =>
      (await SharedPreferences.getInstance()).getInt(_triesKey) ?? _maxTries;

  /// Phones only: on the Mac AI is for subscribers.
  Future<bool> has() async => PlatformHelper.supportsAds && await _left() > 0;

  /// Captions were made, paid in any way.
  Future<void> use() async =>
      (await SharedPreferences.getInstance()).setInt(_triesKey, 0);

  /// The free run gave no captions.
  Future<void> failed() async {
    final left = await _left() - 1;
    await (await SharedPreferences.getInstance()).setInt(
      _triesKey,
      left < 0 ? 0 : left,
    );
  }
}

/// A run that asks for neither an ad nor credits.
enum FreeCaptionsRun {
  /// An earlier ad gave no captions ([AutoCaptionPass]).
  retry,

  /// [FirstFreeCaptions].
  first;

  /// The one to offer now. What an ad already paid for goes first.
  static Future<FreeCaptionsRun?> next() async {
    if (await AutoCaptionPass.has()) return retry;
    if (await FirstFreeCaptions.shared.has()) return first;
    return null;
  }
}

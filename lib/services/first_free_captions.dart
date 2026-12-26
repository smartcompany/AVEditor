import 'package:aveditor/services/auto_caption_pass.dart';
import 'package:aveditor/services/device_store.dart';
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

  Future<int> _left() async {
    final here = (await SharedPreferences.getInstance()).getInt(_triesKey);
    if (here != null) return here;
    // Deleting the app does not bring the free run back.
    final kept = await DeviceStore.shared.read(DeviceStore.firstFreeTries);
    return int.tryParse(kept ?? '') ?? _maxTries;
  }

  Future<void> _setLeft(int left) async {
    await (await SharedPreferences.getInstance()).setInt(_triesKey, left);
    await DeviceStore.shared.write(DeviceStore.firstFreeTries, '$left');
  }

  /// Phones only: on the Mac AI is for subscribers.
  Future<bool> has() async => PlatformHelper.supportsAds && await _left() > 0;

  /// Captions were made, paid in any way.
  Future<void> use() => _setLeft(0);

  /// The free run gave no captions.
  Future<void> failed() async {
    final left = await _left() - 1;
    await _setLeft(left < 0 ? 0 : left);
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

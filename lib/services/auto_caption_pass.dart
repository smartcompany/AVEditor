import 'package:shared_preferences/shared_preferences.dart';

/// A free auto captions run, earned when the user watched the ad but got no
/// captions (no speech found, or network / server trouble). The next run
/// skips the ad. At most one pass on the device, no expiry.
///
/// A run with the pass is never rewarded with a new pass: if recognition
/// ran and found no speech (e.g. a music video) the pass is used up, so one
/// ad buys at most one extra API call. Failures before recognition keep it
/// for at most [_maxTries] runs.
class AutoCaptionPass {
  AutoCaptionPass._();

  static const _maxTries = 2;
  static const _triesKey = 'auto_captions_free_pass_tries';

  /// Before tries were counted: a plain flag (worth one try).
  static const _legacyKey = 'auto_captions_free_pass';

  static Future<int> _tries(SharedPreferences prefs) async {
    final tries = prefs.getInt(_triesKey) ?? 0;
    if (tries > 0) return tries;
    return prefs.getBool(_legacyKey) == true ? 1 : 0;
  }

  static Future<bool> has() async =>
      await _tries(await SharedPreferences.getInstance()) > 0;

  static Future<void> grant() async {
    final prefs = await SharedPreferences.getInstance();
    await prefs.remove(_legacyKey);
    await prefs.setInt(_triesKey, _maxTries);
  }

  /// A run with the pass succeeded, or recognition ran on it: used up.
  static Future<void> use() async {
    final prefs = await SharedPreferences.getInstance();
    await prefs.remove(_legacyKey);
    await prefs.remove(_triesKey);
  }

  /// A run with the pass failed before recognition ran (network etc.).
  /// Returns whether the pass is still there.
  static Future<bool> failed() async {
    final prefs = await SharedPreferences.getInstance();
    final left = await _tries(prefs) - 1;
    await prefs.remove(_legacyKey);
    if (left <= 0) {
      await prefs.remove(_triesKey);
      return false;
    }
    await prefs.setInt(_triesKey, left);
    return true;
  }
}

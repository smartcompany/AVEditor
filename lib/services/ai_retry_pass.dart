import 'package:shared_preferences/shared_preferences.dart';

/// A free run of an AI feature, earned when the user watched the ad but got
/// nothing (no speech found, or network / server trouble). The next run
/// skips the ad. At most one pass per feature on the device, no expiry.
///
/// A run with the pass is never rewarded with a new pass: if recognition
/// ran and found no speech (e.g. a music video) the pass is used up, so one
/// ad buys at most one extra API call. Failures before recognition keep it
/// for at most [_maxTries] runs.
class AiRetryPass {
  AiRetryPass._(this._triesKey, {String? legacyKey}) : _legacyKey = legacyKey;

  static final AiRetryPass captions = AiRetryPass._(
    'auto_captions_free_pass_tries',
    legacyKey: 'auto_captions_free_pass',
  );
  static final AiRetryPass autoCut = AiRetryPass._('auto_cut_ai_pass_tries');
  static final AiRetryPass allInOne = AiRetryPass._('all_in_one_pass_tries');

  static const _maxTries = 2;
  final String _triesKey;

  /// Before tries were counted: a plain flag (worth one try).
  final String? _legacyKey;

  Future<int> _tries(SharedPreferences prefs) async {
    final tries = prefs.getInt(_triesKey) ?? 0;
    if (tries > 0) return tries;
    final legacy = _legacyKey;
    return legacy != null && prefs.getBool(legacy) == true ? 1 : 0;
  }

  Future<void> _forgetLegacy(SharedPreferences prefs) async {
    if (_legacyKey case final key?) await prefs.remove(key);
  }

  Future<bool> has() async =>
      await _tries(await SharedPreferences.getInstance()) > 0;

  Future<void> grant() async {
    final prefs = await SharedPreferences.getInstance();
    await _forgetLegacy(prefs);
    await prefs.setInt(_triesKey, _maxTries);
  }

  /// A run with the pass succeeded, or recognition ran on it: used up.
  Future<void> use() async {
    final prefs = await SharedPreferences.getInstance();
    await _forgetLegacy(prefs);
    await prefs.remove(_triesKey);
  }

  /// A run with the pass failed before recognition ran (network etc.).
  /// Returns whether the pass is still there.
  Future<bool> failed() async {
    final prefs = await SharedPreferences.getInstance();
    final left = await _tries(prefs) - 1;
    await _forgetLegacy(prefs);
    if (left <= 0) {
      await prefs.remove(_triesKey);
      return false;
    }
    await prefs.setInt(_triesKey, left);
    return true;
  }
}

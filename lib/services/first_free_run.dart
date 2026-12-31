import 'package:aveditor/services/ai_retry_pass.dart';
import 'package:aveditor/services/credit_service.dart';
import 'package:aveditor/services/device_store.dart';
import 'package:aveditor/utils/platform_helper.dart';
import 'package:shared_preferences/shared_preferences.dart';

/// The first run of an AI feature on a phone needs no ad: people see the
/// result before they are asked for anything. Over once it gave one, or after
/// [_maxTries] runs that gave none, so one phone cannot send videos to the
/// paid AI for free again and again.
class FirstFreeRun {
  FirstFreeRun._(this._triesKey, this._deviceKey);

  static final FirstFreeRun captions = FirstFreeRun._(
    'auto_captions_first_free_tries',
    DeviceStore.firstFreeTries,
  );
  static final FirstFreeRun autoCut = FirstFreeRun._(
    'auto_cut_ai_first_free_tries',
    DeviceStore.firstFreeAutoCutTries,
  );
  static final FirstFreeRun allInOne = FirstFreeRun._(
    'all_in_one_first_free_tries',
    DeviceStore.firstFreeAllInOneTries,
  );

  static const _maxTries = 3;

  final String _triesKey;

  /// Key in [DeviceStore].
  final String _deviceKey;

  Future<int> _left() async {
    final here = (await SharedPreferences.getInstance()).getInt(_triesKey);
    if (here != null) return here;
    // Deleting the app does not bring the free run back.
    final kept = await DeviceStore.shared.read(_deviceKey);
    return int.tryParse(kept ?? '') ?? _maxTries;
  }

  Future<void> _setLeft(int left) async {
    await (await SharedPreferences.getInstance()).setInt(_triesKey, left);
    await DeviceStore.shared.write(_deviceKey, '$left');
  }

  /// Phones only: on the Mac AI is for subscribers.
  Future<bool> has() async => PlatformHelper.supportsAds && await _left() > 0;

  /// The feature gave a result, paid in any way.
  Future<void> use() => _setLeft(0);

  /// The free run gave nothing.
  Future<void> failed() async {
    final left = await _left() - 1;
    await _setLeft(left < 0 ? 0 : left);
  }
}

/// A run that asks for neither an ad nor credits.
enum FreeAiRun {
  /// An earlier ad gave nothing ([AiRetryPass]).
  retry,

  /// [FirstFreeRun].
  first;

  /// The one to offer now. What an ad already paid for goes first.
  static Future<FreeAiRun?> next(
    FirstFreeRun firstRun,
    AiRetryPass pass,
  ) async {
    if (await pass.has()) return retry;
    if (await firstRun.has()) {
      // A new install does not know yet what the phone has used before.
      await CreditService.instance.ensureInitialized();
      if (await firstRun.has()) return first;
    }
    return null;
  }
}

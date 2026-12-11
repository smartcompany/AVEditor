import 'package:shared_preferences/shared_preferences.dart';

/// A free auto captions run, earned when the user watched the ad but got no
/// captions (server trouble or no speech found). The next run skips the ad.
/// Kept on the device, at most one, no expiry; it is used up only when a run
/// with it succeeds.
class AutoCaptionPass {
  AutoCaptionPass._();

  static const _key = 'auto_captions_free_pass';

  static Future<bool> has() async =>
      (await SharedPreferences.getInstance()).getBool(_key) ?? false;

  static Future<void> grant() async =>
      (await SharedPreferences.getInstance()).setBool(_key, true);

  static Future<void> use() async =>
      (await SharedPreferences.getInstance()).remove(_key);
}

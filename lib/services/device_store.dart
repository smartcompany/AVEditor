import 'package:aveditor/utils/platform_helper.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';

/// Knows the phone again after the app was deleted, so a new install is not
/// taken for a new phone. The iPhone keeps values for it (the keychain).
/// Android wipes all of an app's storage with it, but has an id of its own
/// ([phoneId]); the server keeps the rest by that id. On the Mac nothing is
/// given per device.
class DeviceStore {
  DeviceStore._();

  static final DeviceStore shared = DeviceStore._();

  static const installId = 'device_install_id';
  static const firstFreeTries = 'device_first_free_tries';
  static const firstFreeAutoCutTries = 'device_first_free_auto_cut_tries';
  static const firstFreeAllInOneTries = 'device_first_free_all_in_one_tries';

  static const channel = MethodChannel('aveditor/device_id');

  static const _storage = FlutterSecureStorage(
    iOptions: IOSOptions(
      accountName: 'aveditor_device',
      // Not carried to another phone.
      accessibility: KeychainAccessibility.first_unlock_this_device,
    ),
  );

  /// Tests run on a computer.
  @visibleForTesting
  static bool? debugKeeps;

  @visibleForTesting
  static bool? debugHasPhoneId;

  bool get _keeps =>
      debugKeeps ?? (PlatformHelper.isMobile && PlatformHelper.isApple);

  /// Android: the phone's own id for this app; null elsewhere or when the
  /// phone has none.
  Future<String?> phoneId() async {
    if (!(debugHasPhoneId ??
        (PlatformHelper.isMobile && !PlatformHelper.isApple))) {
      return null;
    }
    try {
      return await channel.invokeMethod<String>('get');
    } catch (error) {
      debugPrint('[DeviceStore] no phone id: $error');
      return null;
    }
  }

  Future<String?> read(String key) async {
    if (!_keeps) return null;
    try {
      return await _storage.read(key: key);
    } catch (error) {
      debugPrint('[DeviceStore] read $key failed: $error');
      return null;
    }
  }

  Future<void> write(String key, String value) async {
    if (!_keeps) return;
    try {
      await _storage.write(key: key, value: value);
    } catch (error) {
      debugPrint('[DeviceStore] write $key failed: $error');
    }
  }
}

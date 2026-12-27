import 'package:aveditor/services/analytics_service.dart';
import 'package:aveditor/services/credit_service.dart';
import 'package:aveditor/services/device_store.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  test('credits asked for during the first start wait for the id', () async {
    SharedPreferences.setMockInitialValues({});
    DeviceStore.debugKeeps = true;
    addTearDown(() => DeviceStore.debugKeeps = null);
    // A slow phone: the keychain takes a moment to answer.
    const keychain = MethodChannel(
      'plugins.it_nomads.com/flutter_secure_storage',
    );
    final messenger =
        TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger;
    messenger.setMockMethodCallHandler(keychain, (_) async {
      await Future<void>.delayed(const Duration(milliseconds: 50));
      return null;
    });
    addTearDown(() => messenger.setMockMethodCallHandler(keychain, null));

    final start = AnalyticsService.instance.init();
    final key = await CreditService.instance.deviceKey();
    await start;
    expect(key, AnalyticsService.instance.installId);
  });
}

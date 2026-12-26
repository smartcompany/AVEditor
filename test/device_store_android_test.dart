import 'package:aveditor/services/analytics_service.dart';
import 'package:aveditor/services/device_store.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';

void main() {
  final binding = TestWidgetsFlutterBinding.ensureInitialized();

  test('a new install on Android goes by the phone\'s own id', () async {
    SharedPreferences.setMockInitialValues({});
    DeviceStore.debugHasPhoneId = true;
    addTearDown(() => DeviceStore.debugHasPhoneId = null);
    binding.defaultBinaryMessenger.setMockMethodCallHandler(
      DeviceStore.channel,
      (_) async => 'phone-id',
    );
    await AnalyticsService.instance.init();
    expect(AnalyticsService.instance.installId, 'phone-id');
  });
}

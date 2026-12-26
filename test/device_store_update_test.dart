import 'package:aveditor/services/analytics_service.dart';
import 'package:aveditor/services/device_store.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  test('an updated app keeps its id and hands it to the phone', () async {
    FlutterSecureStorage.setMockInitialValues({});
    SharedPreferences.setMockInitialValues({
      'analytics_install_id': 'old-user-0001',
    });
    DeviceStore.debugKeeps = true;
    addTearDown(() => DeviceStore.debugKeeps = null);
    await AnalyticsService.instance.init();
    expect(AnalyticsService.instance.installId, 'old-user-0001');
    expect(
      await DeviceStore.shared.read(DeviceStore.installId),
      'old-user-0001',
    );
  });
}

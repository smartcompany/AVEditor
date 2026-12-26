import 'package:aveditor/services/analytics_service.dart';
import 'package:aveditor/services/device_store.dart';
import 'package:aveditor/services/first_free_captions.dart';
import 'package:aveditor/utils/platform_helper.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';

/// Deleting the app empties SharedPreferences; the keychain stays.
void deleteApp() => SharedPreferences.setMockInitialValues({});

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  setUp(() {
    FlutterSecureStorage.setMockInitialValues({});
    deleteApp();
    DeviceStore.debugKeeps = true;
    PlatformHelper.debugSupportsAds = true;
    addTearDown(() {
      DeviceStore.debugKeeps = null;
      PlatformHelper.debugSupportsAds = null;
    });
  });

  test('the free captions do not come back with a new install', () async {
    final first = FirstFreeCaptions.shared;
    expect(await first.has(), isTrue);
    await first.failed();
    deleteApp();
    expect(await first.has(), isTrue, reason: 'two tries left');
    await first.use();
    deleteApp();
    expect(await first.has(), isFalse);
  });

  test('where nothing is kept a new install starts over', () async {
    DeviceStore.debugKeeps = false;
    await FirstFreeCaptions.shared.use();
    deleteApp();
    expect(await FirstFreeCaptions.shared.has(), isTrue);
  });

  test('a new install takes the id the phone kept', () async {
    await DeviceStore.shared.write(DeviceStore.installId, 'kept-id-0001');
    // Once per process: the service is a singleton.
    await AnalyticsService.instance.init();
    expect(AnalyticsService.instance.installId, 'kept-id-0001');
    final prefs = await SharedPreferences.getInstance();
    expect(prefs.getString('analytics_install_id'), 'kept-id-0001');
  });
}

import 'dart:convert';

import 'package:aveditor/services/credit_service.dart';
import 'package:aveditor/services/device_store.dart';
import 'package:aveditor/services/first_free_run.dart';
import 'package:aveditor/utils/platform_helper.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:shared_preferences/shared_preferences.dart';

void main() {
  final binding = TestWidgetsFlutterBinding.ensureInitialized();

  test('Android: an updated app keeps its key and names the phone; a free '
      'run used before is not offered again', () async {
    SharedPreferences.setMockInitialValues({
      'analytics_install_id': 'old-user-0001',
    });
    DeviceStore.debugHasPhoneId = true;
    PlatformHelper.debugSupportsAds = true;
    binding.defaultBinaryMessenger.setMockMethodCallHandler(
      DeviceStore.channel,
      (_) async => 'phone-id',
    );
    addTearDown(() {
      DeviceStore.debugHasPhoneId = null;
      PlatformHelper.debugSupportsAds = null;
    });
    Object? sent;
    await http.runWithClient(
      CreditService.instance.bootstrap,
      () => MockClient((request) async {
        sent = jsonDecode(request.body);
        return http.Response('{"freeCaptionsUsed":true}', 200);
      }),
    );
    expect(sent, {
      'deviceKey': 'old-user-0001',
      'phoneId': 'phone-id',
      'utcOffset': DateTime.now().timeZoneOffset.inMinutes,
    });
    expect(await FirstFreeRun.captions.has(), isFalse);
  });
}

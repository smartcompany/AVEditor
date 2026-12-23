import 'package:aveditor/services/daily_free_export_service.dart';
import 'package:aveditor/utils/platform_helper.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';

void main() {
  final service = DailyFreeExportService.instance;

  setUp(() {
    SharedPreferences.setMockInitialValues({});
    PlatformHelper.debugSupportsAds = false;
  });
  tearDown(() {
    PlatformHelper.debugSupportsAds = null;
    service.now = DateTime.now;
  });

  test('once a day: used today, free again tomorrow', () async {
    service.now = () => DateTime(2026, 12, 23, 23, 50);
    expect(await service.isAvailable(), isTrue);
    await service.markUsed();
    expect(await service.isAvailable(), isFalse);
    service.now = () => DateTime(2026, 12, 24, 0, 5);
    expect(await service.isAvailable(), isTrue);
  });

  test('never offered where ads unlock effects', () async {
    PlatformHelper.debugSupportsAds = true;
    expect(await service.isAvailable(), isFalse);
  });
}

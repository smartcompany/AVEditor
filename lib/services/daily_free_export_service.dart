import 'package:aveditor/utils/platform_helper.dart';
import 'package:flutter/foundation.dart';
import 'package:shared_preferences/shared_preferences.dart';

/// Where there are no ads (Mac), one export a day may keep paid effects for
/// free. The day counts only once that export has finished.
class DailyFreeExportService {
  DailyFreeExportService._();

  static final DailyFreeExportService instance = DailyFreeExportService._();

  static const _prefKey = 'daily_free_export_day';

  @visibleForTesting
  DateTime Function() now = DateTime.now;

  String _today() {
    final d = now();
    final mm = d.month.toString().padLeft(2, '0');
    final dd = d.day.toString().padLeft(2, '0');
    return '${d.year}-$mm-$dd';
  }

  /// Only offered where ads cannot unlock effects.
  bool get applies => !PlatformHelper.supportsAds;

  Future<bool> isAvailable() async {
    if (!applies) return false;
    final prefs = await SharedPreferences.getInstance();
    return prefs.getString(_prefKey) != _today();
  }

  Future<void> markUsed() async {
    final prefs = await SharedPreferences.getInstance();
    await prefs.setString(_prefKey, _today());
  }
}

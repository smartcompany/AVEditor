import 'dart:async';

import 'package:aveditor/services/analytics_service.dart';
import 'package:aveditor/services/credit_service.dart';
import 'package:aveditor/services/experiment_service.dart';
import 'package:flutter/foundation.dart';
import 'package:share_lib/share_lib.dart';

/// What is fetched at the app start: the server's settings, which nothing on
/// Home waits for, and, only while there are A/B tests, which of their screens
/// this device gets. The latter are kept, so only the first start with a new test
/// waits for the server, behind the splash. Everything else is fetched by the
/// screen that needs it.
class StartupService {
  StartupService({
    AdService? ads,
    ExperimentService? experiments,
    bool? hasTests,
  }) : _ads = ads ?? AdService.shared,
       _experiments = experiments ?? ExperimentService.shared,
       _hasTests = hasTests ?? ExperimentService.variants.isNotEmpty;

  static final StartupService shared = StartupService();

  /// Without a network the app still opens: projects are on the phone.
  static const _maxWait = Duration(seconds: 5);

  final AdService _ads;
  final ExperimentService _experiments;
  final bool _hasTests;

  /// Home can be shown.
  bool get isReady => _isReady;
  var _isReady = false;

  final _watch = Stopwatch();

  /// Completes when Home can be shown. The first call starts it: as early as
  /// possible, next to everything else the app does before its first screen.
  /// Never fails: the app would stay on its splash.
  late final Future<void> ready = _start()
      .catchError((Object error) => debugPrint('[Startup] failed: $error'))
      .whenComplete(() => _isReady = true);

  /// Whether there are ads, by the fetched settings.
  Future<bool> get hasAds => _fetchedSettings;

  late final Future<bool> _fetchedSettings = _fetchSettings();

  Future<void> _start() async {
    _watch.start();
    // Nobody waits for them here: a failure is no crash.
    _fetchedSettings.ignore();
    if (!_hasTests) return;
    final kept = await _experiments.restore().catchError((Object error) {
      debugPrint('[Startup] kept A/B screens unreadable: $error');
      return false;
    });
    final fetched = _experiments.refresh();
    if (kept) return;
    await fetched.timeout(_maxWait, onTimeout: () {});
  }

  Future<bool> _fetchSettings() {
    _ads.setBaseUrl(CreditService.baseUrl);
    return _ads.loadSettings();
  }

  /// How long it took until Home was there. Call it after the first frame.
  void report() {
    _watch.stop();
    AnalyticsService.instance.log('startup_loaded', {
      'ms': _watch.elapsedMilliseconds,
    });
  }
}

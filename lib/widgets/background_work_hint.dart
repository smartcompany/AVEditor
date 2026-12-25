import 'dart:io';

import 'package:aveditor/l10n/app_localizations.dart';
import 'package:aveditor/theme/app_theme.dart';
import 'package:flutter/material.dart';

/// What the user can do while an export or upload runs without stopping it.
enum BackgroundWorkReach {
  /// Android and Mac: goes on whatever the user does.
  always,

  /// iOS 26+: goes on in other apps; a locked iPhone may pause it.
  unlocked,

  /// Earlier iOS: only a short grace period outside the app.
  inApp;

  /// [osVersion] is [Platform.operatingSystemVersion]: "Version 26.3 (Build …)".
  static BackgroundWorkReach of({
    required bool isIOS,
    required String osVersion,
  }) {
    if (!isIOS) return always;
    final major = RegExp(r'\d+').firstMatch(osVersion)?.group(0);
    if (major == null) return inApp;
    return int.parse(major) >= 26 ? unlocked : inApp;
  }
}

/// One line under a running export or upload: other apps are fine, locking
/// the phone may not be.
class BackgroundWorkHint extends StatelessWidget {
  const BackgroundWorkHint({super.key});

  /// Tests run on a Mac host: set to see another phone's text.
  @visibleForTesting
  static BackgroundWorkReach? debugReach;

  static final BackgroundWorkReach _reach = BackgroundWorkReach.of(
    isIOS: Platform.isIOS,
    osVersion: Platform.operatingSystemVersion,
  );

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    return Text(
      switch (debugReach ?? _reach) {
        BackgroundWorkReach.always => l10n.backgroundWorkHintAlways,
        BackgroundWorkReach.unlocked => l10n.backgroundWorkHintUnlocked,
        BackgroundWorkReach.inApp => l10n.backgroundWorkHintInApp,
      },
      textAlign: TextAlign.center,
      style: AppType.caption,
    );
  }
}

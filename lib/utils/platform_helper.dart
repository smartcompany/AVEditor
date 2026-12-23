import 'dart:io';

import 'package:flutter/foundation.dart';

class PlatformHelper {
  static bool get isMobile => Platform.isIOS || Platform.isAndroid;

  static bool get isDesktop => Platform.isMacOS;

  /// iPhone and Mac: one App Store record, StoreKit, the Apple native engine.
  static bool get isApple => Platform.isIOS || Platform.isMacOS;

  /// Store name the server knows: `ios` (App Store, Mac too) / `android`.
  static String get storePlatform => isApple ? 'ios' : 'android';

  static bool get supportsCamera => isMobile;

  /// "Pick media" entry points. On Mac they open the Finder file panel
  /// (GalleryPickerScreen.usesFilePanel), so no separate file button.
  static bool get supportsGallery => isMobile || Platform.isMacOS;

  /// Separate "files" button: none now — Mac picks files from the gallery
  /// entry points above.
  static bool get supportsFilePicker => false;

  /// Rewarded ads (AdMob): phones only. On Mac, paid looks and AI captions
  /// unlock by subscription or credits.
  static bool get supportsAds => debugSupportsAds ?? isMobile;

  /// Tests run on a Mac host: set to check the phone (true) or Mac (false)
  /// ad UI. Null in the app.
  @visibleForTesting
  static bool? debugSupportsAds;

  /// Hand-off to other apps (Instagram, TikTok, KakaoTalk…): phones only.
  static bool get supportsShareApps => isMobile;
}

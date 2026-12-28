import 'dart:io';

import 'package:flutter/services.dart';

/// Saves a sound file where the phone's music apps and file pickers look.
class SoundSaveService {
  SoundSaveService._();

  static final SoundSaveService shared = SoundSaveService._();

  static const _channel = MethodChannel('aveditor/media_share');

  /// Android 10 and later: the Music folder, which needs no permission.
  /// False where there is no such folder for apps (iPhone, older Android).
  Future<bool> saveToMusicFolder(String path) async {
    if (!Platform.isAndroid) return false;
    return await _channel.invokeMethod<bool>('saveSound', {'path': path}) ??
        false;
  }
}

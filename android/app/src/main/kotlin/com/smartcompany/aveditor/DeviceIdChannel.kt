package com.smartcompany.aveditor

import android.annotation.SuppressLint
import android.content.Context
import android.provider.Settings
import io.flutter.embedding.engine.FlutterEngine
import io.flutter.plugin.common.MethodChannel
import java.security.MessageDigest

/// An id that stays the same when the app is deleted and installed again
/// (lib/services/device_store.dart). ANDROID_ID differs per app signing key;
/// only a one-way code made from it leaves this file.
object DeviceIdChannel {
  private const val CHANNEL = "aveditor/device_id"

  /// Some old phones all report this one.
  private const val SHARED_ID = "9774d56d682e549c"

  fun register(engine: FlutterEngine, context: Context) {
    val app = context.applicationContext
    MethodChannel(engine.dartExecutor.binaryMessenger, CHANNEL).setMethodCallHandler { call, result ->
      when (call.method) {
        "get" -> result.success(phoneId(app))
        else -> result.notImplemented()
      }
    }
  }

  @SuppressLint("HardwareIds")
  private fun phoneId(context: Context): String? {
    val id = Settings.Secure.getString(context.contentResolver, Settings.Secure.ANDROID_ID)
    if (id.isNullOrBlank() || id == SHARED_ID) return null
    val hash = MessageDigest.getInstance("SHA-256").digest("aveditor:$id".toByteArray())
    return hash.take(16).joinToString("") { "%02x".format(it) }
  }
}

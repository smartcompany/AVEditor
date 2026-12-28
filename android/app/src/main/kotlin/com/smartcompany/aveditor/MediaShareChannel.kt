package com.smartcompany.aveditor

import android.app.Activity
import android.content.ActivityNotFoundException
import android.content.ClipData
import android.content.ContentValues
import android.content.Intent
import android.media.MediaScannerConnection
import android.net.Uri
import android.os.Build
import android.os.Environment
import android.provider.MediaStore
import androidx.core.content.FileProvider
import io.flutter.embedding.engine.FlutterEngine
import io.flutter.plugin.common.MethodChannel
import java.io.File
import kotlin.concurrent.thread

/// Sends an exported video straight to Instagram, TikTok, Facebook or YouTube.
object MediaShareChannel {
  private const val CHANNEL = "aveditor/media_share"
  private const val YOUTUBE_PACKAGE = "com.google.android.youtube"
  private const val YOUTUBE_UPLOAD_ACTION =
    "com.google.android.youtube.intent.action.UPLOAD"

  /// Only these apps may be targeted from Dart.
  private val ALLOWED = setOf(
    "com.instagram.android",
    "com.zhiliaoapp.musically",
    "com.ss.android.ugc.trill",
    "com.facebook.katana",
    YOUTUBE_PACKAGE,
  )

  fun register(engine: FlutterEngine, activity: Activity) {
    MethodChannel(engine.dartExecutor.binaryMessenger, CHANNEL).setMethodCallHandler { call, result ->
      when (call.method) {
        "shareVideoToApp" -> {
          val path = call.argument<String>("path")
          val pkg = call.argument<String>("package")
          if (path == null || pkg == null || pkg !in ALLOWED) {
            result.error("bad_args", "path/package", null)
          } else {
            result.success(shareToApp(activity, File(path), pkg))
          }
        }
        "sharePhotosToApp" -> {
          val paths = call.argument<List<String>>("paths")
          val pkg = call.argument<String>("package")
          if (paths.isNullOrEmpty() || pkg == null || pkg !in ALLOWED) {
            result.error("bad_args", "paths/package", null)
          } else {
            result.success(sharePhotosToApp(activity, paths.map(::File), pkg))
          }
        }
        "shareToYouTube" -> {
          val path = call.argument<String>("path")
          if (path == null) {
            result.error("bad_args", "path", null)
          } else {
            shareToYouTube(activity, File(path)) { ok -> result.success(ok) }
          }
        }
        "saveSound" -> {
          val path = call.argument<String>("path")
          if (path == null) {
            result.error("bad_args", "path", null)
          } else {
            saveSound(activity, File(path), result)
          }
        }
        else -> result.notImplemented()
      }
    }
  }

  /**
   * Copies [file] (.m4a) into Music/EasyCut. Replies false below Android 10,
   * where apps need a storage permission for that.
   */
  private fun saveSound(activity: Activity, file: File, result: MethodChannel.Result) {
    if (Build.VERSION.SDK_INT < Build.VERSION_CODES.Q) {
      result.success(false)
      return
    }
    val resolver = activity.applicationContext.contentResolver
    thread {
      var uri: Uri? = null
      try {
        val values = ContentValues().apply {
          put(MediaStore.Audio.Media.DISPLAY_NAME, file.name)
          put(MediaStore.Audio.Media.MIME_TYPE, "audio/mp4")
          put(MediaStore.Audio.Media.RELATIVE_PATH, "${Environment.DIRECTORY_MUSIC}/EasyCut")
          put(MediaStore.Audio.Media.IS_PENDING, 1)
        }
        val folder = MediaStore.Audio.Media.getContentUri(MediaStore.VOLUME_EXTERNAL_PRIMARY)
        val target = checkNotNull(resolver.insert(folder, values)) { "insert" }
        uri = target
        checkNotNull(resolver.openOutputStream(target)) { "open" }.use { out ->
          file.inputStream().use { it.copyTo(out) }
        }
        values.clear()
        values.put(MediaStore.Audio.Media.IS_PENDING, 0)
        resolver.update(target, values, null, null)
        activity.runOnUiThread { result.success(true) }
      } catch (e: Exception) {
        uri?.let { resolver.delete(it, null, null) }
        activity.runOnUiThread { result.error("sound_save_failed", e.message, null) }
      }
    }
  }

  /**
   * Opens YouTube's upload flow with the video attached.
   * Prefers the official UPLOAD intent (needs a MediaStore content:// URI),
   * then falls back to ACTION_SEND into the YouTube package.
   */
  private fun shareToYouTube(
    activity: Activity,
    file: File,
    done: (Boolean) -> Unit,
  ) {
    if (!file.exists()) {
      done(false)
      return
    }
    MediaScannerConnection.scanFile(
      activity,
      arrayOf(file.absolutePath),
      arrayOf("video/mp4"),
    ) { _, uri ->
      activity.runOnUiThread {
        if (uri != null && tryYouTubeUpload(activity, uri)) {
          done(true)
          return@runOnUiThread
        }
        done(shareToApp(activity, file, YOUTUBE_PACKAGE))
      }
    }
  }

  private fun tryYouTubeUpload(activity: Activity, mediaUri: Uri): Boolean {
    if (!mediaUri.toString().startsWith("content://media/")) return false
    val intent = Intent(YOUTUBE_UPLOAD_ACTION).apply {
      setPackage(YOUTUBE_PACKAGE)
      setDataAndType(mediaUri, "video/*")
      addFlags(Intent.FLAG_GRANT_READ_URI_PERMISSION)
    }
    return try {
      activity.startActivity(intent)
      true
    } catch (_: ActivityNotFoundException) {
      false
    } catch (_: Exception) {
      false
    }
  }

  /** Photo-tool results into [pkg]: one image, or several at once. */
  private fun sharePhotosToApp(activity: Activity, files: List<File>, pkg: String): Boolean {
    val existing = files.filter { it.exists() }
    if (existing.isEmpty()) return false
    val uris = existing.map {
      FileProvider.getUriForFile(activity, "${activity.packageName}.media_share", it)
    }
    uris.forEach {
      activity.grantUriPermission(pkg, it, Intent.FLAG_GRANT_READ_URI_PERMISSION)
    }
    val intent = if (uris.size == 1) {
      Intent(Intent.ACTION_SEND).apply {
        putExtra(Intent.EXTRA_STREAM, uris.first())
      }
    } else {
      Intent(Intent.ACTION_SEND_MULTIPLE).apply {
        putParcelableArrayListExtra(Intent.EXTRA_STREAM, ArrayList(uris))
      }
    }.apply {
      type = "image/jpeg"
      clipData = ClipData.newRawUri("", uris.first()).also { clip ->
        uris.drop(1).forEach { clip.addItem(ClipData.Item(it)) }
      }
      setPackage(pkg)
      addFlags(Intent.FLAG_GRANT_READ_URI_PERMISSION)
    }
    return try {
      activity.startActivity(intent)
      true
    } catch (_: ActivityNotFoundException) {
      false
    }
  }

  private fun shareToApp(activity: Activity, file: File, pkg: String): Boolean {
    if (!file.exists()) return false
    val uri = FileProvider.getUriForFile(
      activity,
      "${activity.packageName}.media_share",
      file,
    )
    activity.grantUriPermission(
      pkg,
      uri,
      Intent.FLAG_GRANT_READ_URI_PERMISSION,
    )
    val intent = Intent(Intent.ACTION_SEND).apply {
      type = "video/mp4"
      putExtra(Intent.EXTRA_STREAM, uri)
      clipData = ClipData.newRawUri("", uri)
      setPackage(pkg)
      addFlags(Intent.FLAG_GRANT_READ_URI_PERMISSION)
    }
    return try {
      activity.startActivity(intent)
      true
    } catch (_: ActivityNotFoundException) {
      false
    }
  }
}

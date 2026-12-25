package com.smartcompany.aveditor

import android.app.Activity
import android.app.Notification
import android.app.NotificationChannel
import android.app.NotificationManager
import android.app.PendingIntent
import android.app.Service
import android.content.Context
import android.content.Intent
import android.content.pm.ServiceInfo
import android.os.Build
import android.os.IBinder
import android.os.PowerManager
import android.view.WindowManager
import androidx.core.app.NotificationCompat
import androidx.core.app.ServiceCompat
import io.flutter.embedding.engine.FlutterEngine
import io.flutter.plugin.common.MethodChannel

/// Keeps an export or upload running while the app is in the background
/// (lib/services/background_work_bridge.dart): a foreground service with an
/// ongoing progress notification, from `begin` until `end`.
object BackgroundWorkChannel {
  private const val CHANNEL = "aveditor/background_work"

  fun register(engine: FlutterEngine, activity: Activity) {
    val app = activity.applicationContext
    MethodChannel(engine.dartExecutor.binaryMessenger, CHANNEL).setMethodCallHandler { call, result ->
      when (call.method) {
        "begin" -> {
          val title = call.argument<String>("title")
          val upload = call.argument<Boolean>("upload")
          if (title == null || upload == null) {
            result.error("bad_args", "title/upload", null)
            return@setMethodCallHandler
          }
          BackgroundWorkService.start(app, title, call.argument<String>("subtitle") ?: "", upload)
          result.success(true)
        }
        "update" -> {
          val fraction = call.argument<Double>("fraction")
          if (fraction == null) {
            result.error("bad_args", "fraction", null)
            return@setMethodCallHandler
          }
          BackgroundWorkService.update(app, fraction, call.argument<String>("subtitle"))
          result.success(null)
        }
        "end" -> {
          BackgroundWorkService.stop(app)
          result.success(null)
        }
        "keepScreenOn" -> {
          val on = call.argument<Boolean>("on")
          if (on == null) {
            result.error("bad_args", "on", null)
            return@setMethodCallHandler
          }
          val flag = WindowManager.LayoutParams.FLAG_KEEP_SCREEN_ON
          if (on) activity.window.addFlags(flag) else activity.window.clearFlags(flag)
          result.success(null)
        }
        else -> result.notImplemented()
      }
    }
  }
}

class BackgroundWorkService : Service() {
  companion object {
    private const val CHANNEL_ID = "easycut_background_work"
    private const val NOTIFICATION_ID = 4101
    private const val ACTION_START = "start"
    private const val EXTRA_TITLE = "title"
    private const val EXTRA_SUBTITLE = "subtitle"
    private const val EXTRA_UPLOAD = "upload"

    private var title = ""
    private var subtitle = ""
    private var percent = 0
    /// Android's own limit for these services; the lock never outlives it.
    private const val WAKE_LOCK_MS = 6 * 60 * 60 * 1000L
    /// Between begin and end.
    private var running = false
    /// The service is up in the foreground.
    private var service: BackgroundWorkService? = null

    fun start(context: Context, title: String, subtitle: String, upload: Boolean) {
      this.title = title
      this.subtitle = subtitle
      percent = 0
      val intent = Intent(context, BackgroundWorkService::class.java)
        .setAction(ACTION_START)
        .putExtra(EXTRA_TITLE, title)
        .putExtra(EXTRA_SUBTITLE, subtitle)
        .putExtra(EXTRA_UPLOAD, upload)
      try {
        androidx.core.content.ContextCompat.startForegroundService(context, intent)
        running = true
      } catch (e: Exception) {
        // Not allowed right now (app already in the background): the work
        // still runs while the process lives.
        android.util.Log.w("BackgroundWork", "start failed: $e")
      }
    }

    fun update(context: Context, fraction: Double, subtitle: String?) {
      if (!running) return
      val next = (fraction.coerceIn(0.0, 1.0) * 100).toInt()
      if (next == percent && (subtitle == null || subtitle == this.subtitle)) return
      percent = next
      if (subtitle != null) this.subtitle = subtitle
      val manager = context.getSystemService(Context.NOTIFICATION_SERVICE) as NotificationManager
      manager.notify(NOTIFICATION_ID, build(context))
    }

    fun stop(context: Context) {
      if (!running) return
      running = false
      // Not in the foreground yet: onStartCommand stops it right after
      // startForeground (stopping earlier crashes the app).
      service?.stopSelf()
    }

    private fun build(context: Context): Notification {
      ensureChannel(context)
      val open = context.packageManager.getLaunchIntentForPackage(context.packageName)
      val tap = open?.let {
        PendingIntent.getActivity(
          context,
          0,
          it,
          PendingIntent.FLAG_UPDATE_CURRENT or PendingIntent.FLAG_IMMUTABLE,
        )
      }
      return NotificationCompat.Builder(context, CHANNEL_ID)
        .setSmallIcon(R.mipmap.ic_launcher)
        .setContentTitle(title)
        .setContentText(if (subtitle.isEmpty()) "$percent%" else "$subtitle · $percent%")
        .setProgress(100, percent, false)
        .setOngoing(true)
        .setOnlyAlertOnce(true)
        .setSilent(true)
        .setContentIntent(tap)
        .setForegroundServiceBehavior(NotificationCompat.FOREGROUND_SERVICE_IMMEDIATE)
        .build()
    }

    private fun ensureChannel(context: Context) {
      if (Build.VERSION.SDK_INT < Build.VERSION_CODES.O) return
      val manager = context.getSystemService(Context.NOTIFICATION_SERVICE) as NotificationManager
      if (manager.getNotificationChannel(CHANNEL_ID) != null) return
      manager.createNotificationChannel(
        NotificationChannel(CHANNEL_ID, "Export & upload", NotificationManager.IMPORTANCE_LOW),
      )
    }
  }

  /// A foreground service alone lets the processor sleep with the screen off.
  private var wakeLock: PowerManager.WakeLock? = null

  private fun holdAwake() {
    if (wakeLock != null) return
    val power = getSystemService(Context.POWER_SERVICE) as PowerManager
    wakeLock = power.newWakeLock(PowerManager.PARTIAL_WAKE_LOCK, "easycut:work").apply {
      setReferenceCounted(false)
      acquire(WAKE_LOCK_MS)
    }
  }

  override fun onBind(intent: Intent?): IBinder? = null

  override fun onStartCommand(intent: Intent?, flags: Int, startId: Int): Int {
    if (intent?.action != ACTION_START) {
      stopSelf()
      return START_NOT_STICKY
    }
    try {
      // The types declared in Play Console: uploads are data sync, exports
      // media processing (Android 15+; data sync before it).
      // Not ServiceCompat: it drops the media processing type it does not
      // know, and Android 15+ refuses a service without a type.
      val upload = intent.getBooleanExtra(EXTRA_UPLOAD, false)
      when {
        Build.VERSION.SDK_INT >= 35 && !upload ->
          startForeground(NOTIFICATION_ID, build(this), ServiceInfo.FOREGROUND_SERVICE_TYPE_MEDIA_PROCESSING)
        Build.VERSION.SDK_INT >= Build.VERSION_CODES.Q ->
          startForeground(NOTIFICATION_ID, build(this), ServiceInfo.FOREGROUND_SERVICE_TYPE_DATA_SYNC)
        else -> startForeground(NOTIFICATION_ID, build(this))
      }
    } catch (e: Exception) {
      android.util.Log.w("BackgroundWork", "startForeground failed: $e")
      running = false
      stopSelf()
      return START_NOT_STICKY
    }
    service = this
    // Ended before the service came up.
    if (running) holdAwake() else stopSelf()
    // A killed process cannot resume the export; do not restart empty.
    return START_NOT_STICKY
  }

  /// Android 15+ time limit for media processing / data sync services.
  override fun onTimeout(startId: Int, fgsType: Int) {
    running = false
    stopSelf()
  }

  override fun onDestroy() {
    running = false
    wakeLock?.release()
    wakeLock = null
    if (service === this) service = null
    ServiceCompat.stopForeground(this, ServiceCompat.STOP_FOREGROUND_REMOVE)
    super.onDestroy()
  }
}

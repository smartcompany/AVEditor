package com.smartcompany.aveditor.nativevideo

import android.content.Context
import android.os.Handler
import android.os.Looper
import android.util.Log
import io.flutter.embedding.engine.FlutterEngine
import io.flutter.embedding.engine.plugins.FlutterPlugin
import io.flutter.plugin.common.EventChannel
import io.flutter.plugin.common.MethodCall
import io.flutter.plugin.common.MethodChannel
import io.flutter.view.TextureRegistry

/**
 * Android Native Video Engine bridge.
 * Timeline preview + album export use libaveditor_engine (own clock / MediaCodec / GLES).
 */
class NativeVideoEnginePlugin :
  FlutterPlugin,
  MethodChannel.MethodCallHandler,
  EventChannel.StreamHandler {

  private lateinit var channel: MethodChannel
  private lateinit var events: EventChannel
  private var eventSink: EventChannel.EventSink? = null
  private var textureRegistry: TextureRegistry? = null
  private var appContext: Context? = null
  private var timeline: TimelineSession? = null
  // Set while a screen over the editor (share / upload) needs the hardware
  // decoders for its own players; export must not hand them back meanwhile.
  private var previewDecodersHeld = false

  companion object {
    const val CHANNEL = "com.smartcompany.aveditor/native_video_engine"
    const val EVENTS = "com.smartcompany.aveditor/native_video_engine/events"

    fun registerWith(engine: FlutterEngine) {
      engine.plugins.add(NativeVideoEnginePlugin())
    }

    fun silenceCodecBufferPool() {
      val tags = arrayOf(
        "BufferPoolAccessor2.0",
        "BufferPoolAccessor",
        "CCodecBuffers",
        "CCodecConfig",
        "Codec2-Output",
      )
      for (tag in tags) {
        val key = "log.tag.$tag"
        try {
          val clazz = Class.forName("android.os.SystemProperties")
          val set = clazz.getMethod("set", String::class.java, String::class.java)
          set.invoke(null, key, "S")
        } catch (_: Exception) {
        }
        try {
          Runtime.getRuntime().exec(arrayOf("setprop", key, "S")).waitFor()
        } catch (_: Exception) {
        }
      }
    }
  }

  override fun onAttachedToEngine(binding: FlutterPlugin.FlutterPluginBinding) {
    silenceCodecBufferPool()
    appContext = binding.applicationContext
    textureRegistry = binding.textureRegistry
    channel = MethodChannel(binding.binaryMessenger, CHANNEL)
    channel.setMethodCallHandler(this)
    events = EventChannel(binding.binaryMessenger, EVENTS)
    events.setStreamHandler(this)
  }

  override fun onDetachedFromEngine(binding: FlutterPlugin.FlutterPluginBinding) {
    channel.setMethodCallHandler(null)
    events.setStreamHandler(null)
    timeline?.release()
    timeline = null
  }

  override fun onListen(arguments: Any?, events: EventChannel.EventSink?) {
    eventSink = events
    DebugAgentLog.eventSink = events
  }

  override fun onCancel(arguments: Any?) {
    eventSink = null
    DebugAgentLog.eventSink = null
  }

  override fun onMethodCall(call: MethodCall, result: MethodChannel.Result) {
    when (call.method) {
      "prepareTimeline" -> {
        val args = call.arguments as? Map<*, *>
        val registry = textureRegistry
        val context = appContext
        val sourcePath = args?.get("sourcePath") as? String
        val segments = args?.get("segments") as? List<*>
        if (args == null || registry == null || context == null ||
          sourcePath == null || segments.isNullOrEmpty()
        ) {
          result.error("bad_args", "prepareTimeline", null)
          return
        }
        val requestedDurationMs = (args["durationMs"] as? Number)?.toInt() ?: 0
        try {
          val enginePlan = EnginePlanBuilder.build(
            sourcePath,
            segments,
            requestedDurationMs = requestedDurationMs,
          )
          val current = timeline
          // Same canvas size → cheap plan swap. Aspect change (e.g. wide
          // project wiped and refilled with 9:16) needs a new GLES surface.
          if (current != null &&
            current.width == enginePlan.width &&
            current.height == enginePlan.height
          ) {
            current.update(sourcePath, segments, requestedDurationMs)
            result.success(
              mapOf(
                "textureId" to current.textureId,
                "durationMs" to current.durationMs,
                "width" to current.width,
                "height" to current.height,
                "sourceAspect" to enginePlan.sourceAspect,
              ),
            )
            return
          }
          current?.release()
          timeline = null
          val created = registry.createSurfaceTexture()
          try {
            val playing = TimelineEngineSession(
              appContext = context,
              surfaceTextureEntry = created,
              plan = enginePlan,
              onEvent = { event ->
                Handler(Looper.getMainLooper()).post { eventSink?.success(event) }
              },
            )
            timeline = playing
            playing.start()
          } catch (e: Exception) {
            if (timeline == null) created.release()
            throw e
          }
          result.success(
            mapOf(
              "textureId" to created.id(),
              "durationMs" to enginePlan.durationMs,
              "width" to enginePlan.width,
              "height" to enginePlan.height,
              "sourceAspect" to enginePlan.sourceAspect,
            ),
          )
        } catch (e: Exception) {
          Log.e("NativeVideoEngine", "prepareTimeline failed", e)
          timeline?.release()
          timeline = null
          result.error("prepare_failed", e.message, null)
        }
      }

      "play" -> {
        val playing = timeline
        if (playing == null) {
          Log.e("NativeVideoEngine", "play failed timeline=null")
          result.error("play_failed", "timeline is null", null)
          return
        }
        try {
          playing.play { failure ->
            if (failure != null) {
              Log.e("NativeVideoEngine", "play failed $failure")
              result.error("play_failed", failure, null)
            } else {
              result.success(playing.playbackSnapshot())
            }
          }
        } catch (e: Exception) {
          Log.e("NativeVideoEngine", "play threw", e)
          result.error("play_failed", e.message, null)
        }
      }
      "pause" -> {
        timeline?.pause()
        result.success(null)
      }
      "setVolume" -> {
        val volume = ((call.arguments as? Map<*, *>)?.get("volume") as? Number)
          ?.toFloat()
          ?: 1f
        timeline?.setVolume(volume.coerceIn(0f, 1f))
        result.success(null)
      }
      "seek" -> {
        val ms = ((call.arguments as? Map<*, *>)?.get("positionMs") as? Number)?.toLong() ?: 0L
        timeline?.seekToMs(ms)
        result.success(null)
      }
      "preroll" -> {
        val ms = ((call.arguments as? Map<*, *>)?.get("positionMs") as? Number)?.toLong() ?: 0L
        val playing = timeline
        if (playing == null) {
          result.success(false)
          return
        }
        playing.prerollToMs(ms) { ready -> result.success(ready) }
      }
      "dispose" -> {
        timeline?.release()
        timeline = null
        result.success(null)
      }

      "probe" -> {
        val path = (call.arguments as? Map<*, *>)?.get("path") as? String
        if (path == null) {
          result.error("bad_args", "probe", null)
          return
        }
        try {
          result.success(NativeVideoEngineMedia.probe(path))
        } catch (e: Exception) {
          result.error("probe_failed", e.message, null)
        }
      }

      "holdPreviewDecoders" -> {
        val hold = (call.arguments as? Map<*, *>)?.get("hold") as? Boolean ?: false
        previewDecodersHeld = hold
        (timeline as? TimelineEngineSession)?.setDecodersSuspended(hold)
        result.success(null)
      }

      "grabFrames" -> {
        val args = call.arguments as? Map<*, *>
        val path = args?.get("path") as? String
        val times = (args?.get("timesMs") as? List<*>)?.mapNotNull { (it as? Number)?.toLong() }
        if (path == null || times == null) {
          result.error("bad_args", "grabFrames", null)
          return
        }
        FrameStripDecoder.grabAsync(
          path = path,
          timesMs = times,
          maxWidth = (args["maxWidth"] as? Number)?.toInt() ?: 0,
          maxHeight = (args["maxHeight"] as? Number)?.toInt() ?: 0,
          quality = (args["quality"] as? Number)?.toInt() ?: 70,
          exact = args["exact"] as? Boolean ?: false,
        ) { frames, error ->
          Handler(Looper.getMainLooper()).post {
            if (frames != null) result.success(frames) else result.error("grab_failed", error, null)
          }
        }
      }

      "decodeWaveform" -> {
        val args = call.arguments as? Map<*, *>
        val path = args?.get("path") as? String
        val peakCount = (args?.get("peakCount") as? Number)?.toInt() ?: 240
        if (path == null) {
          result.error("bad_args", "decodeWaveform", null)
          return
        }
        Thread {
          try {
            val payload = NativeVideoEngineMedia.decodeWaveform(path, peakCount)
            Handler(Looper.getMainLooper()).post { result.success(payload) }
          } catch (e: Exception) {
            Handler(Looper.getMainLooper()).post {
              result.error("waveform_failed", e.message, null)
            }
          }
        }.start()
      }

      "cancelExport" -> {
        EngineExporter.cancel()
        NativeVideoEngineMedia.cancelExport()
        result.success(null)
      }

      "export" -> {
        val args = call.arguments as? Map<*, *>
        val context = appContext
        if (args == null || context == null) {
          result.error("bad_args", "export", null)
          return
        }
        // Free the editor preview's hardware decoders for the export engine.
        val preview = timeline as? TimelineEngineSession
        preview?.setDecodersSuspended(true)
        EngineExporter.export(
          context = context,
          args = args,
          onProgress = { progress ->
            Handler(Looper.getMainLooper()).post {
              eventSink?.success(
                mapOf(
                  "type" to "exportProgress",
                  "progress" to progress,
                ),
              )
            }
          },
          onComplete = { exportResult ->
            Handler(Looper.getMainLooper()).post {
              if (!previewDecodersHeld) preview?.setDecodersSuspended(false)
              exportResult.fold(
                onSuccess = { path -> result.success(mapOf("outputPath" to path)) },
                onFailure = { e ->
                  Log.e("NativeVideoEngine", "export failed", e)
                  result.error("export_failed", e.message ?: e.toString(), e.toString())
                },
              )
            }
          },
        )
      }

      else -> result.notImplemented()
    }
  }
}

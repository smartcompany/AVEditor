package com.smartcompany.aveditor.nativevideo

import android.content.Context
import android.media.MediaPlayer
import android.os.Handler
import android.os.HandlerThread
import android.os.Looper
import android.util.Log
import android.view.Surface
import io.flutter.view.TextureRegistry
import java.util.concurrent.CountDownLatch
import java.util.concurrent.atomic.AtomicBoolean

/**
 * Android timeline preview driven by libaveditor_engine (own clock + MediaCodec)
 * and [EngineCompositor] (GLES). Solos use one decoder slot; blends use two.
 */
internal class TimelineEngineSession(
  @Suppress("unused") private val appContext: Context,
  private val surfaceTextureEntry: TextureRegistry.SurfaceTextureEntry,
  private var plan: EnginePlanBuilder.EngineTimeline,
  private val onEvent: (Map<String, Any>) -> Unit,
) : EngineNative(), TimelineSession {
  private val main = Handler(Looper.getMainLooper())
  private val glThread = HandlerThread("aveditor-engine-gl").also { it.start() }
  private val glHandler = Handler(glThread.looper)
  private val pumpThread = HandlerThread("aveditor-engine-pump").also { it.start() }
  private val pumpHandler = Handler(pumpThread.looper)

  private var handle = 0L
  private var compositor: EngineCompositor? = null
  private var outputSurface: Surface? = null
  private var audioVolume = 1f
  // Preview sound runs on its own thread: MediaPlayer.prepare() takes
  // hundreds of ms on slow phones and must never stall the video pump.
  private val audioThread = HandlerThread("aveditor-engine-audio").also { it.start() }
  private val audioHandler = Handler(audioThread.looper)
  // Photo clips are decoded here, then only uploaded on the GL thread.
  private val photoThread = HandlerThread("aveditor-engine-photo").also { it.start() }
  private val photoHandler = Handler(photoThread.looper)
  private val photosLoading = java.util.Collections.synchronizedSet(HashSet<String>())
  private val audioSyncPending = java.util.concurrent.atomic.AtomicBoolean(false)
  @Volatile private var audioSyncPos = 0L
  private val released = AtomicBoolean(false)
  private var lastDrawnMs = -1L

  override val textureId: Long get() = surfaceTextureEntry.id()
  override val durationMs: Int get() = plan.durationMs
  override val width: Int get() = plan.width
  override val height: Int get() = plan.height

  // Last compose request, replayed when a decoder frame lands after it.
  private var lastCompose: (() -> Unit)? = null

  override fun onEngineFrame(positionMs: Long, mask: Int, t: Float, effect: String?) {
    val draw = plan.blendDrawAt(positionMs, mask)
    val layerA = plan.layerAt(positionMs, 0)
    val layerB = plan.layerAt(positionMs, 1)
    val nextPhoto = plan.layers.firstOrNull {
      it.isImage && it.compStartMs > positionMs &&
        it.compStartMs - positionMs <= AUDIO_PREWARM_MS
    }?.path
    glHandler.post {
      if (released.get()) return@post
      val compose: () -> Unit = {
        compositor?.draw(mask, draw, layerA = layerA, layerB = layerB)
      }
      lastCompose = compose
      compose()
      if (nextPhoto != null) preloadPhoto(nextPhoto)
      lastDrawnMs = positionMs
      // While playing the pump reports the position; a second report per
      // frame only doubles the load on the editor.
      if (handle != 0L && !nativeIsPlaying(handle)) {
        main.post {
          onEvent(mapOf("type" to "position", "positionMs" to positionMs.toInt()))
        }
      }
    }
  }

  override fun start() {
    handle = nativeCreate()
    val latch = CountDownLatch(1)
    var error: Exception? = null
    glHandler.post {
      try {
        val texture = surfaceTextureEntry.surfaceTexture()
        texture.setDefaultBufferSize(plan.width, plan.height)
        val out = Surface(texture)
        outputSurface = out
        val comp = EngineCompositor()
        comp.init(out, plan.width, plan.height)
        // Runs on the GL thread (init ran here): redraw with the frame that landed.
        // While playing the pump composes every frame anyway; skip the extra
        // draw so a slow phone's GPU is not loaded twice.
        comp.onFirstFrame = {
          glHandler.postDelayed({
            if (!released.get()) lastCompose?.invoke()
          }, 50L)
        }
        comp.onDecoderFrame = {
          if (!released.get() && handle != 0L && !nativeIsPlaying(handle)) {
            lastCompose?.invoke()
          }
        }
        compositor = comp
        nativeSetOutputSurface(handle, out)
        nativeSetDecoderSurface(handle, 0, comp.surfaceA)
        nativeSetDecoderSurface(handle, 1, comp.surfaceB)
        nativeSetPlan(handle, plan.json)
      } catch (e: Exception) {
        error = e
      } finally {
        latch.countDown()
      }
    }
    latch.await()
    error?.let { throw it }
    prepareAudio()
    schedulePump()
    Log.i("NativeVideoEngine", "timeline player=aveditor_engine")
  }

  @Volatile private var pumpPos = 0L
  private val pumpPosPending = java.util.concurrent.atomic.AtomicBoolean(false)

  private fun schedulePump() {
    pumpHandler.post(object : Runnable {
      override fun run() {
        if (released.get() || handle == 0L) return
        try {
          nativePump(handle)
          if (nativeIsPlaying(handle)) {
            val pos = nativePositionMs(handle)
            pumpPos = pos
            // One report in flight at most: a busy main thread gets the
            // latest position, not a queue of old ones.
            if (pumpPosPending.compareAndSet(false, true)) {
              main.post {
                pumpPosPending.set(false)
                // pause() runs on main: a tick queued before it must not move
                // the needle past where pause parked it.
                if (handle != 0L && nativeIsPlaying(handle)) {
                  onEvent(mapOf("type" to "position", "positionMs" to pumpPos.toInt()))
                }
              }
            }
            requestAudioSync(pos)
            if (pos >= plan.durationMs) {
              nativePause(handle)
              main.post {
                onEvent(mapOf("type" to "playing", "playing" to false))
                onEvent(mapOf("type" to "completed"))
              }
              pauseAudio()
            }
          }
        } catch (e: Exception) {
          Log.e("NativeVideoEngine", "pump failed", e)
        }
        if (!released.get()) pumpHandler.postDelayed(this, 16L)
      }
    })
  }

  // Preview sound follows the clip under the playhead: a MediaPlayer per
  // clip file, positioned at its source time (trims and order apply). The
  // next clip's player is prepared ahead so a cut does not wait for it.
  // Touched only on the audio thread.
  private val audioPlayers = LinkedHashMap<String, MediaPlayer>(4, 0.75f, true)
  private var audioPath: String? = null
  private var audioWanted = false
  // A seek is in flight on the current player; its position is stale until done.
  private var audioSeeking = false
  // Until this uptime, the player's reported position is still settling.
  private var audioSettleUntil = 0L

  /** Prepares the player for the clip at the playhead so play starts at once. */
  private fun prepareAudio() {
    audioHandler.post {
      if (handle == 0L) return@post
      val pos = nativePositionMs(handle)
      val keep = setOfNotNull(plan.audioLayerAt(pos)?.takeUnless { it.isImage }?.path)
      // Plan changed: drop players for files no longer under the playhead.
      for (path in audioPlayers.keys.toList()) {
        if (path !in keep) releasePlayer(path)
      }
      for (path in keep) audioPlayerFor(path)
      if (audioWanted) syncAudio(pos)
    }
  }

  /** Speed each player was last set to; absent means 1x. */
  private val audioSpeeds = HashMap<String, Float>()

  /** Matches the sound to the clip's speed (pitch kept). Call while playing. */
  private fun applySpeed(player: MediaPlayer, layer: EngineLayer) {
    // Whole-ms rounding of the plan is not a speed change.
    val speed = if (kotlin.math.abs(layer.speed - 1f) < 0.01f) 1f else layer.speed
    if (kotlin.math.abs((audioSpeeds[layer.path] ?: 1f) - speed) < 0.01f) return
    // Remembered first: a phone that refuses the speed is not asked every frame.
    audioSpeeds[layer.path] = speed
    try {
      player.playbackParams = player.playbackParams.setSpeed(speed).setPitch(1f)
    } catch (e: Exception) {
      Log.e("NativeVideoEngine", "audio speed $speed failed", e)
    }
  }

  private fun releasePlayer(path: String) {
    audioSpeeds.remove(path)
    try {
      audioPlayers.remove(path)?.release()
    } catch (_: Exception) {
    }
    if (audioPath == path) audioPath = null
  }

  private fun releaseAllAudio() {
    for (path in audioPlayers.keys.toList()) releasePlayer(path)
  }

  private fun audioPlayerFor(path: String): MediaPlayer? {
    audioPlayers[path]?.let { return it }
    val player = try {
      MediaPlayer().apply {
        setDataSource(path)
        setVolume(audioVolume, audioVolume)
        setOnSeekCompleteListener {
          audioHandler.post {
            audioSeeking = false
            audioSettleUntil = android.os.SystemClock.uptimeMillis() + AUDIO_SETTLE_MS
          }
        }
        prepare()
      }
    } catch (e: Exception) {
      Log.e("NativeVideoEngine", "audio prepare failed $path", e)
      return null
    }
    audioPlayers[path] = player
    while (audioPlayers.size > 3) {
      val eldest = audioPlayers.keys.first { it != path && it != audioPath }
      releasePlayer(eldest)
    }
    return player
  }

  /** GL thread: start decoding [path] unless it is uploaded or on its way. */
  private fun preloadPhoto(path: String) {
    val comp = compositor ?: return
    if (comp.hasImage(path) || !photosLoading.add(path)) return
    photoHandler.post {
      val bitmap = comp.decodeOriented(path)
      glHandler.post {
        photosLoading.remove(path)
        if (released.get() || bitmap == null) {
          bitmap?.recycle()
          return@post
        }
        compositor?.uploadImage(path, bitmap)
      }
    }
  }

  /** Called from the pump each frame while playing; only the latest position is used. */
  private fun requestAudioSync(posMs: Long) {
    audioSyncPos = posMs
    if (!audioSyncPending.compareAndSet(false, true)) return
    audioHandler.post {
      audioSyncPending.set(false)
      syncAudio(audioSyncPos)
    }
  }

  override fun setVolume(volume: Float) {
    audioVolume = volume.coerceIn(0f, 1f)
    audioHandler.post {
      for (player in audioPlayers.values) {
        try {
          player.setVolume(audioVolume, audioVolume)
        } catch (_: Exception) {
        }
      }
    }
  }

  private fun syncAudio(posMs: Long) {
    if (!audioWanted || handle == 0L) return
    val layer = plan.audioLayerAt(posMs)?.takeUnless { it.isImage }
    val current = layer?.path
    if (audioPath != null && audioPath != current) {
      try {
        audioPlayers[audioPath!!]?.takeIf { it.isPlaying }?.pause()
      } catch (_: Exception) {
      }
    }
    val switched = audioPath != current
    audioPath = current
    if (layer != null) {
      val player = audioPlayerFor(layer.path)
      if (player != null) {
        try {
          val src = layer.sourceMsAt(posMs).toInt().coerceAtLeast(0)
          val starting = switched || !player.isPlaying
          val now = android.os.SystemClock.uptimeMillis()
          // MediaPlayer reports its position late and unevenly; correcting
          // every small gap re-seeks constantly and the sound stutters.
          // Re-seek only on a start or cut, or on a real drift once settled.
          val drift = kotlin.math.abs(player.currentPosition - src)
          val needsSeek = if (starting) {
            drift > AUDIO_START_TOLERANCE_MS
          } else {
            !audioSeeking && now >= audioSettleUntil && drift > AUDIO_DRIFT_MS
          }
          if (needsSeek) {
            audioSeeking = true
            if (android.os.Build.VERSION.SDK_INT >= android.os.Build.VERSION_CODES.O) {
              player.seekTo(src.toLong(), MediaPlayer.SEEK_CLOSEST)
            } else {
              player.seekTo(src)
            }
          }
          if (!player.isPlaying) {
            player.start()
            audioSettleUntil = now + AUDIO_SETTLE_MS
          }
          applySpeed(player, layer)
        } catch (_: Exception) {
          audioSeeking = false
        }
      }
    }
    // Prepare the next clip's file before its cut.
    plan.soundLayers
      .firstOrNull {
        !it.isImage && it.path != current &&
          it.compStartMs > posMs && it.compStartMs - posMs <= AUDIO_PREWARM_MS
      }
      ?.let { audioPlayerFor(it.path) }
  }

  private fun pauseAudio() {
    audioHandler.post {
      audioWanted = false
      for (player in audioPlayers.values) {
        try {
          if (player.isPlaying) player.pause()
        } catch (_: Exception) {
        }
      }
    }
  }

  private fun playAudio() {
    audioHandler.post {
      audioWanted = true
      syncAudio(nativePositionMs(handle))
    }
  }

  override fun update(
    sourcePath: String,
    segments: List<*>,
    requestedDurationMs: Int,
  ) {
    // set_plan resets the engine clock to 0; keep the playhead where it was.
    val keepMs = nativePositionMs(handle)
    plan = EnginePlanBuilder.build(
      sourcePath,
      segments,
      requestedDurationMs = requestedDurationMs,
    )
    nativeSetPlan(handle, plan.json)
    prepareAudio()
    nativeSeek(handle, keepMs.coerceIn(0L, plan.durationMs.toLong()))
    pumpHandler.post {
      repeat(8) { nativePump(handle) }
    }
  }

  override fun play(done: (String?) -> Unit) {
    if (released.get() || handle == 0L) {
      done("released")
      return
    }
    nativePlay(handle)
    playAudio()
    onEvent(mapOf("type" to "playing", "playing" to true))
    done(null)
  }

  override fun playbackSnapshot(): Map<String, Any> {
    return mapOf(
      "state" to "ready",
      "pos" to nativePositionMs(handle),
      "playWhenReady" to nativeIsPlaying(handle),
      "isPlaying" to nativeIsPlaying(handle),
      "error" to "",
    )
  }

  override fun pause() {
    if (handle == 0L) return
    nativePause(handle)
    pauseAudio()
    // Native parks on the frame on screen; move the timeline needle there too.
    onEvent(mapOf("type" to "position", "positionMs" to nativePositionMs(handle).toInt()))
    onEvent(mapOf("type" to "playing", "playing" to false))
  }

  /**
   * Export runs in its own engine: hand our hardware decoders back while it
   * does (the phone has only a few), then redraw the parked frame afterwards.
   */
  fun setDecodersSuspended(suspended: Boolean) {
    if (released.get() || handle == 0L) return
    nativeSetDecodersSuspended(handle, suspended)
    if (!suspended) {
      pumpHandler.post {
        if (!released.get() && handle != 0L) repeat(8) { nativePump(handle) }
      }
    }
  }

  override fun seekToMs(ms: Long) {
    if (handle == 0L) return
    val land = ms.coerceIn(0L, plan.durationMs.toLong())
    nativePause(handle)
    pauseAudio()
    nativeSeek(handle, land)
    pumpHandler.post {
      repeat(8) { nativePump(handle) }
    }
    // Have the sound of the clip under the playhead ready before play.
    audioHandler.post {
      plan.audioLayerAt(land)?.takeUnless { it.isImage }?.let { audioPlayerFor(it.path) }
    }
    onEvent(mapOf("type" to "position", "positionMs" to land.toInt()))
  }

  override fun prerollToMs(ms: Long, done: (Boolean) -> Unit) {
    if (handle == 0L) {
      done(false)
      return
    }
    val land = ms.coerceIn(0L, plan.durationMs.toLong())
    nativePause(handle)
    nativeSeek(handle, land)
    pumpHandler.post {
      var ok = false
      repeat(24) {
        if (nativePump(handle) != 0) ok = true
      }
      glHandler.postDelayed({
        main.post {
          onEvent(mapOf("type" to "position", "positionMs" to land.toInt()))
          done(ok || lastDrawnMs >= 0L)
        }
      }, 40L)
    }
  }

  override fun release() {
    if (!released.compareAndSet(false, true)) return
    if (handle != 0L) nativeCancelExport(handle)
    pauseAudio()
    pumpHandler.removeCallbacksAndMessages(null)
    audioHandler.removeCallbacksAndMessages(null)
    audioHandler.post { releaseAllAudio() }
    audioThread.quitSafely()
    photoHandler.removeCallbacksAndMessages(null)
    photoThread.quitSafely()
    glHandler.removeCallbacksAndMessages(null)
    val h = handle
    handle = 0L
    if (h != 0L) nativeRelease(h)
    val latch = CountDownLatch(1)
    glHandler.post {
      try {
        compositor?.release()
        compositor = null
        outputSurface?.release()
        outputSurface = null
      } finally {
        latch.countDown()
      }
    }
    latch.await()
    pumpThread.quitSafely()
    glThread.quitSafely()
    surfaceTextureEntry.release()
  }

  private companion object {
    // How far ahead the next clip's sound and photo are prepared.
    const val AUDIO_PREWARM_MS = 1500L
    // Gap from the picture clock tolerated when sound (re)starts.
    const val AUDIO_START_TOLERANCE_MS = 40
    // Gap that triggers a correction while playing (well above position jitter).
    const val AUDIO_DRIFT_MS = 300
    // Time after start/seek before the reported position is trusted.
    const val AUDIO_SETTLE_MS = 500L
  }
}

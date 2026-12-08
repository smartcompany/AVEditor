package com.smartcompany.aveditor.nativevideo

import android.graphics.Bitmap
import android.graphics.ImageFormat
import android.graphics.Matrix
import android.os.Build
import android.media.Image
import android.media.MediaCodec
import android.media.MediaCodecInfo
import android.media.MediaCodecList
import android.media.MediaExtractor
import android.media.MediaFormat
import android.media.MediaMetadataRetriever
import android.util.Log
import java.io.ByteArrayOutputStream
import java.util.concurrent.Executors
import kotlin.math.max
import kotlin.math.min
import kotlin.math.roundToInt

/**
 * Many stills from one video with ONE extractor + ONE decoder.
 *
 * The per-frame thumbnail plugin re-opened the file, re-parsed the index and
 * created a hardware decoder for every tile; ten tiles meant ten decoders.
 * Here targets are visited in time order and the decoder only moves forward:
 * - same GOP as the current position → keep decoding (no seek, no re-decode);
 * - past the next keyframe → seek to the keyframe before the target.
 * Each GOP is decoded at most once.
 *
 * [exact] false (filmstrips): every target snaps to the keyframe at/before it,
 * so a tile costs a single keyframe decode. Duplicate keyframes are reused.
 *
 * All requests run on one worker thread, so strips never compete with each
 * other (or the playing preview) for hardware decoder instances.
 */
object FrameStripDecoder {
  private const val TAG = "FrameStripDecoder"
  private const val DEQUEUE_US = 10_000L
  private const val PER_TARGET_TIMEOUT_MS = 4_000L

  private val worker = Executors.newSingleThreadExecutor { r ->
    Thread(r, "frame-strip").apply { priority = Thread.NORM_PRIORITY - 1 }
  }

  fun grabAsync(
    path: String,
    timesMs: List<Long>,
    maxWidth: Int,
    maxHeight: Int,
    quality: Int,
    exact: Boolean,
    done: (List<ByteArray?>?, String?) -> Unit,
  ) {
    worker.execute {
      try {
        done(grab(path, timesMs, maxWidth, maxHeight, quality, exact), null)
      } catch (e: Throwable) {
        Log.w(TAG, "grab failed: ${e.message}")
        done(null, e.message ?: e.javaClass.simpleName)
      }
    }
  }

  fun grab(
    path: String,
    timesMs: List<Long>,
    maxWidth: Int,
    maxHeight: Int,
    quality: Int,
    exact: Boolean,
  ): List<ByteArray?> {
    val out = arrayOfNulls<ByteArray>(timesMs.size)
    if (timesMs.isEmpty()) return out.toList()

    val extractor = MediaExtractor()
    var codec: MediaCodec? = null
    try {
      extractor.setDataSource(path)
      val track = (0 until extractor.trackCount).firstOrNull {
        extractor.getTrackFormat(it).getString(MediaFormat.KEY_MIME)
          ?.startsWith("video/") == true
      } ?: throw IllegalStateException("no_video_track")
      extractor.selectTrack(track)
      val format = extractor.getTrackFormat(track)
      val mime = format.getString(MediaFormat.KEY_MIME)!!
      val rotation = readRotation(path, format)

      // Keyframe table (index walk only, no sample data read).
      val keys = ArrayList<Long>()
      while (true) {
        val t = extractor.sampleTime
        if (t < 0) break
        if (extractor.sampleFlags and MediaExtractor.SAMPLE_FLAG_SYNC != 0) keys.add(t)
        if (!extractor.advance()) break
      }
      if (keys.isEmpty()) keys.add(0L)

      format.setInteger(
        MediaFormat.KEY_COLOR_FORMAT,
        MediaCodecInfo.CodecCapabilities.COLOR_FormatYUV420Flexible,
      )
      codec = openDecoder(mime, format)

      val order = timesMs.indices.sortedBy { timesMs[it] }
      val info = MediaCodec.BufferInfo()
      var inputDone = false
      var outputDone = false
      var lastPts = Long.MIN_VALUE // last frame handed out by the decoder
      var positioned = false
      var lastKey = Long.MIN_VALUE
      var lastBytes: ByteArray? = null

      fun keyAtOrBefore(us: Long): Long {
        var lo = 0
        var hi = keys.size - 1
        var ans = keys[0]
        while (lo <= hi) {
          val mid = (lo + hi) ushr 1
          if (keys[mid] <= us) {
            ans = keys[mid]; lo = mid + 1
          } else {
            hi = mid - 1
          }
        }
        return ans
      }

      fun seekTo(keyUs: Long) {
        extractor.seekTo(keyUs, MediaExtractor.SEEK_TO_PREVIOUS_SYNC)
        codec.flush()
        inputDone = false
        outputDone = false
        lastPts = Long.MIN_VALUE
        positioned = true
      }

      for (index in order) {
        val requestedUs = max(0L, timesMs[index] * 1000L)
        val key = keyAtOrBefore(requestedUs)
        if (!exact && key == lastKey && lastBytes != null) {
          out[index] = lastBytes
          continue
        }
        val targetUs = if (exact) requestedUs else key
        // Forward-only: seek when behind the GOP start, past the target, or
        // when the target's keyframe lies beyond what we've decoded.
        val needSeek = !positioned || lastPts > targetUs || lastPts < key
        if (needSeek) seekTo(key)

        val deadline = System.currentTimeMillis() + PER_TARGET_TIMEOUT_MS
        var bytes: ByteArray? = null
        while (bytes == null && !outputDone && System.currentTimeMillis() < deadline) {
          if (!inputDone) {
            val inIdx = codec.dequeueInputBuffer(DEQUEUE_US)
            if (inIdx >= 0) {
              val buf = codec.getInputBuffer(inIdx)!!
              val size = extractor.readSampleData(buf, 0)
              if (size < 0) {
                codec.queueInputBuffer(inIdx, 0, 0, 0, MediaCodec.BUFFER_FLAG_END_OF_STREAM)
                inputDone = true
              } else {
                codec.queueInputBuffer(inIdx, 0, size, extractor.sampleTime, 0)
                extractor.advance()
              }
            }
          }
          val outIdx = codec.dequeueOutputBuffer(info, DEQUEUE_US)
          if (outIdx < 0) continue
          val eos = info.flags and MediaCodec.BUFFER_FLAG_END_OF_STREAM != 0
          val hit = info.size > 0 && info.presentationTimeUs >= targetUs
          if (hit) {
            val image = codec.getOutputImage(outIdx)
            bytes = image?.use { toJpeg(it, rotation, maxWidth, maxHeight, quality) }
          }
          if (info.size > 0) lastPts = info.presentationTimeUs
          codec.releaseOutputBuffer(outIdx, false)
          if (eos) outputDone = true
        }
        out[index] = bytes
        if (bytes != null) {
          lastKey = key
          lastBytes = bytes
        }
      }
      return out.toList()
    } finally {
      try { codec?.stop() } catch (_: Throwable) {}
      try { codec?.release() } catch (_: Throwable) {}
      extractor.release()
    }
  }

  /**
   * Hardware decoder first; when the phone's hardware decoders are all in use
   * (preview + ExoPlayer + export: configure fails with -5001) fall back to
   * the platform software decoder. Thumbnails are small, so software is fine.
   */
  private fun openDecoder(mime: String, format: MediaFormat): MediaCodec {
    val candidates = mutableListOf<String?>(null)
    MediaCodecList(MediaCodecList.REGULAR_CODECS).codecInfos
      .filter { info ->
        !info.isEncoder &&
          info.supportedTypes.any { it.equals(mime, ignoreCase = true) } &&
          isSoftware(info)
      }
      .forEach { candidates.add(it.name) }
    var last: Throwable? = null
    for (name in candidates) {
      val codec = try {
        if (name == null) MediaCodec.createDecoderByType(mime) else MediaCodec.createByCodecName(name)
      } catch (e: Throwable) {
        last = e
        continue
      }
      try {
        codec.configure(format, null, null, 0)
        codec.start()
        if (name != null) Log.i(TAG, "software decoder fallback $name")
        return codec
      } catch (e: Throwable) {
        last = e
        Log.w(TAG, "decoder ${name ?: "hw"} failed: ${e.message}")
        try { codec.release() } catch (_: Throwable) {}
      }
    }
    throw last ?: IllegalStateException("no_decoder")
  }

  private fun isSoftware(info: MediaCodecInfo): Boolean {
    if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.Q) return info.isSoftwareOnly
    val n = info.name.lowercase()
    return n.startsWith("omx.google.") || n.startsWith("c2.android.")
  }

  private fun readRotation(path: String, format: MediaFormat): Int {
    if (format.containsKey(MediaFormat.KEY_ROTATION)) {
      return format.getInteger(MediaFormat.KEY_ROTATION)
    }
    val r = MediaMetadataRetriever()
    return try {
      r.setDataSource(path)
      r.extractMetadata(MediaMetadataRetriever.METADATA_KEY_VIDEO_ROTATION)
        ?.toIntOrNull() ?: 0
    } catch (_: Throwable) {
      0
    } finally {
      r.release()
    }
  }

  /**
   * YUV_420_888 → small RGB bitmap by sampling only the output pixels
   * (nearest neighbour), then rotate and JPEG-encode.
   */
  private fun toJpeg(
    image: Image,
    rotation: Int,
    maxWidth: Int,
    maxHeight: Int,
    quality: Int,
  ): ByteArray? {
    if (image.format != ImageFormat.YUV_420_888) return null
    val crop = image.cropRect
    val srcW = crop.width()
    val srcH = crop.height()
    if (srcW <= 0 || srcH <= 0) return null

    // Limits apply to the displayed (rotated) frame.
    val rotated = rotation % 180 != 0
    val dispW = if (rotated) srcH else srcW
    val dispH = if (rotated) srcW else srcH
    var scale = 1.0
    if (maxHeight > 0) scale = min(scale, maxHeight.toDouble() / dispH)
    if (maxWidth > 0) scale = min(scale, maxWidth.toDouble() / dispW)
    val outW = max(1, (srcW * scale).roundToInt())
    val outH = max(1, (srcH * scale).roundToInt())

    val y = image.planes[0]
    val u = image.planes[1]
    val v = image.planes[2]
    val yBuf = y.buffer
    val uBuf = u.buffer
    val vBuf = v.buffer
    val yRow = y.rowStride
    val yPix = y.pixelStride
    val uvRow = u.rowStride
    val uvPix = u.pixelStride
    val vRow = v.rowStride
    val vPix = v.pixelStride

    val pixels = IntArray(outW * outH)
    for (oy in 0 until outH) {
      val sy = crop.top + min(srcH - 1, (oy * srcH) / outH)
      val yBase = sy * yRow
      val cBaseU = (sy / 2) * uvRow
      val cBaseV = (sy / 2) * vRow
      for (ox in 0 until outW) {
        val sx = crop.left + min(srcW - 1, (ox * srcW) / outW)
        val yy = (yBuf.get(yBase + sx * yPix).toInt() and 0xff) - 16
        val cu = (uBuf.get(cBaseU + (sx / 2) * uvPix).toInt() and 0xff) - 128
        val cv = (vBuf.get(cBaseV + (sx / 2) * vPix).toInt() and 0xff) - 128
        // BT.601 limited range.
        val c = 1192 * max(0, yy)
        val r = clamp((c + 1634 * cv) shr 10)
        val g = clamp((c - 833 * cv - 400 * cu) shr 10)
        val b = clamp((c + 2066 * cu) shr 10)
        pixels[oy * outW + ox] = (0xff shl 24) or (r shl 16) or (g shl 8) or b
      }
    }
    var bitmap = Bitmap.createBitmap(pixels, outW, outH, Bitmap.Config.ARGB_8888)
    if (rotation % 360 != 0) {
      val m = Matrix().apply { postRotate(rotation.toFloat()) }
      val turned = Bitmap.createBitmap(bitmap, 0, 0, outW, outH, m, true)
      if (turned !== bitmap) bitmap.recycle()
      bitmap = turned
    }
    val stream = ByteArrayOutputStream()
    bitmap.compress(Bitmap.CompressFormat.JPEG, quality.coerceIn(1, 100), stream)
    bitmap.recycle()
    return stream.toByteArray()
  }

  private fun clamp(x: Int): Int = if (x < 0) 0 else if (x > 255) 255 else x
}

package com.smartcompany.aveditor.nativevideo

import android.graphics.BitmapFactory
import android.opengl.GLES20
import android.opengl.GLUtils
import android.util.Log
import java.nio.ByteBuffer
import java.nio.ByteOrder
import java.nio.FloatBuffer
import kotlin.math.max
import kotlin.math.min
import kotlin.math.roundToInt

/**
 * Burns text / sticker overlays into export frames. Dart rasterizes each
 * overlay to a transparent PNG (or a frame_0001.png … sequence for entrance
 * animations and GIF stickers). Text PNGs are cut to their painted pixels and
 * carry where they sit in the frame (`rect` / `frameRects` in
 * `rasterWidth` x `rasterHeight`), so a visible overlay is one alpha quad
 * there; PNGs without a rect fill the frame. Visibility and frame choice follow iOS export
 * (NativeVideoEngineMedia.swift overlayVisible / sequenceFramePath).
 *
 * All calls run on the compositor's GL thread.
 */
internal class EngineOverlayLayer(overlays: List<*>) {
  private class Span(val startMs: Long, val endMs: Long, val sourceStartMs: Long)

  private class Overlay(
    val path: String?,
    val sequenceDir: String?,
    val frameCount: Int,
    val overlayStartMs: Long,
    val entranceDurationMs: Long,
    val loop: Boolean,
    val spans: List<Span>,
    val rasterWidth: Float,
    val rasterHeight: Float,
    /** `[x, y, w, h]` of the still PNG, top-left origin; null = full frame. */
    val rect: FloatArray?,
    /** The same per sequence frame. */
    val frameRects: List<FloatArray?>,
  )

  private val items: List<Overlay> = overlays.mapNotNull { parse(it) }
  private val stillTextures = HashMap<String, Int>()
  private val frameTextures = LinkedHashMap<String, Int>()
  private var program = 0
  private var aPos = 0
  private var aTex = 0
  private var uTex = 0
  private val quad: FloatBuffer = ByteBuffer.allocateDirect(8 * 4)
    .order(ByteOrder.nativeOrder())
    .asFloatBuffer()

  // PNG row 0 is the top; quad corners run bottom-left, bottom-right,
  // top-left, top-right, so v flips.
  private val texCoords: FloatBuffer = ByteBuffer.allocateDirect(8 * 4)
    .order(ByteOrder.nativeOrder())
    .asFloatBuffer()
    .put(floatArrayOf(0f, 1f, 1f, 1f, 0f, 0f, 1f, 0f))

  val isEmpty: Boolean get() = items.isEmpty()

  /** Draws every overlay visible at [positionMs] over the current frame. */
  fun draw(positionMs: Long) {
    val visible = items.filter { visibleAt(it, positionMs) }
    if (visible.isEmpty()) return
    if (program == 0) link()
    GLES20.glUseProgram(program)
    GLES20.glEnable(GLES20.GL_BLEND)
    // Android bitmaps upload premultiplied.
    GLES20.glBlendFunc(GLES20.GL_ONE, GLES20.GL_ONE_MINUS_SRC_ALPHA)
    GLES20.glActiveTexture(GLES20.GL_TEXTURE2)
    GLES20.glUniform1i(uTex, 2)
    texCoords.position(0)
    GLES20.glEnableVertexAttribArray(aTex)
    GLES20.glVertexAttribPointer(aTex, 2, GLES20.GL_FLOAT, false, 0, texCoords)
    GLES20.glEnableVertexAttribArray(aPos)
    for (overlay in visible) {
      val frame = frameFor(overlay, positionMs) ?: continue
      val texture = textureFor(frame) ?: continue
      placeQuad(overlay, frame.rect)
      GLES20.glVertexAttribPointer(aPos, 2, GLES20.GL_FLOAT, false, 0, quad)
      GLES20.glBindTexture(GLES20.GL_TEXTURE_2D, texture)
      GLES20.glDrawArrays(GLES20.GL_TRIANGLE_STRIP, 0, 4)
    }
    GLES20.glDisableVertexAttribArray(aPos)
    GLES20.glDisableVertexAttribArray(aTex)
    GLES20.glDisable(GLES20.GL_BLEND)
    GLES20.glBindTexture(GLES20.GL_TEXTURE_2D, 0)
    GLES20.glActiveTexture(GLES20.GL_TEXTURE0)
  }

  fun release() {
    val all = (stillTextures.values + frameTextures.values).toIntArray()
    if (all.isNotEmpty()) GLES20.glDeleteTextures(all.size, all, 0)
    stillTextures.clear()
    frameTextures.clear()
    if (program != 0) GLES20.glDeleteProgram(program)
    program = 0
  }

  private fun visibleAt(overlay: Overlay, ms: Long): Boolean {
    if (overlay.spans.isEmpty()) return true
    return overlay.spans.any { ms >= it.startMs && ms < it.endMs }
  }

  private class Frame(val path: String, val still: Boolean, val rect: FloatArray?)

  private fun frameFor(overlay: Overlay, ms: Long): Frame? {
    overlay.path?.let { return Frame(it, still = true, rect = overlay.rect) }
    val index = sequenceFrameIndex(overlay, ms) ?: return null
    val dir = overlay.sequenceDir ?: return null
    return Frame(
      String.format("%s/frame_%04d.png", dir, index + 1),
      still = false,
      rect = overlay.frameRects.getOrNull(index),
    )
  }

  /** Quad over [rect] of the raster frame, in clip space; full frame without one. */
  private fun placeQuad(overlay: Overlay, rect: FloatArray?) {
    val w = overlay.rasterWidth
    val h = overlay.rasterHeight
    val corners = if (rect == null || w <= 0f || h <= 0f) {
      floatArrayOf(-1f, -1f, 1f, -1f, -1f, 1f, 1f, 1f)
    } else {
      val left = rect[0] / w * 2f - 1f
      val right = (rect[0] + rect[2]) / w * 2f - 1f
      val top = 1f - rect[1] / h * 2f
      val bottom = 1f - (rect[1] + rect[3]) / h * 2f
      floatArrayOf(left, bottom, right, bottom, left, top, right, top)
    }
    quad.position(0)
    quad.put(corners)
    quad.position(0)
  }

  private fun textureFor(frame: Frame): Int? {
    val path = frame.path
    if (frame.still) {
      stillTextures[path]?.let { return it }
      val texture = upload(path) ?: return null
      stillTextures[path] = texture
      return texture
    }
    frameTextures[path]?.let { return it }
    val texture = upload(path) ?: return null
    if (frameTextures.size >= MAX_CACHED_FRAMES) {
      val oldest = frameTextures.keys.first()
      frameTextures.remove(oldest)?.let { GLES20.glDeleteTextures(1, intArrayOf(it), 0) }
    }
    frameTextures[path] = texture
    return texture
  }

  /** Entrance progress runs from the overlay's own start, across clip cuts. */
  private fun sequenceFrameIndex(overlay: Overlay, ms: Long): Int? {
    if (overlay.sequenceDir == null || overlay.frameCount <= 0) return null
    val span = overlay.spans.firstOrNull { ms >= it.startMs && ms < it.endMs }
      ?: overlay.spans.firstOrNull()
    val exportStart = span?.startMs ?: 0L
    val sourceStart = span?.sourceStartMs ?: exportStart
    val elapsed = max(0L, sourceStart - overlay.overlayStartMs + ms - exportStart)
    return entranceFrameIndex(
      elapsedMs = elapsed,
      durationMs = overlay.entranceDurationMs,
      frameCount = overlay.frameCount,
      loop = overlay.loop,
    )
  }

  private fun upload(path: String): Int? {
    val bitmap = BitmapFactory.decodeFile(path)
    if (bitmap == null) {
      Log.w(TAG, "overlay decode failed: $path")
      return null
    }
    val ids = IntArray(1)
    GLES20.glGenTextures(1, ids, 0)
    GLES20.glBindTexture(GLES20.GL_TEXTURE_2D, ids[0])
    GLES20.glTexParameteri(GLES20.GL_TEXTURE_2D, GLES20.GL_TEXTURE_MIN_FILTER, GLES20.GL_LINEAR)
    GLES20.glTexParameteri(GLES20.GL_TEXTURE_2D, GLES20.GL_TEXTURE_MAG_FILTER, GLES20.GL_LINEAR)
    GLES20.glTexParameteri(GLES20.GL_TEXTURE_2D, GLES20.GL_TEXTURE_WRAP_S, GLES20.GL_CLAMP_TO_EDGE)
    GLES20.glTexParameteri(GLES20.GL_TEXTURE_2D, GLES20.GL_TEXTURE_WRAP_T, GLES20.GL_CLAMP_TO_EDGE)
    GLUtils.texImage2D(GLES20.GL_TEXTURE_2D, 0, bitmap, 0)
    bitmap.recycle()
    return ids[0]
  }

  private fun link() {
    fun compile(type: Int, src: String): Int {
      val shader = GLES20.glCreateShader(type)
      GLES20.glShaderSource(shader, src)
      GLES20.glCompileShader(shader)
      val ok = IntArray(1)
      GLES20.glGetShaderiv(shader, GLES20.GL_COMPILE_STATUS, ok, 0)
      if (ok[0] != GLES20.GL_TRUE) {
        val log = GLES20.glGetShaderInfoLog(shader)
        GLES20.glDeleteShader(shader)
        throw IllegalStateException("overlay shader compile: $log")
      }
      return shader
    }
    val vs = compile(GLES20.GL_VERTEX_SHADER, VERTEX)
    val fs = compile(GLES20.GL_FRAGMENT_SHADER, FRAGMENT)
    program = GLES20.glCreateProgram()
    GLES20.glAttachShader(program, vs)
    GLES20.glAttachShader(program, fs)
    GLES20.glLinkProgram(program)
    GLES20.glDeleteShader(vs)
    GLES20.glDeleteShader(fs)
    aPos = GLES20.glGetAttribLocation(program, "aPos")
    aTex = GLES20.glGetAttribLocation(program, "aTex")
    uTex = GLES20.glGetUniformLocation(program, "uTex")
  }

  companion object {
    private const val TAG = "EngineOverlayLayer"
    private const val MAX_CACHED_FRAMES = 4

    private const val VERTEX = """
      attribute vec4 aPos;
      attribute vec2 aTex;
      varying vec2 vTex;
      void main() {
        gl_Position = aPos;
        vTex = aTex;
      }
    """
    private const val FRAGMENT = """
      precision mediump float;
      varying vec2 vTex;
      uniform sampler2D uTex;
      void main() {
        gl_FragColor = texture2D(uTex, vTex);
      }
    """

    private fun parse(raw: Any?): Overlay? {
      val map = raw as? Map<*, *> ?: return null
      val path = map["path"] as? String
      val sequenceDir = map["sequenceDir"] as? String
      if (path == null && sequenceDir == null) return null
      val spans = (map["spans"] as? List<*>).orEmpty().mapNotNull { entry ->
        val span = entry as? Map<*, *> ?: return@mapNotNull null
        val start = (span["startMs"] as? Number)?.toLong() ?: return@mapNotNull null
        val end = (span["endMs"] as? Number)?.toLong() ?: return@mapNotNull null
        Span(start, end, (span["sourceStartMs"] as? Number)?.toLong() ?: start)
      }
      return Overlay(
        path = path,
        sequenceDir = sequenceDir,
        frameCount = (map["frameCount"] as? Number)?.toInt() ?: 0,
        overlayStartMs = (map["overlayStartMs"] as? Number)?.toLong() ?: 0L,
        entranceDurationMs = (map["entranceDurationMs"] as? Number)?.toLong() ?: 0L,
        loop = map["loop"] as? Boolean ?: false,
        spans = spans,
        rasterWidth = (map["rasterWidth"] as? Number)?.toFloat() ?: 0f,
        rasterHeight = (map["rasterHeight"] as? Number)?.toFloat() ?: 0f,
        rect = parseRect(map["rect"]),
        frameRects = (map["frameRects"] as? List<*>).orEmpty().map { parseRect(it) },
      )
    }

    /** `[x, y, w, h]` in raster pixels, or null. */
    internal fun parseRect(raw: Any?): FloatArray? {
      val values = (raw as? List<*>)?.map { (it as? Number)?.toFloat() ?: return null }
        ?: return null
      return if (values.size == 4) values.toFloatArray() else null
    }

    internal fun entranceFrameIndex(
      elapsedMs: Long,
      durationMs: Long,
      frameCount: Int,
      loop: Boolean,
    ): Int {
      if (frameCount <= 1) return 0
      if (loop) {
        if (durationMs <= 0) return 0
        val t = if (elapsedMs < 0) 0L else elapsedMs % durationMs
        val index = (t.toDouble() / durationMs * frameCount).toInt()
        return min(frameCount - 1, max(0, index))
      }
      if (durationMs <= 0 || elapsedMs >= durationMs) return frameCount - 1
      if (elapsedMs <= 0) return 0
      val progress = elapsedMs.toDouble() / durationMs
      val index = (progress * (frameCount - 1)).roundToInt()
      return min(frameCount - 1, max(0, index))
    }
  }
}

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
 * overlay to a transparent PNG the size of the canvas (or a frame_0001.png …
 * sequence for entrance animations and GIF stickers), so a visible overlay is
 * one full-frame alpha quad. Visibility and frame choice follow iOS export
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
  )

  private val items: List<Overlay> = overlays.mapNotNull { parse(it) }
  private val stillTextures = HashMap<String, Int>()
  private val frameTextures = LinkedHashMap<String, Int>()
  private var program = 0
  private var aPos = 0
  private var uTex = 0
  private val quad: FloatBuffer = ByteBuffer.allocateDirect(8 * 4)
    .order(ByteOrder.nativeOrder())
    .asFloatBuffer()
    .put(floatArrayOf(-1f, -1f, 1f, -1f, -1f, 1f, 1f, 1f))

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
    quad.position(0)
    GLES20.glEnableVertexAttribArray(aPos)
    GLES20.glVertexAttribPointer(aPos, 2, GLES20.GL_FLOAT, false, 0, quad)
    for (overlay in visible) {
      val texture = textureFor(overlay, positionMs) ?: continue
      GLES20.glBindTexture(GLES20.GL_TEXTURE_2D, texture)
      GLES20.glDrawArrays(GLES20.GL_TRIANGLE_STRIP, 0, 4)
    }
    GLES20.glDisableVertexAttribArray(aPos)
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

  private fun textureFor(overlay: Overlay, ms: Long): Int? {
    overlay.path?.let { path ->
      stillTextures[path]?.let { return it }
      val texture = upload(path) ?: return null
      stillTextures[path] = texture
      return texture
    }
    val path = sequenceFramePath(overlay, ms) ?: return null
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
  private fun sequenceFramePath(overlay: Overlay, ms: Long): String? {
    val dir = overlay.sequenceDir ?: return null
    if (overlay.frameCount <= 0) return null
    val span = overlay.spans.firstOrNull { ms >= it.startMs && ms < it.endMs }
      ?: overlay.spans.firstOrNull()
    val exportStart = span?.startMs ?: 0L
    val sourceStart = span?.sourceStartMs ?: exportStart
    val elapsed = max(0L, sourceStart - overlay.overlayStartMs + ms - exportStart)
    val index = entranceFrameIndex(
      elapsedMs = elapsed,
      durationMs = overlay.entranceDurationMs,
      frameCount = overlay.frameCount,
      loop = overlay.loop,
    )
    return String.format("%s/frame_%04d.png", dir, index + 1)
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
    uTex = GLES20.glGetUniformLocation(program, "uTex")
  }

  companion object {
    private const val TAG = "EngineOverlayLayer"
    private const val MAX_CACHED_FRAMES = 4

    // PNG row 0 is the top; the quad's vTex is y-up, so flip v.
    private const val VERTEX = """
      attribute vec4 aPos;
      varying vec2 vTex;
      void main() {
        gl_Position = aPos;
        vTex = vec2(aPos.x * 0.5 + 0.5, 0.5 - aPos.y * 0.5);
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
      )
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

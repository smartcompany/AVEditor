package com.smartcompany.aveditor.nativevideo

import android.graphics.Bitmap
import android.graphics.BitmapFactory
import android.graphics.Matrix
import android.graphics.SurfaceTexture
import android.media.ExifInterface
import android.opengl.EGL14
import android.opengl.EGLConfig
import android.opengl.EGLContext
import android.opengl.EGLDisplay
import android.opengl.EGLExt
import android.opengl.EGLSurface
import android.opengl.GLES11Ext
import android.opengl.GLES20
import android.opengl.GLUtils
import android.view.Surface
import java.nio.ByteBuffer
import java.nio.ByteOrder
import java.nio.FloatBuffer

/**
 * Samples decoder OES textures and draws the composed frame into the Flutter
 * [SurfaceTexture] window. Runs on a dedicated GL thread owned by
 * [TimelineEngineSession].
 */
internal class EngineCompositor {
  private var eglDisplay: EGLDisplay = EGL14.EGL_NO_DISPLAY
  private var eglContext: EGLContext = EGL14.EGL_NO_CONTEXT
  private var eglSurface: EGLSurface = EGL14.EGL_NO_SURFACE
  private var program = 0
  private var aPos = 0
  private val uniforms = HashMap<String, Int>()
  private var texA = 0
  private var texB = 0
  private var stA: SurfaceTexture? = null
  private var stB: SurfaceTexture? = null
  var surfaceA: Surface? = null
    private set
  var surfaceB: Surface? = null
    private set
  private val quad: FloatBuffer = ByteBuffer.allocateDirect(8 * 4)
    .order(ByteOrder.nativeOrder())
    .asFloatBuffer()
    .put(floatArrayOf(-1f, -1f, 1f, -1f, -1f, 1f, 1f, 1f))
  private var ready = false
  // Until a decoder frame lands, assume the usual decoder transform (a
  // vertical flip); identity drew the very first picture upside down.
  private val matA = FLIP_Y.copyOf()
  private val matB = FLIP_Y.copyOf()

  /**
   * Preview only: called (on the thread that created this compositor) when a
   * decoder frame reaches its texture. A paused preview composes once per
   * seek, and that compose can run before the frame lands — then nothing
   * redraws it and a half-initialised picture stays up.
   */
  var onDecoderFrame: (() -> Unit)? = null

  /** Export compositor (frames are encoded, never shown). Set before [init]. */
  var exportMode = false
  /**
   * Galaxy A30 (Mali): the first picture composed from a decoder texture
   * comes out as raw YUV-in-RGB (green sky, pink clouds); composing the same
   * picture again is right. The preview hides it by redrawing shortly after
   * (onFirstFrame), but export encodes every composed frame, so it composes
   * the first video picture once unpresented, then for real.
   */
  private var dryRunDone = false
  // Clip each track last showed; kept through rounding gaps between pieces.
  private val lastLayer = arrayOfNulls<EngineLayer>(2)
  // Photo clips: GL textures by path (a timeline rarely shows more than two at once).
  private val imageTextures = LinkedHashMap<String, Int>(4, 0.75f, true)

  /** Export only: text / stickers drawn over each frame (preview uses Flutter). */
  var overlays: EngineOverlayLayer? = null

  /**
   * Export only: 4x5 colour matrix for the picture (offsets 0-255), under the
   * overlays; null = unchanged. The preview's colours are changed by Flutter.
   */
  var colorMatrix: FloatArray? = null

  /** Export only: beat hits, over [colorMatrix] and under the overlays. */
  var beatMotion: BeatMotionTrack? = null

  fun init(output: Surface, width: Int, height: Int) {
    eglDisplay = EGL14.eglGetDisplay(EGL14.EGL_DEFAULT_DISPLAY)
    val ver = IntArray(2)
    EGL14.eglInitialize(eglDisplay, ver, 0, ver, 1)
    // RECORDABLE: an encoder input surface (export) only receives frames
    // from a recordable config on many devices (Exynos/Mali among them);
    // emulators accept any config, which hid this.
    val recordable = intArrayOf(
      EGL14.EGL_RED_SIZE, 8,
      EGL14.EGL_GREEN_SIZE, 8,
      EGL14.EGL_BLUE_SIZE, 8,
      EGL14.EGL_RENDERABLE_TYPE, EGL14.EGL_OPENGL_ES2_BIT,
      EGL_RECORDABLE_ANDROID, 1,
      EGL14.EGL_NONE,
    )
    val plain = intArrayOf(
      EGL14.EGL_RED_SIZE, 8,
      EGL14.EGL_GREEN_SIZE, 8,
      EGL14.EGL_BLUE_SIZE, 8,
      EGL14.EGL_RENDERABLE_TYPE, EGL14.EGL_OPENGL_ES2_BIT,
      EGL14.EGL_NONE,
    )
    val configs = arrayOfNulls<EGLConfig>(1)
    val num = IntArray(1)
    EGL14.eglChooseConfig(eglDisplay, recordable, 0, configs, 0, 1, num, 0)
    if (num[0] < 1 || configs[0] == null) {
      android.util.Log.w("NativeVideoEngine", "no recordable EGL config; using plain")
      EGL14.eglChooseConfig(eglDisplay, plain, 0, configs, 0, 1, num, 0)
    }
    val ctxAttr = intArrayOf(EGL14.EGL_CONTEXT_CLIENT_VERSION, 2, EGL14.EGL_NONE)
    eglContext = EGL14.eglCreateContext(
      eglDisplay, configs[0], EGL14.EGL_NO_CONTEXT, ctxAttr, 0,
    )
    val surfAttr = intArrayOf(EGL14.EGL_NONE)
    eglSurface = EGL14.eglCreateWindowSurface(eglDisplay, configs[0], output, surfAttr, 0)
    if (eglSurface == EGL14.EGL_NO_SURFACE) {
      throw IllegalStateException("eglCreateWindowSurface 0x${Integer.toHexString(EGL14.eglGetError())}")
    }
    EGL14.eglMakeCurrent(eglDisplay, eglSurface, eglSurface, eglContext)
    EGL14.eglSurfaceAttrib(
      eglDisplay, eglSurface, EGL14.EGL_SWAP_BEHAVIOR, EGL14.EGL_BUFFER_PRESERVED,
    )

    texA = genOesTex()
    texB = genOesTex()
    val looper = android.os.Looper.myLooper()
    val handler = if (looper != null) android.os.Handler(looper) else null
    stA = SurfaceTexture(texA).also {
      it.setDefaultBufferSize(width, height)
      it.setOnFrameAvailableListener({ onDecoderFrame?.invoke() }, handler)
      surfaceA = Surface(it)
    }
    stB = SurfaceTexture(texB).also {
      it.setDefaultBufferSize(width, height)
      it.setOnFrameAvailableListener({ onDecoderFrame?.invoke() }, handler)
      surfaceB = Surface(it)
    }
    program = link(VERTEX, FRAGMENT)
    aPos = GLES20.glGetAttribLocation(program, "aPos")
    uniforms.clear()
    ready = true
  }

  /**
   * [blend] is the resolved transition pose for this frame when both tracks
   * are on screen; null draws whichever single track [mask] names.
   * [presentationNs] stamps the frame for an encoder input surface; without it
   * EGL uses the wall clock, so an export would last as long as it took to run.
   * [overlayMs] is the timeline time [overlays] are drawn for.
   */
  fun draw(
    mask: Int,
    blend: BlendDraw?,
    presentationNs: Long? = null,
    overlayMs: Long? = null,
    layerA: EngineLayer? = null,
    layerB: EngineLayer? = null,
  ) {
    if (!ready) return
    // Export, first picture with video: compose it once without presenting,
    // then again for real (see dryRunDone).
    if (exportMode && !dryRunDone && mask != 0) {
      dryRunDone = true
      drawFrame(mask, blend, null, overlayMs, layerA, layerB, present = false)
    }
    drawFrame(mask, blend, presentationNs, overlayMs, layerA, layerB, present = true)
  }

  private fun drawFrame(
    mask: Int,
    blend: BlendDraw?,
    presentationNs: Long?,
    overlayMs: Long?,
    layerA: EngineLayer?,
    layerB: EngineLayer?,
    present: Boolean,
  ) {
    EGL14.eglMakeCurrent(eglDisplay, eglSurface, eglSurface, eglContext)
    try {
      stA?.updateTexImage()
      stA?.getTransformMatrix(matA)
    } catch (_: Exception) {
    }
    try {
      stB?.updateTexImage()
      stB?.getTransformMatrix(matB)
    } catch (_: Exception) {
    }
    if (layerA != null) lastLayer[0] = layerA
    if (layerB != null) lastLayer[1] = layerB

    val w = IntArray(1)
    val h = IntArray(1)
    EGL14.eglQuerySurface(eglDisplay, eglSurface, EGL14.EGL_WIDTH, w, 0)
    EGL14.eglQuerySurface(eglDisplay, eglSurface, EGL14.EGL_HEIGHT, h, 0)
    GLES20.glViewport(0, 0, w[0].coerceAtLeast(1), h[0].coerceAtLeast(1))
    GLES20.glClearColor(0f, 0f, 0f, 1f)
    GLES20.glClear(GLES20.GL_COLOR_BUFFER_BIT)
    // No picture (music/text past video EOF) → leave the clear black.
    if (mask == 0) {
      if (overlayMs != null) overlays?.draw(overlayMs)
      if (!present) return
      if (presentationNs != null) {
        EGLExt.eglPresentationTimeANDROID(eglDisplay, eglSurface, presentationNs)
      }
      EGL14.eglSwapBuffers(eglDisplay, eglSurface)
      return
    }
    GLES20.glUseProgram(program)

    val dual = mask and 1 != 0 && mask and 2 != 0
    val toBlack = blend?.toBlack == true
    // Solo incoming track: swap units so mode 0 (copy side 0) shows track B.
    // Side 0 of the shader is always the outgoing clip. Solo track 1, and a
    // blend whose outgoing clip sits on track 1 (2nd, 4th… transition), swap units.
    val soloB = !dual && mask and 2 != 0
    val swap = soloB || ((dual || toBlack) && blend?.outgoingTrack == 1)
    val d = when {
      dual || toBlack -> blend ?: BlendDraw(mode = 1, alphaA = 1f, alphaB = 1f)
      else -> BlendDraw()
    }
    GLES20.glActiveTexture(GLES20.GL_TEXTURE0)
    GLES20.glBindTexture(GLES11Ext.GL_TEXTURE_EXTERNAL_OES, if (swap) texB else texA)
    GLES20.glActiveTexture(GLES20.GL_TEXTURE1)
    GLES20.glBindTexture(GLES11Ext.GL_TEXTURE_EXTERNAL_OES, if (swap) texA else texB)
    u1i("uTex", 0)
    u1i("uIncoming", 1)
    // Per-clip fit (letterbox), decoder orientation and photo textures.
    // Side 0 of the shader is texture unit 0, which holds track B when swapped.
    val canvasAspect = w[0].coerceAtLeast(1).toFloat() / h[0].coerceAtLeast(1).toFloat()
    val side0 = if (swap) 1 else 0
    bindSide("A", lastLayer[side0], if (swap) matB else matA, GLES20.GL_TEXTURE3, 3, canvasAspect)
    bindSide("B", lastLayer[1 - side0], if (swap) matA else matB, GLES20.GL_TEXTURE4, 4, canvasAspect)
    u1i("uMode", if (dual || toBlack) d.mode else 0)
    u1f("uAspect", w[0].coerceAtLeast(1).toFloat() / h[0].coerceAtLeast(1).toFloat())
    u1f("uT", d.t.coerceIn(0f, 1f))
    u1i("uEdge", d.edge)
    u1f("uAlphaA", d.alphaA)
    u1f("uAlphaB", d.alphaB)
    u1f("uScaleA", d.scaleA)
    u1f("uScaleB", d.scaleB)
    u1f("uRotA", d.rotA)
    u1f("uRotB", d.rotB)
    u2f("uTransA", d.txA, d.tyA)
    u2f("uTransB", d.txB, d.tyB)
    u1f("uBlurA", d.blurA)
    u1f("uBlurB", d.blurB)
    u1f("uZoomA", if (d.zoomA) 1f else 0f)
    u1f("uZoomB", if (d.zoomB) 1f else 0f)
    u1f("uWipeA", d.wipeA)
    u1f("uWipeB", d.wipeB)
    u1i("uWipeEdgeA", d.wipeEdgeA)
    u1i("uWipeEdgeB", d.wipeEdgeB)
    u1f("uBright", d.bright)
    u1f("uWhite", if (d.white) 1f else 0f)
    u1f("uIncomingBlack", if (d.toBlack) 1f else 0f)
    u1f("uRipple", d.ripple)
    u1f("uRippleAmount", d.rippleAmount)
    u1f("uAOnTop", if (d.aOnTop) 1f else 0f)
    u1f("uCircleIncoming", if (d.circleIncoming) 1f else 0f)
    u1f("uCols", d.cols)
    u1f("uRows", d.rows)
    u1f("uGap", d.gap)
    u1f("uStagger", d.stagger)
    u1f("uRotYFrom", d.rotYFrom)
    u1f("uRotYTo", d.rotYTo)
    u1f("uHasFlip", if (d.hasFlip) 1f else 0f)
    u1f("uFlipFront", d.flipFront)
    u1i("uEase", d.ease)
    u1f("uReverse", if (d.reverse) 1f else 0f)
    u1f("uScaleFrom", d.scaleFrom)
    u1f("uScaleTo", d.scaleTo)
    u2f("uOffA", d.offAx, d.offAy)
    u2f("uOffB", d.offBx, d.offBy)

    // vTex counts upwards, Dart's shift downwards.
    val hit = overlayMs?.let { beatMotion?.poseAt(it) }
    GLES20.glUniform3f(loc("uHit"), hit?.scale ?: 1f, hit?.dx ?: 0f, -(hit?.dy ?: 0f))
    u1f("uFlash", hit?.white ?: 0f)

    val grade = colorMatrix
    u1f("uGraded", if (grade != null) 1f else 0f)
    if (grade != null) {
      GLES20.glUniform3f(loc("uGradeR"), grade[0], grade[1], grade[2])
      GLES20.glUniform3f(loc("uGradeG"), grade[5], grade[6], grade[7])
      GLES20.glUniform3f(loc("uGradeB"), grade[10], grade[11], grade[12])
      GLES20.glUniform3f(loc("uGradeBias"), grade[4] / 255f, grade[9] / 255f, grade[14] / 255f)
    }

    quad.position(0)
    GLES20.glEnableVertexAttribArray(aPos)
    GLES20.glVertexAttribPointer(aPos, 2, GLES20.GL_FLOAT, false, 0, quad)
    GLES20.glDrawArrays(GLES20.GL_TRIANGLE_STRIP, 0, 4)
    GLES20.glDisableVertexAttribArray(aPos)
    if (overlayMs != null) overlays?.draw(overlayMs)
    if (!present) {
      GLES20.glFinish()
      return
    }
    if (presentationNs != null) {
      EGLExt.eglPresentationTimeANDROID(eglDisplay, eglSurface, presentationNs)
    }
    if (!EGL14.eglSwapBuffers(eglDisplay, eglSurface) && !swapErrorLogged) {
      swapErrorLogged = true
      android.util.Log.e(
        "NativeVideoEngine",
        "eglSwapBuffers failed 0x${Integer.toHexString(EGL14.eglGetError())}",
      )
    }
    // The preview's first buffer is shown with red and blue swapped on some
    // devices (Galaxy A30), and a paused preview posts nothing after it.
    // Ask for the same picture again shortly so that buffer is replaced.
    // Swapping twice back to back blocked this thread there, so it is
    // scheduled. Export frames (presentationNs set) are never repeated.
    if (presentationNs == null && ++framesPosted == 1) onFirstFrame?.invoke()
  }

  /** Preview only: run after the first picture is posted (see draw). */
  var onFirstFrame: (() -> Unit)? = null

  private var swapErrorLogged = false
  private var framesPosted = 0

  private fun bindSide(
    side: String,
    layer: EngineLayer?,
    oesMatrix: FloatArray,
    unit: Int,
    unitIndex: Int,
    canvasAspect: Float,
  ) {
    var fx = 1f
    var fy = 1f
    if (layer != null && layer.width > 0 && layer.height > 0) {
      val clipAspect = layer.width.toFloat() / layer.height.toFloat()
      // The canvas has even sides, a crop has any: fill it instead of leaving a
      // hairline of black along one edge.
      val fills = layer.frame != null && kotlin.math.abs(clipAspect / canvasAspect - 1f) < 0.01f
      when {
        fills -> Unit
        clipAspect > canvasAspect -> fy = canvasAspect / clipAspect
        else -> fx = clipAspect / canvasAspect
      }
    }
    val (pickX, pickY) = (layer?.frame ?: ClipFrame.WHOLE).pick()
    GLES20.glUniform3fv(loc("uPickX$side"), 1, pickX, 0)
    GLES20.glUniform3fv(loc("uPickY$side"), 1, pickY, 0)
    u2f("uFit$side", fx, fy)
    GLES20.glUniformMatrix4fv(loc("uMat$side"), 1, false, oesMatrix, 0)
    val tex = if (layer?.isImage == true) imageTexture(layer.path) else 0
    u1f("uIsImg$side", if (tex != 0) 1f else 0f)
    GLES20.glActiveTexture(unit)
    GLES20.glBindTexture(GLES20.GL_TEXTURE_2D, tex)
    u1i("uImg$side", unitIndex)
  }

  fun hasImage(path: String): Boolean = imageTextures.containsKey(path)

  /** Uploads a photo decoded off the GL thread ahead of its cut (GL thread). */
  fun uploadImage(path: String, bitmap: Bitmap) {
    if (!ready || imageTextures.containsKey(path)) {
      bitmap.recycle()
      return
    }
    EGL14.eglMakeCurrent(eglDisplay, eglSurface, eglSurface, eglContext)
    upload(path, bitmap)
  }

  private fun imageTexture(path: String): Int {
    imageTextures[path]?.let { return it }
    val bitmap = decodeOriented(path) ?: return 0
    return upload(path, bitmap)
  }

  private fun upload(path: String, bitmap: Bitmap): Int {
    val ids = IntArray(1)
    GLES20.glGenTextures(1, ids, 0)
    GLES20.glActiveTexture(GLES20.GL_TEXTURE5)
    GLES20.glBindTexture(GLES20.GL_TEXTURE_2D, ids[0])
    GLES20.glTexParameteri(GLES20.GL_TEXTURE_2D, GLES20.GL_TEXTURE_MIN_FILTER, GLES20.GL_LINEAR)
    GLES20.glTexParameteri(GLES20.GL_TEXTURE_2D, GLES20.GL_TEXTURE_MAG_FILTER, GLES20.GL_LINEAR)
    GLES20.glTexParameteri(GLES20.GL_TEXTURE_2D, GLES20.GL_TEXTURE_WRAP_S, GLES20.GL_CLAMP_TO_EDGE)
    GLES20.glTexParameteri(GLES20.GL_TEXTURE_2D, GLES20.GL_TEXTURE_WRAP_T, GLES20.GL_CLAMP_TO_EDGE)
    GLUtils.texImage2D(GLES20.GL_TEXTURE_2D, 0, bitmap, 0)
    bitmap.recycle()
    imageTextures[path] = ids[0]
    while (imageTextures.size > 4) {
      val eldest = imageTextures.entries.iterator().next()
      GLES20.glDeleteTextures(1, intArrayOf(eldest.value), 0)
      imageTextures.remove(eldest.key)
    }
    return ids[0]
  }

  /** Photo decoded at most [MAX_IMAGE_SIDE] on its long side, EXIF rotation applied. */
  fun decodeOriented(path: String): Bitmap? {
    val bounds = BitmapFactory.Options().apply { inJustDecodeBounds = true }
    BitmapFactory.decodeFile(path, bounds)
    if (bounds.outWidth <= 0 || bounds.outHeight <= 0) return null
    var sample = 1
    while (maxOf(bounds.outWidth, bounds.outHeight) / (sample * 2) >= MAX_IMAGE_SIDE) sample *= 2
    val decoded = BitmapFactory.decodeFile(
      path,
      BitmapFactory.Options().apply { inSampleSize = sample },
    ) ?: return null
    val orientation = try {
      ExifInterface(path).getAttributeInt(
        ExifInterface.TAG_ORIENTATION,
        ExifInterface.ORIENTATION_NORMAL,
      )
    } catch (_: Exception) {
      ExifInterface.ORIENTATION_NORMAL
    }
    val m = Matrix()
    when (orientation) {
      ExifInterface.ORIENTATION_ROTATE_90 -> m.postRotate(90f)
      ExifInterface.ORIENTATION_ROTATE_180 -> m.postRotate(180f)
      ExifInterface.ORIENTATION_ROTATE_270 -> m.postRotate(270f)
      ExifInterface.ORIENTATION_FLIP_HORIZONTAL -> m.postScale(-1f, 1f)
      ExifInterface.ORIENTATION_FLIP_VERTICAL -> m.postScale(1f, -1f)
      ExifInterface.ORIENTATION_TRANSPOSE -> {
        m.postRotate(90f)
        m.postScale(-1f, 1f)
      }
      ExifInterface.ORIENTATION_TRANSVERSE -> {
        m.postRotate(270f)
        m.postScale(-1f, 1f)
      }
      else -> return decoded
    }
    val rotated = Bitmap.createBitmap(decoded, 0, 0, decoded.width, decoded.height, m, true)
    if (rotated != decoded) decoded.recycle()
    return rotated
  }

  private fun loc(name: String): Int =
    uniforms.getOrPut(name) { GLES20.glGetUniformLocation(program, name) }

  private fun u1f(name: String, v: Float) = GLES20.glUniform1f(loc(name), v)

  private fun u1i(name: String, v: Int) = GLES20.glUniform1i(loc(name), v)

  private fun u2f(name: String, x: Float, y: Float) = GLES20.glUniform2f(loc(name), x, y)

  fun release() {
    if (ready) {
      EGL14.eglMakeCurrent(eglDisplay, eglSurface, eglSurface, eglContext)
      overlays?.release()
      for (tex in imageTextures.values) GLES20.glDeleteTextures(1, intArrayOf(tex), 0)
    }
    imageTextures.clear()
    lastLayer.fill(null)
    overlays = null
    onDecoderFrame = null
    onFirstFrame = null
    stA?.setOnFrameAvailableListener(null)
    stB?.setOnFrameAvailableListener(null)
    surfaceA?.release()
    surfaceB?.release()
    surfaceA = null
    surfaceB = null
    stA?.release()
    stB?.release()
    stA = null
    stB = null
    if (program != 0) GLES20.glDeleteProgram(program)
    program = 0
    if (eglDisplay != EGL14.EGL_NO_DISPLAY) {
      EGL14.eglMakeCurrent(
        eglDisplay, EGL14.EGL_NO_SURFACE, EGL14.EGL_NO_SURFACE, EGL14.EGL_NO_CONTEXT,
      )
      if (eglSurface != EGL14.EGL_NO_SURFACE) EGL14.eglDestroySurface(eglDisplay, eglSurface)
      if (eglContext != EGL14.EGL_NO_CONTEXT) EGL14.eglDestroyContext(eglDisplay, eglContext)
      EGL14.eglTerminate(eglDisplay)
    }
    eglDisplay = EGL14.EGL_NO_DISPLAY
    eglContext = EGL14.EGL_NO_CONTEXT
    eglSurface = EGL14.EGL_NO_SURFACE
    ready = false
  }

  private fun genOesTex(): Int {
    val ids = IntArray(1)
    GLES20.glGenTextures(1, ids, 0)
    GLES20.glBindTexture(GLES11Ext.GL_TEXTURE_EXTERNAL_OES, ids[0])
    GLES20.glTexParameteri(
      GLES11Ext.GL_TEXTURE_EXTERNAL_OES, GLES20.GL_TEXTURE_MIN_FILTER, GLES20.GL_LINEAR,
    )
    GLES20.glTexParameteri(
      GLES11Ext.GL_TEXTURE_EXTERNAL_OES, GLES20.GL_TEXTURE_MAG_FILTER, GLES20.GL_LINEAR,
    )
    GLES20.glTexParameteri(
      GLES11Ext.GL_TEXTURE_EXTERNAL_OES, GLES20.GL_TEXTURE_WRAP_S, GLES20.GL_CLAMP_TO_EDGE,
    )
    GLES20.glTexParameteri(
      GLES11Ext.GL_TEXTURE_EXTERNAL_OES, GLES20.GL_TEXTURE_WRAP_T, GLES20.GL_CLAMP_TO_EDGE,
    )
    return ids[0]
  }

  private fun link(vertex: String, fragment: String): Int {
    fun compile(type: Int, src: String): Int {
      val s = GLES20.glCreateShader(type)
      GLES20.glShaderSource(s, src)
      GLES20.glCompileShader(s)
      val ok = IntArray(1)
      GLES20.glGetShaderiv(s, GLES20.GL_COMPILE_STATUS, ok, 0)
      if (ok[0] != GLES20.GL_TRUE) {
        val log = GLES20.glGetShaderInfoLog(s)
        GLES20.glDeleteShader(s)
        throw IllegalStateException("engine shader compile: $log")
      }
      return s
    }
    val vs = compile(GLES20.GL_VERTEX_SHADER, vertex)
    val fs = compile(GLES20.GL_FRAGMENT_SHADER, fragment)
    val p = GLES20.glCreateProgram()
    GLES20.glAttachShader(p, vs)
    GLES20.glAttachShader(p, fs)
    GLES20.glLinkProgram(p)
    GLES20.glDeleteShader(vs)
    GLES20.glDeleteShader(fs)
    return p
  }

  companion object {
    // vTex is y-up screen space, the convention of the shared transition GLSL.
    private const val VERTEX = """
      attribute vec4 aPos;
      varying vec2 vTex;
      // Beat hits: scale, shift right, shift up. 1, 0, 0 = still.
      uniform vec3 uHit;
      void main() {
        gl_Position = aPos;
        vTex = (aPos.xy * 0.5 - uHit.yz) / uHit.x + 0.5;
      }
    """
    private const val MAX_IMAGE_SIDE = 1920
    private const val EGL_RECORDABLE_ANDROID = 0x3142
    private val FLIP_Y = floatArrayOf(1f, 0f, 0f, 0f, 0f, -1f, 0f, 0f, 0f, 0f, 1f, 0f, 0f, 1f, 0f, 1f)

    // Like TransitionBlendGlsl.SAMPLE_OES, plus what a multi-clip timeline
    // needs per side: letterbox fit into the canvas, the decoder's
    // SurfaceTexture transform (orientation), and photo clips as 2D textures.
    private const val SAMPLE_ENGINE = """
      uniform vec2 uFitA;
      uniform vec2 uFitB;
      // Crop and turn: source point for a point of the framed picture.
      uniform vec3 uPickXA;
      uniform vec3 uPickYA;
      uniform vec3 uPickXB;
      uniform vec3 uPickYB;
      uniform mat4 uMatA;
      uniform mat4 uMatB;
      uniform float uIsImgA;
      uniform float uIsImgB;
      uniform sampler2D uImgA;
      uniform sampler2D uImgB;

      vec4 take(vec2 uv, float side) {
        if (uv.x < 0.0 || uv.x > 1.0 || uv.y < 0.0 || uv.y > 1.0) return vec4(0.0);
        if (side > 0.5 && uIncomingBlack > 0.5) return vec4(0.0, 0.0, 0.0, 1.0);
        vec2 fit = side > 0.5 ? uFitB : uFitA;
        vec2 f = (uv - vec2(0.5)) / fit + vec2(0.5);
        if (f.x < 0.0 || f.x > 1.0 || f.y < 0.0 || f.y > 1.0) return vec4(0.0, 0.0, 0.0, 1.0);
        vec3 p = vec3(f, 1.0);
        f = side > 0.5
          ? vec2(dot(uPickXB, p), dot(uPickYB, p))
          : vec2(dot(uPickXA, p), dot(uPickYA, p));
        if (side > 0.5) {
          if (uIsImgB > 0.5) return texture2D(uImgB, vec2(f.x, 1.0 - f.y));
          return texture2D(uIncoming, (uMatB * vec4(f, 0.0, 1.0)).xy);
        }
        if (uIsImgA > 0.5) return texture2D(uImgA, vec2(f.x, 1.0 - f.y));
        return texture2D(uTex, (uMatA * vec4(f, 0.0, 1.0)).xy);
      }

      vec4 sampleRaw(vec2 uv) {
        return take(uv, 0.0);
      }

"""
    // Runs after the shared transition shader, whose main() returns early in
    // several places. Same arithmetic as Flutter's ColorFilter.matrix.
    private const val GRADE = """
      uniform float uGraded;
      uniform vec3 uGradeR;
      uniform vec3 uGradeG;
      uniform vec3 uGradeB;
      uniform vec3 uGradeBias;
      uniform float uFlash;

      void main() {
        blendMain();
        if (uGraded > 0.5) {
          vec3 c = gl_FragColor.rgb;
          gl_FragColor.rgb = clamp(
            vec3(dot(uGradeR, c), dot(uGradeG, c), dot(uGradeB, c)) + uGradeBias,
            0.0,
            1.0
          );
        }
        if (uFlash > 0.0) gl_FragColor.rgb = mix(gl_FragColor.rgb, vec3(1.0), uFlash);
      }
"""
    private val FRAGMENT = TransitionBlendGlsl.HEAD_OES + TransitionBlendGlsl.UNIFORMS +
      SAMPLE_ENGINE + TransitionBlendGlsl.BODY.replace("void main()", "void blendMain()") + GRADE
  }
}

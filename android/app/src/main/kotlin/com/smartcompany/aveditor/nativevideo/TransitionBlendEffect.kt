package com.smartcompany.aveditor.nativevideo

import android.content.Context
import android.opengl.GLES20
import android.util.Log
import androidx.media3.common.VideoFrameProcessingException
import androidx.media3.common.util.GlUtil
import androidx.media3.common.util.Size
import androidx.media3.common.util.UnstableApi
import androidx.media3.effect.BaseGlShaderProgram
import androidx.media3.effect.GlEffect
import androidx.media3.effect.GlShaderProgram
import java.nio.ByteBuffer
import java.nio.ByteOrder
import kotlin.math.abs
import kotlin.math.max

/**
 * Draws the same transition decision tree as iOS [ExportFrameCompositor]:
 * doorway, puzzle, ripple, mosaic cells, wipe, blur, and pose layers.
 * The Media3 compositor places outgoing on the left half and incoming on the
 * right half during a blend. This pass paints the final frame.
 */
@UnstableApi
internal class TransitionBlendEffect(
  private val mix: TimelineMix,
) : GlEffect {
  override fun toGlShaderProgram(context: Context, useHdr: Boolean): GlShaderProgram {
    return TransitionBlendProgram(useHdr, mix)
  }
}

@UnstableApi
private class TransitionBlendProgram(
  useHdr: Boolean,
  private val mix: TimelineMix,
) : BaseGlShaderProgram(useHdr, 1) {
  private var program = 0
  private var position = 0
  private var drawLogs = 0
  private var lastDrawKey = ""
  private var drawnBlendStart = -1L
  private var drawnSplit = false
  private val quad = ByteBuffer.allocateDirect(8 * 4)
    .order(ByteOrder.nativeOrder())
    .asFloatBuffer()
    .apply {
      put(floatArrayOf(-1f, -1f, 1f, -1f, -1f, 1f, 1f, 1f))
      position(0)
    }

  override fun configure(inputWidth: Int, inputHeight: Int): Size {
    return Size(inputWidth, inputHeight)
  }

  override fun drawFrame(inputTexId: Int, presentationTimeUs: Long) {
    ensureProgram()
    val ms = presentationTimeUs / 1000L
    val blend = mix.blends.firstOrNull { ms >= it.startMs && ms < it.startMs + it.durationMs }
    val t = if (blend == null || blend.durationMs <= 0L) {
      0f
    } else {
      ((ms - blend.startMs).toFloat() / blend.durationMs.toFloat()).coerceIn(0f, 1f)
    }
    val draw = if (blend == null) {
      BlendDraw()
    } else {
      resolveBlend(blend, t).also { it.toBlack = blend.toBlack }
    }
    // Preview and export share the packed compositor frame (left=out, right=in).
    val packed = blend != null && mix.sourcePath.isEmpty()
    val mode = if (packed) draw.mode else MODE_COPY
    val key = "${blend?.startMs ?: -1}:$mode:${ms / 250}:$packed"
    if (drawLogs < 24 || key != lastDrawKey) {
      Log.i(
        "NativeVideoEngine",
        "blendShader tUs=$presentationTimeUs ms=$ms mode=$mode " +
          "packed=$packed t=$t " +
          "effect=${blend?.effect ?: "-"} kind=${blend?.kind ?: "-"} " +
          "windows=${mix.blends.joinToString { "${it.startMs}+${it.durationMs}" }}",
      )
      // #region agent log
      if (drawLogs < 16) {
        DebugAgentLog.log(
          "TransitionBlendProgram.drawFrame",
          "blend.draw",
          hypothesisId = "E",
          runId = "post-fix",
          data = mapOf(
            "ms" to ms,
            "mode" to mode,
            "packed" to packed,
            "t" to t,
            "inBlend" to (blend != null),
            "sourceEmpty" to mix.sourcePath.isEmpty(),
            "effect" to (blend?.effect ?: "-"),
            "windows" to mix.blends.joinToString { "${it.startMs}+${it.durationMs}" },
          ),
        )
      }
      // #endregion
      drawLogs++
      lastDrawKey = key
    }
    GLES20.glUseProgram(program)
    GLES20.glActiveTexture(GLES20.GL_TEXTURE0)
    GLES20.glBindTexture(GLES20.GL_TEXTURE_2D, inputTexId)
    uniform1i("uTex", 0)
    uniform1f("uPacked", if (packed) 1f else 0f)
    uniform1f("uSplit", 0f)
    uniform1f("uIncomingFlip", 0f)
    uniform1i("uMode", mode)
    uniform1f("uT", draw.t)
    uniform1i("uEdge", draw.edge)
    uniform1f("uAlphaA", draw.alphaA)
    uniform1f("uAlphaB", draw.alphaB)
    uniform1f("uScaleA", draw.scaleA)
    uniform1f("uScaleB", draw.scaleB)
    uniform1f("uRotA", draw.rotA)
    uniform1f("uRotB", draw.rotB)
    uniform2f("uTransA", draw.txA, draw.tyA)
    uniform2f("uTransB", draw.txB, draw.tyB)
    uniform1f("uBlurA", draw.blurA)
    uniform1f("uBlurB", draw.blurB)
    uniform1f("uZoomA", if (draw.zoomA) 1f else 0f)
    uniform1f("uZoomB", if (draw.zoomB) 1f else 0f)
    uniform1f("uWipeA", draw.wipeA)
    uniform1f("uWipeB", draw.wipeB)
    uniform1i("uWipeEdgeA", draw.wipeEdgeA)
    uniform1i("uWipeEdgeB", draw.wipeEdgeB)
    uniform1f("uBright", draw.bright)
    uniform1f("uWhite", if (draw.white) 1f else 0f)
    uniform1f("uIncomingBlack", if (draw.toBlack) 1f else 0f)
    uniform1f("uRipple", draw.ripple)
    uniform1f("uRippleAmount", draw.rippleAmount)
    if (blend == null) {
      drawnBlendStart = -1L
      drawnSplit = false
    } else if (blend.startMs != drawnBlendStart) {
      drawnBlendStart = blend.startMs
      drawnSplit = packed
      Log.i(
        "NativeVideoEngine",
        "blendDraw enter ms=$ms window=${blend.startMs}+${blend.durationMs} " +
          "packed=$packed mode=$mode effect=${blend.effect}",
      )
    }
    uniform1f("uAOnTop", if (draw.aOnTop) 1f else 0f)
    uniform1f("uCircleIncoming", if (draw.circleIncoming) 1f else 0f)
    uniform1f("uCols", draw.cols)
    uniform1f("uRows", draw.rows)
    uniform1f("uGap", draw.gap)
    uniform1f("uStagger", draw.stagger)
    uniform1f("uRotYFrom", draw.rotYFrom)
    uniform1f("uRotYTo", draw.rotYTo)
    uniform1f("uHasFlip", if (draw.hasFlip) 1f else 0f)
    uniform1f("uFlipFront", draw.flipFront)
    uniform1i("uEase", draw.ease)
    uniform1f("uReverse", if (draw.reverse) 1f else 0f)
    uniform1f("uScaleFrom", draw.scaleFrom)
    uniform1f("uScaleTo", draw.scaleTo)
    uniform2f("uOffA", draw.offAx, draw.offAy)
    uniform2f("uOffB", draw.offBx, draw.offBy)
    quad.position(0)
    GLES20.glEnableVertexAttribArray(position)
    GLES20.glVertexAttribPointer(position, 2, GLES20.GL_FLOAT, false, 0, quad)
    GLES20.glDrawArrays(GLES20.GL_TRIANGLE_STRIP, 0, 4)
    GLES20.glDisableVertexAttribArray(position)
    GlUtil.checkGlError()
    mix.onDrawnMs?.invoke(ms)
  }

  override fun release() {
    super.release()
    if (program != 0) {
      GLES20.glDeleteProgram(program)
      program = 0
    }
  }

  private fun ensureProgram() {
    if (program != 0) return
    val vertex = compile(GLES20.GL_VERTEX_SHADER, VERTEX)
    val fragment = compile(GLES20.GL_FRAGMENT_SHADER, FRAGMENT)
    val linked = GLES20.glCreateProgram()
    GLES20.glAttachShader(linked, vertex)
    GLES20.glAttachShader(linked, fragment)
    GLES20.glLinkProgram(linked)
    val status = IntArray(1)
    GLES20.glGetProgramiv(linked, GLES20.GL_LINK_STATUS, status, 0)
    if (status[0] != GLES20.GL_TRUE) {
      val log = GLES20.glGetProgramInfoLog(linked)
      throw VideoFrameProcessingException("transition shader link: $log")
    }
    GLES20.glDeleteShader(vertex)
    GLES20.glDeleteShader(fragment)
    program = linked
    position = GLES20.glGetAttribLocation(program, "aFramePosition")
    Log.i("NativeVideoEngine", "blendShader linked program=$program")
  }

  private fun compile(type: Int, source: String): Int {
    val shader = GLES20.glCreateShader(type)
    GLES20.glShaderSource(shader, source)
    GLES20.glCompileShader(shader)
    val status = IntArray(1)
    GLES20.glGetShaderiv(shader, GLES20.GL_COMPILE_STATUS, status, 0)
    if (status[0] != GLES20.GL_TRUE) {
      val log = GLES20.glGetShaderInfoLog(shader)
      throw VideoFrameProcessingException("transition shader compile: $log")
    }
    return shader
  }

  private fun loc(name: String): Int = GLES20.glGetUniformLocation(program, name)

  private fun uniform1f(name: String, value: Float) {
    GLES20.glUniform1f(loc(name), value)
  }

  private fun uniform1i(name: String, value: Int) {
    GLES20.glUniform1i(loc(name), value)
  }

  private fun uniform2f(name: String, x: Float, y: Float) {
    GLES20.glUniform2f(loc(name), x, y)
  }

  companion object {
    const val MODE_COPY = 0
    const val MODE_POSE = 1
    const val MODE_WIPE = 2
    const val MODE_CIRCLE = 3
    const val MODE_SLIDE = 4
    const val MODE_DIP = 5
    const val MODE_RIPPLE = 6
    const val MODE_CELLS = 7
    const val MODE_DOORWAY = 8
    const val MODE_PUZZLE = 9

    const val VERTEX = """
      attribute vec4 aFramePosition;
      varying vec2 vTex;
      void main() {
        gl_Position = aFramePosition;
        vTex = (aFramePosition.xy + 1.0) * 0.5;
      }
    """

    const val FRAGMENT = TransitionBlendGlsl.HEAD_2D + TransitionBlendGlsl.UNIFORMS +
      TransitionBlendGlsl.SAMPLE_2D + TransitionBlendGlsl.BODY
  }
}

/**
 * GLSL for the shared transition decision tree. Media3 export samples one
 * packed 2D texture; the preview engine ([EngineCompositor]) samples two
 * decoder OES textures. Only the head and sampling helpers differ.
 */
internal object TransitionBlendGlsl {
  const val HEAD_2D = """
      precision mediump float;
      varying vec2 vTex;
      uniform sampler2D uTex;
      uniform sampler2D uIncoming;
"""

  const val HEAD_OES = """
      #extension GL_OES_EGL_image_external : require
      precision mediump float;
      varying vec2 vTex;
      uniform samplerExternalOES uTex;
      uniform samplerExternalOES uIncoming;
"""

  const val UNIFORMS = """      uniform float uPacked;
      uniform float uAspect;
      uniform float uSplit;
      uniform float uIncomingFlip;
      uniform int uMode;
      uniform float uT;
      uniform int uEdge;
      uniform float uAlphaA;
      uniform float uAlphaB;
      uniform float uScaleA;
      uniform float uScaleB;
      uniform float uRotA;
      uniform float uRotB;
      uniform vec2 uTransA;
      uniform vec2 uTransB;
      uniform float uBlurA;
      uniform float uBlurB;
      uniform float uZoomA;
      uniform float uZoomB;
      uniform float uWipeA;
      uniform float uWipeB;
      uniform int uWipeEdgeA;
      uniform int uWipeEdgeB;
      uniform float uBright;
      uniform float uWhite;
      uniform float uIncomingBlack;
      uniform float uRipple;
      uniform float uRippleAmount;
      uniform float uAOnTop;
      uniform float uCircleIncoming;
      uniform float uCols;
      uniform float uRows;
      uniform float uGap;
      uniform float uStagger;
      uniform float uRotYFrom;
      uniform float uRotYTo;
      uniform float uHasFlip;
      uniform float uFlipFront;
      uniform int uEase;
      uniform float uReverse;
      uniform float uScaleFrom;
      uniform float uScaleTo;
      uniform vec2 uOffA;
      uniform vec2 uOffB;

"""

  const val SAMPLE_2D = """      vec4 sampleRaw(vec2 uv) {
        if (uv.x < 0.0 || uv.x > 1.0 || uv.y < 0.0 || uv.y > 1.0) return vec4(0.0);
        return texture2D(uTex, uv);
      }

      vec4 sampleIncoming(vec2 uv) {
        if (uIncomingBlack > 0.5) return vec4(0.0, 0.0, 0.0, 1.0);
        if (uv.x < 0.0 || uv.x > 1.0 || uv.y < 0.0 || uv.y > 1.0) return vec4(0.0);
        float y = uIncomingFlip > 0.5 ? 1.0 - uv.y : uv.y;
        return texture2D(uIncoming, vec2(uv.x, y));
      }

      vec4 take(vec2 uv, float side) {
        if (side > 0.5 && uIncomingBlack > 0.5) return vec4(0.0, 0.0, 0.0, 1.0);
        if (uPacked >= 0.5) return sampleRaw(vec2(uv.x * 0.5 + side * 0.5, uv.y));
        if (uSplit >= 0.5 && side > 0.5) return sampleIncoming(uv);
        return sampleRaw(uv);
      }

"""

  /** uv is y-up; decoder textures are y-down. Side 0 = outgoing (uTex), 1 = incoming. */
  const val SAMPLE_OES = """
      vec4 take(vec2 uv, float side) {
        if (uv.x < 0.0 || uv.x > 1.0 || uv.y < 0.0 || uv.y > 1.0) return vec4(0.0);
        if (side > 0.5 && uIncomingBlack > 0.5) return vec4(0.0, 0.0, 0.0, 1.0);
        vec2 tc = vec2(uv.x, 1.0 - uv.y);
        return side > 0.5 ? texture2D(uIncoming, tc) : texture2D(uTex, tc);
      }

      vec4 sampleRaw(vec2 uv) {
        return take(uv, 0.0);
      }

"""

  const val BODY = """      vec4 blurred(vec2 uv, float side, float radius, float zoom) {
        if (radius < 0.35) return take(uv, side);
        vec4 acc = vec4(0.0);
        float wsum = 0.0;
        for (int i = 0; i < 5; i++) {
          float o = float(i - 2) * radius * 0.0035;
          float w = 1.0 - abs(float(i - 2)) * 0.18;
          if (zoom > 0.5) {
            vec2 toward = (uv - vec2(0.5)) * o;
            acc += take(uv + toward, side) * w;
            wsum += w;
          } else {
            acc += take(uv + vec2(o, 0.0), side) * w;
            acc += take(uv + vec2(0.0, o), side) * w;
            wsum += w * 2.0;
          }
        }
        return acc / max(wsum, 0.001);
      }

      vec2 poseUv(vec2 uv, float scale, float rot, vec2 trans) {
        vec2 c = uv - 0.5;
        c -= vec2(trans.x, -trans.y);
        float cs = cos(rot);
        float sn = sin(rot);
        c = vec2(cs * c.x + sn * c.y, -sn * c.x + cs * c.y);
        c /= max(scale, 0.001);
        return c + 0.5;
      }

      float wipeKeep(vec2 uv, float wipe, int edge) {
        if (wipe <= 0.001) return 1.0;
        if (edge == 1) return uv.x < 1.0 - wipe ? 1.0 : 0.0;
        if (edge == 2) return uv.y < 1.0 - wipe ? 1.0 : 0.0;
        if (edge == 3) return uv.y > wipe ? 1.0 : 0.0;
        return uv.x > wipe ? 1.0 : 0.0;
      }

      vec4 posed(vec2 uv, float side, float alpha, float scale, float rot, vec2 trans, float blur, float zoom, float wipe, int edge) {
        vec2 p = poseUv(uv, scale, rot, trans);
        vec4 color = blurred(p, side, blur, zoom);
        color.a *= alpha * wipeKeep(uv, wipe, edge);
        color.rgb *= color.a;
        return color;
      }

      vec4 over(vec4 fg, vec4 bg) {
        return vec4(fg.rgb + bg.rgb * (1.0 - fg.a), 1.0);
      }

      float ease(float u) {
        float t = clamp(u, 0.0, 1.0);
        if (uEase == 1) return 1.0 - pow(1.0 - t, 3.0);
        if (uEase == 2) return t * t * t;
        if (uEase == 3) {
          if (t < 0.5) return 4.0 * t * t * t;
          float v = -2.0 * t + 2.0;
          return 1.0 - (v * v * v) / 2.0;
        }
        return t;
      }

      void main() {
        vec2 uv = vTex;
        if (uMode == 0) {
          gl_FragColor = sampleRaw(uv);
          return;
        }
        vec4 a = posed(uv - uOffA, 0.0, uAlphaA, uScaleA, uRotA, uTransA, uBlurA, uZoomA, uWipeA, uWipeEdgeA);
        vec4 b = posed(uv - uOffB, 1.0, uAlphaB, uScaleB, uRotB, uTransB, uBlurB, uZoomB, uWipeB, uWipeEdgeB);
        vec4 color;
        if (uMode == 2) {
          bool showB = false;
          if (uEdge == 1) showB = uv.x < uT;
          else if (uEdge == 2) showB = uv.y > 1.0 - uT;
          else if (uEdge == 3) showB = uv.y < uT;
          else showB = uv.x > 1.0 - uT;
          color = showB ? take(uv, 1.0) : take(uv, 0.0);
          color.a = 1.0;
        } else if (uMode == 3) {
          // Distance in pixels so the mask is a circle on any frame shape
          // (iOS: radius = half the diagonal * t). uAspect = width / height.
          float r = distance(uv, vec2(0.5)) / 0.70710678;
          if (uAspect > 0.0) {
            vec2 d = (uv - 0.5) * vec2(uAspect, 1.0);
            r = length(d) / (0.5 * length(vec2(uAspect, 1.0)));
          }
          float radius = uCircleIncoming > 0.5 ? uT : 1.0 - uT;
          bool fgIn = uCircleIncoming > 0.5;
          color = r < radius ? (fgIn ? take(uv, 1.0) : take(uv, 0.0)) : (fgIn ? take(uv, 0.0) : take(uv, 1.0));
          color.a = 1.0;
        } else if (uMode == 5) {
          float amount = uT < 0.5 ? uT * 2.0 : (1.0 - uT) * 2.0;
          vec4 base = uT < 0.5 ? take(uv, 0.0) : take(uv, 1.0);
          vec3 veil = uWhite > 0.5 ? vec3(1.0) : vec3(0.0);
          color = vec4(mix(base.rgb, veil, amount), 1.0);
        } else if (uMode == 6) {
          // Same field as the iOS export (composeRipple) and the dashboard:
          // lengths are in frame-height units with the real aspect, the wave
          // width and bend scale with the shorter side.
          float aspect = uAspect > 0.0 ? uAspect : 0.5625;
          vec2 p = (uv - 0.5) * vec2(aspect, 1.0);
          float rad = length(p);
          float side = min(aspect, 1.0);
          float front = uRipple * length(vec2(aspect, 1.0)) * 0.62;
          float ring = side * 0.16;
          float sigma = max(ring * 0.42, 0.001);
          float env = sin(uRipple * 3.14159265);
          float mag = 0.0;
          if (rad > 0.0005) {
            for (int k = 0; k < 3; k++) {
              float crest = front - float(k) * ring * 0.72;
              float dist = rad - crest;
              float band = exp(-(dist * dist) / (sigma * sigma));
              float wave = sin(dist / max(ring, 0.0005) * 6.2831853);
              mag += wave * band * env * (k == 0 ? 1.0 : 0.45);
            }
          }
          mag = clamp(mag, -1.0, 1.0);
          vec2 dir = rad > 0.0005 ? p / rad : vec2(0.0);
          vec2 shiftH = dir * mag * side * 0.09 * (uRippleAmount / 0.7);
          vec2 shift = vec2(shiftH.x / aspect, shiftH.y);
          float inner = front - ring * 0.9;
          float outer = front + ring * 0.2;
          float mixIn = clamp((outer - rad) / max(outer - inner, 0.0005), 0.0, 1.0);
          color = mix(take(uv - shift, 0.0), take(uv - shift, 1.0), mixIn);
          color.a = 1.0;
        } else if (uMode == 7) {
          float cols = max(uCols, 1.0);
          float rows = max(uRows, 1.0);
          vec2 cell = vec2(floor(uv.x * cols), floor((1.0 - uv.y) * rows));
          float index = cell.y * cols + cell.x;
          float phase = fract(index * 0.618034);
          float start = phase * clamp(uStagger, 0.0, 0.95);
          float spread = clamp(uStagger, 0.0, 0.95);
          float cellT = spread <= 0.001 ? uT : clamp((uT - start) / (1.0 - spread), 0.0, 1.0);
          cellT = ease(cellT);
          vec2 local = vec2(fract(uv.x * cols), fract(uv.y * rows));
          if (local.x < uGap || local.x > 1.0 - uGap || local.y < uGap || local.y > 1.0 - uGap) {
            color = vec4(0.0, 0.0, 0.0, 1.0);
          } else if (uHasFlip > 0.5) {
            float turns = mix(uRotYFrom, uRotYTo, cellT);
            float angle = turns * 6.2831853;
            float face = max(0.035, abs(cos(angle)));
            // Squeeze around the cell centre, but sample this cell's own part
            // of the frame (iOS crops the source to the cell), not the whole frame.
            vec2 cellLocal = vec2((local.x - 0.5) / face + 0.5, local.y);
            bool back = cos(angle) < 0.0;
            bool showB = uFlipFront > 0.5 ? !back : back;
            if (cellLocal.x < uGap || cellLocal.x > 1.0 - uGap) {
              color = vec4(0.0, 0.0, 0.0, 1.0);
            } else {
              vec2 grid = vec2(cols, rows);
              vec2 guv = (floor(uv * grid) + cellLocal) / grid;
              color = showB ? take(guv, 1.0) : take(guv, 0.0);
              color.a = 1.0;
            }
          } else {
            color = uAOnTop > 0.5 ? over(a, b) : over(b, a);
          }
        } else if (uMode == 8) {
          float lin = clamp(uT, 0.0, 1.0);
          float doorU = lin < 0.5 ? 4.0 * lin * lin * lin : 1.0 - pow(-2.0 * lin + 2.0, 3.0) / 2.0;
          float door = 0.5 * (1.0 - doorU);
          float bScale = mix(uScaleFrom, uScaleTo, 1.0 - pow(1.0 - doorU, 3.0));
          vec4 inn = take(poseUv(uv, bScale, 0.0, vec2(0.0)), 1.0);
          if (uv.x < door || uv.x > 1.0 - door) color = take(uv, 0.0);
          else color = inn;
          color.a = 1.0;
        } else if (uMode == 9) {
          float col = floor(clamp(uv.x, 0.0, 0.999) * 3.0);
          float phase = uReverse > 0.5 ? col : (2.0 - col);
          float local = clamp((uT - phase / 3.0) * 3.0, 0.0, 1.0);
          float eased = 1.0 - pow(1.0 - local, 3.0);
          float shift = 1.0 - eased;
          vec2 suv = uv;
          float dir = uReverse > 0.5 ? 1.0 : -1.0;
          if (col > 0.5 && col < 1.5) suv.y -= dir * shift;
          else suv.x -= dir * shift / 3.0;
          bool landed = local > 0.001 && suv.x >= 0.0 && suv.x <= 1.0 && suv.y >= 0.0 && suv.y <= 1.0
            && abs(floor(clamp(suv.x, 0.0, 0.999) * 3.0) - col) < 0.1;
          color = landed ? take(suv, 1.0) : take(uv, 0.0);
          color.a = 1.0;
        } else {
          color = uAOnTop > 0.5 ? over(a, b) : over(b, a);
          float veil = abs(uBright);
          if (veil > 0.001) {
            vec3 tint = uBright >= 0.0 ? vec3(1.0) : vec3(0.0);
            color.rgb = mix(color.rgb, tint, clamp(veil, 0.0, 1.0));
          }
        }
        gl_FragColor = vec4(color.rgb, 1.0);
      }
"""
}

internal class BlendDraw(
  var mode: Int = 0,
  var t: Float = 0f,
  var edge: Int = 0,
  var alphaA: Float = 1f,
  var alphaB: Float = 1f,
  var scaleA: Float = 1f,
  var scaleB: Float = 1f,
  var rotA: Float = 0f,
  var rotB: Float = 0f,
  var txA: Float = 0f,
  var tyA: Float = 0f,
  var txB: Float = 0f,
  var tyB: Float = 0f,
  var blurA: Float = 0f,
  var blurB: Float = 0f,
  var zoomA: Boolean = false,
  var zoomB: Boolean = false,
  var wipeA: Float = 0f,
  var wipeB: Float = 0f,
  var wipeEdgeA: Int = 0,
  var wipeEdgeB: Int = 0,
  var bright: Float = 0f,
  var white: Boolean = false,
  var ripple: Float = 0f,
  var rippleAmount: Float = 0.7f,
  var aOnTop: Boolean = false,
  var circleIncoming: Boolean = true,
  var cols: Float = 1f,
  var rows: Float = 1f,
  var gap: Float = 0f,
  var stagger: Float = 0f,
  var rotYFrom: Float = 0f,
  var rotYTo: Float = 0f,
  var hasFlip: Boolean = false,
  var flipFront: Float = 0f,
  var ease: Int = 0,
  var reverse: Boolean = false,
  var scaleFrom: Float = 0.84f,
  var scaleTo: Float = 1f,
  var offAx: Float = 0f,
  var offAy: Float = 0f,
  var offBx: Float = 0f,
  var offBy: Float = 0f,
  /** Decoder track (0/1) of the outgoing clip. Clips alternate tracks, so every
   *  second transition runs track 1 → track 0. */
  var outgoingTrack: Int = 0,
  /** End-cut outro: sample solid black instead of the incoming decoder. */
  var toBlack: Boolean = false,
)

/** Grid gaps open from 0 and close again (Flutter `gridGapOpening`). */
private fun gridGapOpening(t: Float): Float {
  val x = (minOf(t, 1f - t) / 0.2f).coerceIn(0f, 1f)
  return x * x * (3f - 2f * x)
}

internal fun resolveBlend(blend: BlendWindow, t: Float): BlendDraw {
  val draw = BlendDraw(t = t, reverse = blend.reverse, scaleFrom = blend.scaleFrom, scaleTo = blend.scaleTo)
  val layers = blend.layers
  when {
    blend.kind == "doorway" -> {
      draw.mode = 8
      draw.ease = 3
    }
    blend.kind == "puzzle" -> draw.mode = 9
    layers.any { it.property == "ripple" } -> {
      draw.mode = 6
      val poses = evaluateMotionPoses(layers, t)
      draw.ripple = maxOf(poses.first.ripple, poses.second.ripple)
      draw.rippleAmount = layers.first { it.property == "ripple" }.amount
    }
    layers.any { it.columns > 0 || it.property == "rotationY" } -> {
      draw.mode = 7
      val grid = layers.firstOrNull { it.columns > 0 }
      val flip = layers.firstOrNull { it.property == "rotationY" }
      draw.cols = (grid?.columns ?: 1).toFloat()
      draw.rows = (grid?.rows ?: 1).toFloat()
      draw.gap = (grid?.gap ?: 0f) * gridGapOpening(t)
      draw.stagger = when {
        flip != null && flip.stagger > 0f -> flip.stagger
        else -> grid?.stagger ?: 0f
      }
      draw.rotYFrom = flip?.from ?: 0f
      draw.rotYTo = flip?.to ?: 0f
      draw.hasFlip = flip != null
      draw.flipFront = if (flip?.target == "B") 1f else 0f
      draw.ease = easeId(flip?.easing ?: grid?.easing ?: "linear")
      applyPoseDraw(draw, layers, t)
    }
    layers.isNotEmpty() -> {
      draw.mode = 1
      applyPoseDraw(draw, layers, t)
      if (motionLayersOverlap(layers)) {
        // Cross-fade without a mid-blend dip (spec §4.4b).
        if (draw.aOnTop) {
          draw.alphaB = minOf(1f, draw.alphaB + draw.alphaA)
        } else {
          draw.alphaA = minOf(1f, draw.alphaA + draw.alphaB)
        }
      }
    }
    else -> applyNamed(draw, blend.effect, blend.edge, t)
  }
  return draw
}

private fun applyPoseDraw(draw: BlendDraw, layers: List<MotionLayer>, t: Float) {
  val poses = evaluateMotionPoses(layers, t)
  val a = poses.first
  val b = poses.second
  draw.alphaA = a.opacity
  draw.alphaB = b.opacity
  draw.scaleA = a.scale
  draw.scaleB = b.scale
  draw.rotA = a.turns * 6.2831853f
  draw.rotB = b.turns * 6.2831853f
  draw.txA = a.tx
  draw.tyA = a.ty
  draw.txB = b.tx
  draw.tyB = b.ty
  draw.blurA = a.blur
  draw.blurB = b.blur
  draw.zoomA = a.blurMode == "zoom"
  draw.zoomB = b.blurMode == "zoom"
  draw.wipeA = a.wipe
  draw.wipeB = b.wipe
  draw.wipeEdgeA = edgeIndex(a.wipeEdge)
  draw.wipeEdgeB = edgeIndex(b.wipeEdge)
  draw.aOnTop = motionOutgoingOnTop(layers)
  val bright = if (abs(a.brightness) >= abs(b.brightness)) a.brightness else b.brightness
  if (abs(a.brightness - b.brightness) < 0.02f || abs(a.brightness) < 0.001f || abs(b.brightness) < 0.001f) {
    draw.bright = bright
  }
}

private fun applyNamed(draw: BlendDraw, effect: String, edge: String, t: Float) {
  draw.alphaA = 1f
  draw.alphaB = 1f
  when (effect) {
    "wipeleft" -> {
      draw.mode = 2
      draw.edge = 0
    }
    "wiperight" -> {
      draw.mode = 2
      draw.edge = 1
    }
    "wipeup" -> {
      draw.mode = 2
      draw.edge = 2
    }
    "wipedown" -> {
      draw.mode = 2
      draw.edge = 3
    }
    "circleclose" -> {
      draw.mode = 3
      draw.circleIncoming = false
    }
    "circleopen", "radial" -> {
      draw.mode = 3
      draw.circleIncoming = true
    }
    "slideleft", "pushleft" -> slide(draw, -t, 0f, 1f - t, 0f)
    "slideright", "pushright" -> slide(draw, t, 0f, -(1f - t), 0f)
    "slideup", "pushup" -> slide(draw, 0f, t, 0f, -(1f - t))
    "slidedown", "pushdown" -> slide(draw, 0f, -t, 0f, 1f - t)
    "coverleft" -> slide(draw, 0f, 0f, 1f - t, 0f)
    "coverright" -> slide(draw, 0f, 0f, -(1f - t), 0f)
    "coverup" -> slide(draw, 0f, 0f, 0f, -(1f - t))
    "coverdown" -> slide(draw, 0f, 0f, 0f, 1f - t)
    "fadeblack" -> {
      draw.mode = 5
      draw.white = false
    }
    "fadewhite" -> {
      draw.mode = 5
      draw.white = true
    }
    else -> {
      if (edge == "left" || edge == "right" || edge == "top" || edge == "bottom") {
        draw.mode = 2
        draw.edge = edgeIndex(edge)
      } else {
        draw.mode = 1
        // Incoming fades in over an opaque outgoing clip: (1-t)·A + t·B.
        draw.alphaA = 1f
        draw.alphaB = t
        draw.aOnTop = false
      }
    }
  }
}

private fun slide(draw: BlendDraw, ax: Float, ay: Float, bx: Float, by: Float) {
  draw.mode = 4
  draw.offAx = ax
  draw.offAy = ay
  draw.offBx = bx
  draw.offBy = by
}

private fun edgeIndex(name: String): Int {
  return when (name) {
    "right" -> 1
    "top", "up" -> 2
    "bottom", "down" -> 3
    else -> 0
  }
}

private fun easeId(name: String): Int {
  return when (name) {
    "easeOut" -> 1
    "easeIn" -> 2
    "easeInOut" -> 3
    else -> 0
  }
}


package com.smartcompany.aveditor.nativevideo

import kotlin.math.roundToInt

/**
 * Crop and turn of one clip (Dart `ClipFrame`): clockwise quarter turns, then a
 * part of the turned picture, 0-1 from its top left corner.
 */
internal data class ClipFrame(
  val turns: Int,
  val left: Float,
  val top: Float,
  val width: Float,
  val height: Float,
) {
  /** Pixels left of a [w] x [h] picture. */
  fun sizeOf(w: Int, h: Int): Pair<Int, Int> {
    val turnedW = if (turns % 2 == 1) h else w
    val turnedH = if (turns % 2 == 1) w else h
    return Pair(
      (turnedW * width).roundToInt().coerceAtLeast(1),
      (turnedH * height).roundToInt().coerceAtLeast(1),
    )
  }

  /**
   * Where the shader reads a point of the framed picture: source x and y as
   * (a, b, c) of a * x + b * y + c. Both sides count upwards, as GL does.
   */
  fun pick(): Pair<FloatArray, FloatArray> {
    // Point in the turned picture, counted downwards.
    val x = floatArrayOf(width, 0f, left)
    val y = floatArrayOf(0f, -height, top + height)
    return when (turns) {
      1 -> Pair(y, x)
      2 -> Pair(mirrored(x), y)
      3 -> Pair(mirrored(y), mirrored(x))
      else -> Pair(x, mirrored(y))
    }
  }

  private fun mirrored(v: FloatArray) = floatArrayOf(-v[0], -v[1], 1f - v[2])

  companion object {
    val WHOLE = ClipFrame(0, 0f, 0f, 1f, 1f)

    /** Null when the clip has no crop or turn. */
    fun parse(raw: Any?): ClipFrame? {
      val map = raw as? Map<*, *> ?: return null
      fun number(key: String) = (map[key] as? Number)?.toFloat()
      return ClipFrame(
        turns = (map["turns"] as? Number)?.toInt() ?: return null,
        left = number("left") ?: return null,
        top = number("top") ?: return null,
        width = number("width")?.takeIf { it > 0f } ?: return null,
        height = number("height")?.takeIf { it > 0f } ?: return null,
      )
    }
  }
}

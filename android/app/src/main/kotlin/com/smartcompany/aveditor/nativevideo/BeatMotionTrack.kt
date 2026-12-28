package com.smartcompany.aveditor.nativevideo

/**
 * Where beat hits put the whole picture, worked out in Dart (`beatPoseTrack`):
 * `ms, scale, dx, dy, white` one after another, straight lines in between.
 */
internal class BeatMotionTrack private constructor(private val values: DoubleArray) {
  /** [dx] right and [dy] down, in frame widths and heights. */
  class Pose(val scale: Float, val dx: Float, val dy: Float, val white: Float)

  /** Null while the picture lies still. */
  fun poseAt(ms: Long): Pose? {
    val count = values.size / WIDTH
    // First entry after [ms].
    var low = 0
    var high = count
    while (low < high) {
      val middle = (low + high) / 2
      if (values[middle * WIDTH] <= ms) low = middle + 1 else high = middle
    }
    if (low == 0 || low == count) return null
    val from = (low - 1) * WIDTH
    val to = low * WIDTH
    val share = (ms - values[from]) / maxOf(values[to] - values[from], 1e-9)
    fun at(i: Int) = (values[from + i] + (values[to + i] - values[from + i]) * share).toFloat()
    return Pose(scale = at(1), dx = at(2), dy = at(3), white = at(4))
  }

  companion object {
    private const val WIDTH = 5

    /** Null for a video without hits. */
    fun from(raw: Any?): BeatMotionTrack? {
      val numbers = (raw as? List<*>)?.mapNotNull { (it as? Number)?.toDouble() } ?: return null
      if (numbers.size < WIDTH * 2 || numbers.size % WIDTH != 0) return null
      return BeatMotionTrack(numbers.toDoubleArray())
    }
  }
}

package com.smartcompany.aveditor.nativevideo

import org.junit.Assert.assertEquals
import org.junit.Assert.assertTrue
import org.junit.Test

class EnginePlanBuilderTest {
  @Test
  fun packSegmentsForEngine_twoClipsWithTransition_emitsBlendAndTwoTracks() {
    val segments = listOf(
      mapOf(
        "startMs" to 0,
        "endMs" to 5000,
        "transitionDurationMs" to 700,
        "transitionEffect" to "fade",
      ),
      mapOf(
        "startMs" to 5000,
        "endMs" to 10000,
        "transitionDurationMs" to 0,
        "transitionEffect" to "fade",
      ),
    )
    val plan = NativeVideoEngineMedia.packSegmentsForEngine(segments)
    assertEquals(10000L, plan.totalMs)
    assertEquals(1, plan.blends.size)
    assertTrue(plan.tracks[0].isNotEmpty())
    assertTrue(plan.tracks[1].isNotEmpty())
    assertEquals(700L, plan.blends.first().durationMs)
  }

  @Test
  fun packSegmentsForEngine_hardCutOnly_singleTrackPieces() {
    val plan = NativeVideoEngineMedia.packSegmentsForEngine(
      listOf(
        mapOf("startMs" to 0, "endMs" to 3000, "transitionDurationMs" to 0),
      ),
    )
    assertEquals(3000L, plan.totalMs)
    assertTrue(plan.blends.isEmpty())
    assertTrue(plan.tracks[0].isNotEmpty())
  }

  /**
   * A 1 s transition draws each side's half second stretched over the whole
   * blend. The sound must not follow that (MediaPlayer runs at 1x, so it
   * re-seeked and replayed the blend's first half): one span per clip, cut to
   * cut, source advancing at 1x.
   */
  @Test
  fun packSegmentsForEngine_transition_audioSpansCutAtClipBoundaryAt1x() {
    val plan = NativeVideoEngineMedia.packSegmentsForEngine(
      listOf(
        mapOf(
          "startMs" to 0,
          "endMs" to 5000,
          "sourcePath" to "/a.mp4",
          "transitionDurationMs" to 1000,
          "transitionEffect" to "fade",
        ),
        mapOf(
          "startMs" to 2000,
          "endMs" to 7000,
          "sourcePath" to "/b.mp4",
          "transitionDurationMs" to 0,
        ),
      ),
    )
    // Video blend pieces are stretched: 500 ms of source over 1000 ms.
    val stretched = plan.tracks.flatMap { it }.filter { it.compDurMs == 1000L }
    assertTrue(stretched.all { it.srcDurMs == 500L })

    assertEquals(2, plan.audioSpans.size)
    val (a, b) = plan.audioSpans
    assertEquals("/a.mp4", a.sourcePath)
    assertEquals(0L, a.compStartMs)
    assertEquals(5000L, a.compDurMs)
    assertEquals(5000L, a.srcDurMs)
    assertEquals("/b.mp4", b.sourcePath)
    assertEquals(5000L, b.compStartMs)
    assertEquals(2000L, b.srcStartMs)
    assertEquals(b.compDurMs, b.srcDurMs)
  }
}

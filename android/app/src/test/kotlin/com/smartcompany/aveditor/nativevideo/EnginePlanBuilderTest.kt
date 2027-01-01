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

  /** 6 s of file shown in 3 s: picture and sound both advance at 2x. */
  @Test
  fun packSegmentsForEngine_fastClip_mediaAdvancesAtClipSpeed() {
    val plan = NativeVideoEngineMedia.packSegmentsForEngine(
      listOf(
        mapOf("startMs" to 0, "endMs" to 4000, "durationMs" to 4000, "sourcePath" to "/a.mp4"),
        mapOf("startMs" to 1000, "endMs" to 7000, "durationMs" to 3000, "sourcePath" to "/b.mp4"),
      ),
    )
    assertEquals(7000L, plan.totalMs)
    val fast = plan.tracks.flatMap { it }.single { it.sourcePath == "/b.mp4" }
    assertEquals(4000L, fast.compStartMs)
    assertEquals(3000L, fast.compDurMs)
    assertEquals(1000L, fast.srcStartMs)
    assertEquals(6000L, fast.srcDurMs)
    val sound = plan.audioSpans.single { it.sourcePath == "/b.mp4" }
    assertEquals(3000L, sound.compDurMs)
    assertEquals(6000L, sound.srcDurMs)
  }

  /** The transition halves take the fast clip's own share of its file. */
  @Test
  fun packSegmentsForEngine_fastClipIntoTransition_usesWholeSource() {
    val plan = NativeVideoEngineMedia.packSegmentsForEngine(
      listOf(
        mapOf(
          "startMs" to 0,
          "endMs" to 8000,
          "durationMs" to 4000,
          "sourcePath" to "/a.mp4",
          "transitionDurationMs" to 1000,
          "transitionEffect" to "fade",
        ),
        mapOf("startMs" to 0, "endMs" to 5000, "durationMs" to 5000, "sourcePath" to "/b.mp4"),
      ),
    )
    assertEquals(9000L, plan.totalMs)
    val a = plan.tracks.flatMap { it }.filter { it.sourcePath == "/a.mp4" }.sortedBy { it.compStartMs }
    // The whole clip, then its last frame held: no file is left past the cut.
    assertEquals(listOf(0L to 8000L, 7990L to 1L), a.map { it.srcStartMs to it.srcDurMs })
  }

  /** Same file cut in two, only the first part fast: each keeps its speed. */
  @Test
  fun packSegmentsForEngine_sameFileDifferentSpeeds_keepTheirOwn() {
    val plan = NativeVideoEngineMedia.packSegmentsForEngine(
      listOf(
        mapOf("startMs" to 0, "endMs" to 4000, "durationMs" to 2000, "sourcePath" to "/a.mp4"),
        mapOf("startMs" to 4000, "endMs" to 8000, "durationMs" to 4000, "sourcePath" to "/a.mp4"),
      ),
    )
    assertEquals(6000L, plan.totalMs)
    assertEquals(
      listOf(2000L to 4000L, 4000L to 4000L),
      plan.audioSpans.map { it.compDurMs to it.srcDurMs },
    )
  }
}

package com.smartcompany.aveditor.nativevideo

import org.json.JSONArray
import org.json.JSONObject

/**
 * Packs timeline segments the same way export/iOS do, then serializes a plan for
 * [TimelineEngineSession] / libaveditor_engine (no Media3 Composition).
 */
internal object EnginePlanBuilder {
  data class EngineTimeline(
    val json: String,
    val durationMs: Int,
    val width: Int,
    val height: Int,
    val sourcePath: String,
    val hasAudio: Boolean,
    val sourceAspect: Double,
    val blends: List<BlendWindow> = emptyList(),
    val layers: List<EngineLayer> = emptyList(),
    /** Clip sound spans (back to back, at clip speed); falls back to [layers]. */
    val audioLayers: List<EngineLayer> = emptyList(),
  ) {
    /** Clip track [track] shows at [positionMs], or null between pieces. */
    fun layerAt(positionMs: Long, track: Int): EngineLayer? = layers.firstOrNull {
      it.track == track && positionMs >= it.compStartMs && positionMs < it.compEndMs
    }

    /** Spans the clip sound follows: one per clip, cut to cut. */
    val soundLayers: List<EngineLayer> get() = audioLayers.ifEmpty { layers }

    /**
     * Clip whose sound plays at [positionMs]. Transitions do not move the
     * sound: it cuts at the clip boundary (same as the exported mixdown).
     */
    fun audioLayerAt(positionMs: Long): EngineLayer? = soundLayers
      .filter { positionMs >= it.compStartMs && positionMs < it.compEndMs }
      .maxByOrNull { it.compStartMs }

    /**
     * Transition pose at composition time [positionMs].
     * Mid-cuts need both tracks ([mask] == 3); end-cut → black only needs the
     * outgoing slot.
     */
    fun blendDrawAt(positionMs: Long, mask: Int): BlendDraw? {
      val blend = blends.firstOrNull {
        positionMs >= it.startMs && positionMs < it.startMs + it.durationMs
      } ?: return null
      val outgoingBit = if (blend.outgoingTrack == 0) 1 else 2
      val dual = mask == 3
      val soloOutro = blend.toBlack && (mask and outgoingBit) != 0
      if (!dual && !soloOutro) return null
      val t = if (blend.durationMs <= 0L) 1f
      else ((positionMs - blend.startMs).toFloat() / blend.durationMs.toFloat()).coerceIn(0f, 1f)
      return resolveBlend(blend, t).also {
        it.outgoingTrack = blend.outgoingTrack
        it.toBlack = blend.toBlack
      }
    }
  }

  fun build(
    sourcePath: String,
    segments: List<*>,
    /** Video ∪ music ∪ text end; past picture is black (no pieces). */
    requestedDurationMs: Int = 0,
  ): EngineTimeline {
    // Canvas size follows the pinned canvas clip (else the first), not a
    // stale project sourcePath left behind after clips were replaced.
    val probePath =
      NativeVideoEngineMedia.canvasSourcePath(segments, sourcePath) ?: sourcePath
    val canvasFrame = segments.firstNotNullOfOrNull {
      ClipFrame.parse((it as? Map<*, *>)?.get("canvasFrame"))
    }
    val canvasAspect = segments.firstNotNullOfOrNull {
      ((it as? Map<*, *>)?.get("canvasAspect") as? Number)?.toDouble()
    }
    val meta = NativeVideoEngineMedia.probeOriented(probePath, canvasFrame, canvasAspect)
    val packed = NativeVideoEngineMedia.packSegmentsForEngine(segments, sourcePath)
    val totalMs = maxOf(packed.totalMs, requestedDurationMs.toLong().coerceAtLeast(0L))
    val pieces = JSONArray()
    val layers = ArrayList<EngineLayer>()
    val sizes = HashMap<String, Pair<Int, Int>>()
    for (track in 0..1) {
      for (piece in packed.tracks[track]) {
        if (piece.hidden) continue
        val path = piece.sourcePath.ifBlank { sourcePath }
        val size = sizes.getOrPut(path) {
          val probed = try {
            NativeVideoEngineMedia.probe(path)
          } catch (_: Exception) {
            emptyMap()
          }
          Pair((probed["width"] as? Int) ?: meta.width, (probed["height"] as? Int) ?: meta.height)
        }
        val (width, height) =
          piece.frame?.sizeOf(size.first, size.second) ?: size
        layers.add(
          EngineLayer(
            track = track,
            compStartMs = piece.compStartMs,
            compEndMs = piece.compStartMs + piece.compDurMs,
            srcStartMs = piece.srcStartMs,
            srcDurMs = piece.srcDurMs,
            path = path,
            isImage = piece.isImage,
            width = width,
            height = height,
            frame = piece.frame,
          ),
        )
        pieces.put(
          JSONObject()
            .put("track", track)
            .put("compStartMs", piece.compStartMs)
            .put("compDurMs", piece.compDurMs)
            .put("srcStartMs", piece.srcStartMs)
            .put("srcDurMs", piece.srcDurMs)
            .put("sourcePath", piece.sourcePath.ifBlank { sourcePath })
            .put("kind", piece.mediaKind)
            .put("hidden", false),
        )
      }
    }
    val blends = JSONArray()
    for (blend in packed.blends) {
      blends.put(
        JSONObject()
          .put("startMs", blend.startMs)
          .put("durationMs", blend.durationMs)
          .put("outgoingTrack", blend.outgoingTrack)
          .put("incomingTrack", blend.incomingTrack)
          .put("toBlack", blend.toBlack)
          .put("effect", blend.effect)
          .put("kind", blend.kind)
          .put("reverse", blend.reverse)
          .put("edge", blend.edge)
          .put("scaleFrom", blend.scaleFrom)
          .put("scaleTo", blend.scaleTo),
      )
    }
    val audioLayers = packed.audioSpans.map { span ->
      val path = span.sourcePath.ifBlank { sourcePath }
      val size = sizes[path] ?: Pair(meta.width, meta.height)
      EngineLayer(
        track = 0,
        compStartMs = span.compStartMs,
        compEndMs = span.compStartMs + span.compDurMs,
        srcStartMs = span.srcStartMs,
        srcDurMs = span.srcDurMs,
        path = path,
        isImage = span.isImage,
        width = size.first,
        height = size.second,
      )
    }
    val root = JSONObject()
      .put("sourcePath", sourcePath)
      .put("totalMs", totalMs)
      .put("width", meta.width)
      .put("height", meta.height)
      .put("pieces", pieces)
      .put("blends", blends)
    return EngineTimeline(
      json = root.toString(),
      durationMs = totalMs.toInt().coerceAtLeast(0),
      width = meta.width,
      height = meta.height,
      sourcePath = sourcePath,
      hasAudio = meta.hasAudio,
      sourceAspect = meta.sourceAspect,
      blends = packed.blends.toList(),
      layers = layers,
      audioLayers = audioLayers,
    )
  }
}

/** One clip as the compositor draws it: its file, kind and size once framed. */
internal data class EngineLayer(
  val track: Int,
  val compStartMs: Long,
  val compEndMs: Long,
  val srcStartMs: Long,
  val srcDurMs: Long,
  val path: String,
  val isImage: Boolean,
  val width: Int,
  val height: Int,
  val frame: ClipFrame? = null,
)

/** How fast the clip plays: 2 = twice as fast. */
internal val EngineLayer.speed: Float
  get() = srcDurMs.toFloat() / (compEndMs - compStartMs).coerceAtLeast(1L).toFloat()

/** Source time of [layer] at composition time [positionMs] (speed-aware). */
internal fun EngineLayer.sourceMsAt(positionMs: Long): Long {
  val span = (compEndMs - compStartMs).coerceAtLeast(1L)
  return srcStartMs + (positionMs - compStartMs) * srcDurMs / span
}

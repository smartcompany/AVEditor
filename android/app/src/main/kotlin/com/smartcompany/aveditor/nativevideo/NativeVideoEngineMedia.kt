package com.smartcompany.aveditor.nativevideo

import android.content.Context
import android.graphics.Bitmap
import android.graphics.BitmapFactory
import android.media.ExifInterface
import android.media.MediaFormat
import android.media.MediaMetadataRetriever
import android.net.Uri
import android.os.Looper
import android.util.Log
import androidx.media3.common.C
import androidx.media3.common.MediaItem
import androidx.media3.common.MimeTypes
import androidx.media3.common.OverlaySettings
import androidx.media3.common.VideoCompositorSettings
import androidx.media3.common.audio.SpeedProvider
import androidx.media3.common.util.Size
import androidx.media3.common.util.UnstableApi
import androidx.media3.effect.BitmapOverlay
import androidx.media3.effect.OverlayEffect
import androidx.media3.effect.Presentation
import androidx.media3.effect.ScaleAndRotateTransformation
import androidx.media3.effect.StaticOverlaySettings
import androidx.media3.transformer.Composition
import androidx.media3.transformer.EditedMediaItem
import androidx.media3.transformer.EditedMediaItemSequence
import androidx.media3.transformer.Effects
import androidx.media3.transformer.ExportException
import androidx.media3.transformer.ExportResult
import androidx.media3.transformer.Transformer
import java.io.File
import java.nio.ByteOrder
import java.util.Locale
import kotlin.math.abs
import kotlin.math.max
import kotlin.math.min
import kotlin.math.roundToInt

/** Shared export composition played by the timeline and written by album export. */
internal data class TimelinePreview(
  val composition: Composition,
  val width: Int,
  val height: Int,
  val durationMs: Int,
  /** Live blend list the timeline mixer reads every frame. Export leaves this null. */
  val mix: TimelineMix? = null,
)

/** Probe / waveform / composition helpers. Timeline export uses [EngineExporter]. */
@UnstableApi
object NativeVideoEngineMedia {
  fun cancelExport() {
    EngineExporter.cancel()
  }

  fun probe(path: String): Map<String, Any> {
    // Stills: the canvas may follow a first-clip photo, so report its
    // EXIF-oriented size (MediaMetadataRetriever cannot read images).
    imageOrientedSize(path)?.let { (w, h) ->
      return mapOf("hasAudio" to false, "durationMs" to 0, "width" to w, "height" to h)
    }
    val retriever = MediaMetadataRetriever()
    try {
      retriever.setDataSource(path)
      val durationMs =
        retriever.extractMetadata(MediaMetadataRetriever.METADATA_KEY_DURATION)?.toLongOrNull()
          ?: 0L
      val width =
        retriever.extractMetadata(MediaMetadataRetriever.METADATA_KEY_VIDEO_WIDTH)?.toIntOrNull()
          ?: 1080
      val height =
        retriever.extractMetadata(MediaMetadataRetriever.METADATA_KEY_VIDEO_HEIGHT)?.toIntOrNull()
          ?: 1920
      val rotation =
        retriever.extractMetadata(MediaMetadataRetriever.METADATA_KEY_VIDEO_ROTATION)?.toIntOrNull()
          ?: 0
      val orientedWidth: Int
      val orientedHeight: Int
      if (rotation == 90 || rotation == 270) {
        orientedWidth = height
        orientedHeight = width
      } else {
        orientedWidth = width
        orientedHeight = height
      }
      val hasAudio =
        retriever.extractMetadata(MediaMetadataRetriever.METADATA_KEY_HAS_AUDIO) == "yes"
      return mapOf(
        "hasAudio" to hasAudio,
        "durationMs" to durationMs.toInt(),
        "width" to max(1, orientedWidth),
        "height" to max(1, orientedHeight),
        "fps" to videoFrameRate(path),
      )
    } finally {
      retriever.release()
    }
  }

  /** Frames per second written in the file's header; 0 when it says nothing. */
  private fun videoFrameRate(path: String): Double {
    val extractor = android.media.MediaExtractor()
    return try {
      extractor.setDataSource(path)
      val format = (0 until extractor.trackCount)
        .map { extractor.getTrackFormat(it) }
        .firstOrNull { MimeTypes.isVideo(it.getString(MediaFormat.KEY_MIME)) }
      if (format?.containsKey(MediaFormat.KEY_FRAME_RATE) == true) {
        format.getInteger(MediaFormat.KEY_FRAME_RATE).toDouble()
      } else {
        0.0
      }
    } catch (_: java.io.IOException) {
      0.0
    } finally {
      extractor.release()
    }
  }

  internal data class OrientedMeta(
    val width: Int,
    val height: Int,
    val hasAudio: Boolean,
    /** Width / height of the clip itself. */
    val sourceAspect: Double,
  )

  /**
   * Preview-sized frame used by the native timeline engine: that of the clip,
   * or [canvasAspect] around it when the user chose a ratio, so that each clip
   * is fitted into the real frame, as in the export.
   */
  internal fun probeOriented(
    sourcePath: String,
    frame: ClipFrame? = null,
    canvasAspect: Double? = null,
  ): OrientedMeta {
    val probed = probe(sourcePath)
    val sourceW = (probed["width"] as? Int) ?: 720
    val sourceH = (probed["height"] as? Int) ?: 1280
    val (clipW, clipH) = frame?.sizeOf(sourceW, sourceH) ?: Pair(sourceW, sourceH)
    val sourceAspect = clipW.toDouble() / clipH.coerceAtLeast(1)
    var w = clipW.toDouble()
    var h = clipH.toDouble()
    if (canvasAspect != null && canvasAspect > 0) {
      if (canvasAspect < sourceAspect) h = w / canvasAspect else w = h * canvasAspect
    }
    val longSide = max(w, h).coerceAtLeast(1.0)
    val fit = min(1.0, 720.0 / longSide)
    val outW = max(2, (kotlin.math.floor(w * fit / 2.0) * 2.0).toInt())
    val outH = max(2, (kotlin.math.floor(h * fit / 2.0) * 2.0).toInt())
    return OrientedMeta(outW, outH, probed["hasAudio"] as? Boolean ?: false, sourceAspect)
  }

  /** Segment packing for the C++ engine (visible pieces only; no gap fillers). */
  internal fun packSegmentsForEngine(
    segments: List<*>,
    fallbackPath: String = "",
  ): ExportPlan {
    return packSegments(parseSegments(segments, fallbackPath))
  }

  fun decodeWaveform(path: String, peakCount: Int): Map<String, Any> {
    // Lightweight amplitude estimate from MediaMetadataRetriever embedded picture
    // is not available for audio; use MediaExtractor PCM via MediaCodec when possible.
    // Fallback: uniform silence peaks so UI still renders.
    val retriever = MediaMetadataRetriever()
    return try {
      retriever.setDataSource(path)
      val durationMs =
        retriever.extractMetadata(MediaMetadataRetriever.METADATA_KEY_DURATION)?.toLongOrNull()
          ?: 0L
      val peaks = WaveformDecoder.decodePeaks(path, peakCount, durationMs)
      mapOf(
        "peaks" to peaks,
        "durationMs" to durationMs.toInt(),
      )
    } catch (_: Exception) {
      mapOf(
        "peaks" to emptyList<Double>(),
        "durationMs" to 0,
      )
    } finally {
      retriever.release()
    }
  }

  /** Same composition the timeline player prepares. Tests call this without a device file probe. */
  internal fun buildCompositionForTest(
    sourcePath: String,
    segments: List<*>,
    hasVideoAudio: Boolean,
    forPlayback: Boolean,
    width: Int = 404,
    height: Int = 720,
  ): Composition {
    return buildExportComposition(
      sourcePath = sourcePath,
      width = width,
      height = height,
      rotationDegrees = 0f,
      segments = segments,
      streamCopy = false,
      hasVideoAudio = hasVideoAudio,
      overlays = emptyList<Any>(),
      music = emptyList<Any>(),
      forPlayback = forPlayback,
    )
  }

  /**
   * Preview composition. Matches export: two overlapping video sequences plus
   * [TransitionCompositor] / [TransitionBlendEffect] when a blend exists.
   */
  internal fun buildTimelinePreview(
    sourcePath: String,
    segments: List<*>,
    mix: TimelineMix? = null,
  ): TimelinePreview {
    val probePath = canvasSourcePath(segments, sourcePath) ?: sourcePath
    val oriented = probeFrameSize(probePath)
    val longSide = max(oriented.first, oriented.second).coerceAtLeast(1)
    val fit = min(1.0, 720.0 / longSide)
    val outW = max(2, (kotlin.math.floor(oriented.first * fit / 2.0) * 2.0).toInt())
    val outH = max(2, (kotlin.math.floor(oriented.second * fit / 2.0) * 2.0).toInt())
    val liveMix = mix ?: TimelineMix()
    val composition = buildExportComposition(
      sourcePath = sourcePath,
      width = outW,
      height = outH,
      rotationDegrees = 0f,
      segments = segments,
      streamCopy = false,
      hasVideoAudio = oriented.third,
      overlays = emptyList<Any>(),
      music = emptyList<Any>(),
      forPlayback = true,
      mix = liveMix,
    )
    var durationMs = 0L
    for (raw in segments) {
      val segment = raw as? Map<*, *> ?: continue
      val startMs = (segment["startMs"] as? Number)?.toLong() ?: 0L
      val endMs = (segment["endMs"] as? Number)?.toLong() ?: startMs
      val media = (endMs - startMs).coerceAtLeast(0L)
      val declared = (segment["durationMs"] as? Number)?.toLong()?.coerceAtLeast(0L)
      durationMs += if (declared != null && declared > 0L) declared else media
    }
    Log.i(
      "NativeVideoEngine",
      "timeline preview ${outW}x$outH durationMs=$durationMs segments=${segments.size}",
    )
    return TimelinePreview(
      composition,
      outW,
      outH,
      durationMs.coerceAtMost(Int.MAX_VALUE.toLong()).toInt(),
      liveMix,
    )
  }

  /** Clips played when the preview has no transition. */
  private fun previewPlan(segments: List<*>, fallbackPath: String = ""): ExportPlan {
    val clips = coalesceHardCuts(parseSegments(segments, fallbackPath))
    val pieces = ArrayList<VideoPiece>()
    var cursor = 0L
    for (seg in clips) {
      val media = (seg.endMs - seg.startMs).coerceAtLeast(0L)
      val dur = if (seg.durationMs > 0L) seg.durationMs else media
      pieces.add(
        pieceOf(
          seg,
          compStartMs = cursor,
          compDurMs = dur,
          srcStartMs = seg.startMs,
          srcDurMs = if (seg.isImage) dur else media.coerceAtLeast(1L),
        ),
      )
      cursor += dur
    }
    return ExportPlan(arrayOf(pieces, ArrayList()), emptyList(), cursor)
  }

  internal fun sameMixerLayout(mix: TimelineMix, segments: List<*>): Boolean {
    return mix.matchesPlayback(playbackLayout(segments))
  }

  /** Same track layout preview and export share for a segment list. */
  private fun playbackLayout(segments: List<*>, fallbackPath: String = ""): ExportPlan {
    val packed = packSegments(parseSegments(segments, fallbackPath))
    if (packed.blends.isEmpty()) return previewPlan(segments, fallbackPath)
    return fillDecoderGaps(packed)
  }

  /**
   * Canvas source: the clip Dart pinned at load (`canvasSource`), else the
   * first timeline clip, photo or video (skip blank paths). Reordering never
   * moves it. Other clips with another aspect are letterboxed into it.
   */
  internal fun canvasSourcePath(segments: List<*>, fallback: String): String? {
    for (raw in segments) {
      val segment = raw as? Map<*, *> ?: continue
      if (segment["canvasSource"] != true) continue
      val path = segment["sourcePath"] as? String
      if (!path.isNullOrBlank()) return path
    }
    for (raw in segments) {
      val segment = raw as? Map<*, *> ?: continue
      val path = segment["sourcePath"] as? String
      if (!path.isNullOrBlank()) return path
    }
    return fallback.takeIf { it.isNotBlank() }
  }

  private fun isImagePath(path: String): Boolean {
    val lower = path.lowercase(Locale.US)
    return lower.endsWith(".jpg") ||
      lower.endsWith(".jpeg") ||
      lower.endsWith(".png") ||
      lower.endsWith(".webp") ||
      lower.endsWith(".heic") ||
      lower.endsWith(".heif") ||
      lower.endsWith(".bmp") ||
      lower.endsWith(".gif")
  }

  /** Image size with EXIF rotation applied, or null when [path] is not a readable image. */
  private fun imageOrientedSize(path: String): Pair<Int, Int>? {
    if (!isImagePath(path)) return null
    val opts = BitmapFactory.Options().apply { inJustDecodeBounds = true }
    BitmapFactory.decodeFile(path, opts)
    val w = opts.outWidth
    val h = opts.outHeight
    if (w <= 0 || h <= 0) return null
    val orientation = try {
      ExifInterface(path).getAttributeInt(
        ExifInterface.TAG_ORIENTATION,
        ExifInterface.ORIENTATION_NORMAL,
      )
    } catch (e: Exception) {
      ExifInterface.ORIENTATION_NORMAL
    }
    val quarterTurn = orientation == ExifInterface.ORIENTATION_ROTATE_90 ||
      orientation == ExifInterface.ORIENTATION_ROTATE_270 ||
      orientation == ExifInterface.ORIENTATION_TRANSPOSE ||
      orientation == ExifInterface.ORIENTATION_TRANSVERSE
    return if (quarterTurn) Pair(h, w) else Pair(w, h)
  }

  private fun probeFrameSize(path: String): Triple<Int, Int, Boolean> {
    if (isImagePath(path)) {
      val (w, h) = imageOrientedSize(path) ?: Pair(1080, 1920)
      return Triple(w, h, false)
    }
    val retriever = MediaMetadataRetriever()
    return try {
      retriever.setDataSource(path)
      var width =
        retriever.extractMetadata(MediaMetadataRetriever.METADATA_KEY_VIDEO_WIDTH)?.toIntOrNull()
          ?: 720
      var height =
        retriever.extractMetadata(MediaMetadataRetriever.METADATA_KEY_VIDEO_HEIGHT)?.toIntOrNull()
          ?: 1280
      val rotation =
        retriever.extractMetadata(MediaMetadataRetriever.METADATA_KEY_VIDEO_ROTATION)?.toIntOrNull()
          ?: 0
      if (rotation == 90 || rotation == 270) {
        val swap = width
        width = height
        height = swap
      }
      val hasAudio =
        retriever.extractMetadata(MediaMetadataRetriever.METADATA_KEY_HAS_AUDIO) == "yes"
      Triple(max(1, width), max(1, height), hasAudio)
    } catch (_: Exception) {
      Triple(1080, 1920, false)
    } finally {
      retriever.release()
    }
  }

  /**
   * Album export. Delegates to [EngineExporter] (same native engine as preview).
   * Media3 Transformer is no longer used on this path.
   */
  fun export(
    context: Context,
    args: Map<*, *>,
    onProgress: (Double) -> Unit,
    onComplete: (Result<String>) -> Unit,
  ) {
    EngineExporter.export(context, args, onProgress, onComplete)
  }

  private fun buildExportComposition(
    sourcePath: String,
    width: Int,
    height: Int,
    rotationDegrees: Float,
    segments: List<*>,
    streamCopy: Boolean,
    hasVideoAudio: Boolean,
    overlays: List<*>,
    music: List<*>,
    forPlayback: Boolean = false,
    mix: TimelineMix? = null,
  ): Composition {
    val parsed = parseSegments(segments, sourcePath)
    if (streamCopy && parsed.size == 1) {
      val only = parsed.first()
      val path = only.sourcePath.ifBlank { sourcePath }
      val item = clipItem(
        path,
        only.startMs,
        only.endMs,
        mediaKind = only.mediaKind,
        holdDurationMs = only.durationMs,
      )
      return Composition.Builder(
        EditedMediaItemSequence.withAudioAndVideoFrom(listOf(item)),
      ).build()
    }
    if (parsed.isEmpty()) {
      val durationMs = (probe(sourcePath)["durationMs"] as? Int)?.toLong() ?: 0L
      val item = EditedMediaItem.Builder(
        MediaItem.fromUri(Uri.fromFile(File(sourcePath))),
      ).setDurationUs(max(durationMs, 1L) * 1000L).build()
      return Composition.Builder(
        EditedMediaItemSequence.withAudioAndVideoFrom(listOf(item)),
      ).build()
    }

    val packed = packSegments(parsed)
    // Preview and export both need a frame on every compositor input.
    val plan = when {
      packed.blends.isEmpty() -> packed
      else -> fillDecoderGaps(packed)
    }
    val videoEffects = videoEffects(width, height, rotationDegrees)
    val sequences = ArrayList<EditedMediaItemSequence>()
    val blends = plan.blends
    if (forPlayback && mix != null) {
      // Empty sourcePath → TransitionBlendEffect uses the packed compositor frame
      // (same as export / iOS), not a bolt-on IncomingGpu decoder.
      mix.sourcePath = ""
      mix.setPlayback(playbackLayout(segments, sourcePath))
      mix.set(
        if (blends.isNotEmpty()) {
          plan
        } else {
          ExportPlan(arrayOf(ArrayList(), ArrayList()), emptyList(), plan.totalMs)
        },
      )
    }
    val holder = if (blends.isEmpty()) {
      null
    } else if (forPlayback && mix != null) {
      mix
    } else {
      (mix ?: TimelineMix()).also {
        it.sourcePath = ""
        it.set(plan)
      }
    }
    if (blends.isEmpty()) {
      // One item per asset run (same-file hard cuts may still coalesce).
      val items = coalesceHardCuts(parsed).map { seg ->
        val path = seg.sourcePath.ifBlank { sourcePath }
        clipItem(
          path,
          seg.startMs,
          seg.endMs,
          removeAudio = !hasVideoAudio || seg.isImage,
          effects = videoEffects,
          mediaKind = seg.mediaKind,
          holdDurationMs = seg.durationMs,
        )
      }
      sequences.add(
        if (hasVideoAudio) {
          EditedMediaItemSequence.withAudioAndVideoFrom(items)
        } else {
          EditedMediaItemSequence.withVideoFrom(items)
        },
      )
    } else {
      sequences.addAll(
        transitionSequences(sourcePath, parsed, plan, videoEffects, hasVideoAudio),
      )
    }
    for (clip in music) {
      val raw = clip as? Map<*, *> ?: continue
      val path = raw["path"] as? String ?: continue
      val timelineMs = (raw["timelineStartMs"] as? Number)?.toLong() ?: 0L
      val offsetMs = (raw["sourceOffsetMs"] as? Number)?.toLong() ?: 0L
      val durationMs = (raw["durationMs"] as? Number)?.toLong() ?: 0L
      val remain = (plan.totalMs - timelineMs).coerceAtLeast(0L)
      val dur = min(durationMs, remain)
      if (dur <= 0L || !File(path).exists()) continue
      val builder = EditedMediaItemSequence.Builder(setOf(C.TRACK_TYPE_AUDIO))
      if (timelineMs > 0L) builder.addGap(timelineMs * 1000L)
      builder.addItem(
        clipItem(path, offsetMs, offsetMs + dur, removeVideo = true),
      )
      sequences.add(builder.build())
    }

    Log.i(
      "NativeVideoEngine",
      "compose segments=${parsed.size} totalMs=${plan.totalMs} " +
        "blends=${blends.size} overlays=${overlays.size} music=${music.size} " +
        "mode=${when {
          blends.isEmpty() -> "cut"
          forPlayback -> "preview-transition"
          else -> "export-transition"
        }} " +
        "size=${width}x$height",
    )
    for (index in parsed.indices) {
      val seg = parsed[index]
      Log.i(
        "NativeVideoEngine",
        "compose segment#$index ${seg.startMs}-${seg.endMs} " +
          "td=${seg.transitionMs} effect=${seg.effect} kind=${seg.kind} " +
          "layers=${seg.layers.size}",
      )
    }
    for (index in blends.indices) {
      val blend = blends[index]
      Log.i(
        "NativeVideoEngine",
        "compose blend#$index start=${blend.startMs} dur=${blend.durationMs} " +
          "effect=${blend.effect} kind=${blend.kind} " +
          "out=${blend.outgoingTrack} in=${blend.incomingTrack}",
      )
    }
    for (track in plan.tracks.indices) {
      for (piece in plan.tracks[track]) {
        val speed = piece.srcDurMs.toFloat() / piece.compDurMs.toFloat()
        Log.i(
          "NativeVideoEngine",
          "compose track$track comp=${piece.compStartMs}+${piece.compDurMs} " +
            "src=${piece.srcStartMs}+${piece.srcDurMs} speed=$speed " +
            "hidden=${piece.hidden}",
        )
      }
    }
    val builder = Composition.Builder(sequences)
    if (holder != null) {
      builder.setVideoCompositorSettings(TransitionCompositor(width, height, holder))
    }
    val compositionEffects = ArrayList<androidx.media3.common.Effect>()
    if (holder != null) {
      compositionEffects.add(TransitionBlendEffect(holder))
    }
    val overlayEffect = overlayEffect(overlays)
    if (overlayEffect != null) compositionEffects.add(overlayEffect)
    if (compositionEffects.isNotEmpty()) {
      builder.setEffects(Effects(emptyList(), compositionEffects))
    }
    return builder.build()
  }

  private fun videoEffects(width: Int, height: Int, rotationDegrees: Float): Effects {
    val video = ArrayList<androidx.media3.common.Effect>()
    video.add(
      Presentation.createForWidthAndHeight(
        width,
        height,
        Presentation.LAYOUT_SCALE_TO_FIT,
      ),
    )
    if (rotationDegrees != 0f) {
      video.add(
        ScaleAndRotateTransformation.Builder()
          .setRotationDegrees(rotationDegrees)
          .build(),
      )
    }
    return Effects(emptyList(), video)
  }

  /**
   * Transition graph shared by preview and export. Two video sequences overlap
   * for the blend. Clip audio is its own sequence.
   */
  private fun transitionSequences(
    sourcePath: String,
    segments: List<ExportSegment>,
    plan: ExportPlan,
    effects: Effects,
    hasVideoAudio: Boolean,
  ): List<EditedMediaItemSequence> {
    val sequences = ArrayList<EditedMediaItemSequence>()
    sequences.add(videoSequence(sourcePath, plan.tracks[0], plan.totalMs, effects))
    sequences.add(videoSequence(sourcePath, plan.tracks[1], plan.totalMs, effects))
    if (hasVideoAudio) {
      val audioItems = segments.map { seg ->
        clipItem(sourcePath, seg.startMs, seg.endMs, removeVideo = true)
      }
      sequences.add(EditedMediaItemSequence.withAudioFrom(audioItems))
    }
    return sequences
  }

  private fun videoSequence(
    sourcePath: String,
    pieces: List<VideoPiece>,
    totalMs: Long,
    effects: Effects,
    removeAudio: Boolean = true,
    idSuffix: String = "",
  ): EditedMediaItemSequence {
    val types = if (removeAudio) {
      setOf(C.TRACK_TYPE_VIDEO)
    } else {
      setOf(C.TRACK_TYPE_VIDEO, C.TRACK_TYPE_AUDIO)
    }
    val builder = EditedMediaItemSequence.Builder(types)
    var cursor = 0L
    for (piece in pieces) {
      if (piece.compDurMs <= 0L || piece.srcDurMs <= 0L) continue
      if (piece.compStartMs < cursor) continue
      if (piece.compStartMs > cursor) {
        builder.addGap((piece.compStartMs - cursor) * 1000L)
      }
      val speed = piece.srcDurMs.toFloat() / piece.compDurMs.toFloat()
      val path = piece.sourcePath.ifBlank { sourcePath }
      val item = clipItem(
        path,
        piece.srcStartMs,
        piece.srcStartMs + piece.srcDurMs,
        removeAudio = removeAudio || piece.isImage,
        effects = effects,
        speed = speed,
        idSuffix = "$idSuffix@${piece.compStartMs}",
        mediaKind = piece.mediaKind,
        holdDurationMs = piece.compDurMs,
      )
      builder.addItem(item)
      cursor = piece.compStartMs + piece.compDurMs
    }
    if (cursor == 0L) {
      builder.addGap(max(totalMs, 1L) * 1000L)
    } else if (cursor < totalMs) {
      builder.addGap((totalMs - cursor) * 1000L)
    }
    return builder.build()
  }

  /**
   * One media item per contiguous outgoing stretch. A new item at the end of a
   * blend releases the decoder and the next period stays buffering.
   */
  private fun playbackSequence(
    sourcePath: String,
    pieces: List<VideoPiece>,
    totalMs: Long,
    effects: Effects,
    removeAudio: Boolean,
  ): EditedMediaItemSequence {
    val types = if (removeAudio) {
      setOf(C.TRACK_TYPE_VIDEO)
    } else {
      setOf(C.TRACK_TYPE_VIDEO, C.TRACK_TYPE_AUDIO)
    }
    val builder = EditedMediaItemSequence.Builder(types)
    var cursor = 0L
    var index = 0
    while (index < pieces.size) {
      val first = pieces[index]
      if (first.compDurMs <= 0L || first.srcDurMs <= 0L) {
        index++
        continue
      }
      if (first.compStartMs > cursor) {
        builder.addGap((first.compStartMs - cursor) * 1000L)
      }
      // Never merge across different media files.
      var srcEnd = first.srcStartMs + first.srcDurMs
      var compEnd = first.compStartMs + first.compDurMs
      val changes = ArrayList<Pair<Long, Float>>()
      var inputUs = 0L
      changes.add(inputUs to pieceSpeed(first))
      inputUs += first.srcDurMs * 1000L
      var next = index + 1
      while (next < pieces.size) {
        val piece = pieces[next]
        if (piece.compStartMs != compEnd) break
        if (piece.sourcePath != first.sourcePath) break
        if (piece.mediaKind != first.mediaKind) break
        if (piece.isImage || first.isImage) break
        if (piece.srcStartMs != srcEnd) break
        val speed = pieceSpeed(piece)
        if (abs(speed - changes.last().second) > 0.01f) {
          changes.add(inputUs to speed)
        }
        inputUs += piece.srcDurMs * 1000L
        srcEnd = piece.srcStartMs + piece.srcDurMs
        compEnd = piece.compStartMs + piece.compDurMs
        next++
      }
      val provider = if (first.isImage ||
        (changes.size == 1 && abs(changes[0].second - 1f) <= 0.01f)
      ) {
        null
      } else {
        PiecewiseSpeed(changes)
      }
      val path = first.sourcePath.ifBlank { sourcePath }
      builder.addItem(
        clipItem(
          path,
          first.srcStartMs,
          srcEnd,
          removeAudio = removeAudio || first.isImage,
          effects = effects,
          speedProvider = provider,
          idSuffix = "@${first.compStartMs}",
          mediaKind = first.mediaKind,
          holdDurationMs = (compEnd - first.compStartMs).coerceAtLeast(1L),
        ),
      )
      cursor = compEnd
      index = next
    }
    if (cursor == 0L) {
      builder.addGap(max(totalMs, 1L) * 1000L)
    } else if (cursor < totalMs) {
      builder.addGap((totalMs - cursor) * 1000L)
    }
    return builder.build()
  }

  private fun pieceSpeed(piece: VideoPiece): Float {
    return piece.srcDurMs.toFloat() / piece.compDurMs.toFloat()
  }

  /**
   * CompositionPlayer rejects an item whose durationUs is unset, so a timeline
   * that contains a transition never starts and the preview falls back to a hard cut.
   * durationUs is the source end; clipping and [ConstantSpeed] then yield the
   * composition length.
   */
  private fun clipItem(
    path: String,
    startMs: Long,
    endMs: Long,
    removeAudio: Boolean = false,
    removeVideo: Boolean = false,
    effects: Effects? = null,
    speed: Float = 1f,
    speedProvider: SpeedProvider? = null,
    idSuffix: String = "",
    mediaKind: String = "video",
    holdDurationMs: Long = 0L,
  ): EditedMediaItem {
    if (mediaKind == "image") {
      val holdMs = holdDurationMs.coerceAtLeast((endMs - startMs).coerceAtLeast(1L))
      val item = EditedMediaItem.Builder(
        MediaItem.Builder()
          .setUri(Uri.fromFile(File(path)))
          .setMediaId("image-$holdMs$idSuffix")
          .build(),
      )
        .setRemoveAudio(true)
        .setRemoveVideo(removeVideo)
        .setDurationUs(holdMs * 1000L)
      if (effects != null) item.setEffects(effects)
      return item.build()
    }
    val end = endMs.coerceAtLeast(startMs + 1L)
    val item = EditedMediaItem.Builder(clipped(path, startMs, end, idSuffix))
      .setRemoveAudio(removeAudio)
      .setRemoveVideo(removeVideo)
      .setDurationUs(end * 1000L)
    if (effects != null) item.setEffects(effects)
    when {
      speedProvider != null -> item.setSpeed(speedProvider)
      abs(speed - 1f) > 0.01f -> item.setSpeed(ConstantSpeed(speed))
    }
    return item.build()
  }

  private fun clipped(path: String, startMs: Long, endMs: Long, idSuffix: String = ""): MediaItem {
    return MediaItem.Builder()
      .setUri(Uri.fromFile(File(path)))
      .setMediaId("clip-$startMs-$endMs$idSuffix")
      .setClippingConfiguration(
        MediaItem.ClippingConfiguration.Builder()
          .setStartPositionMs(startMs)
          .setEndPositionMs(endMs)
          .build(),
      )
      .build()
  }

  private fun overlayEffect(overlays: List<*>): OverlayEffect? {
    val textures = ArrayList<androidx.media3.effect.TextureOverlay>()
    for (raw in overlays) {
      val overlay = raw as? Map<*, *> ?: continue
      val spans = parseSpans(overlay["spans"])
      if (spans.isEmpty()) continue
      textures.add(TimedBitmapOverlay(overlay, spans))
    }
    if (textures.isEmpty()) return null
    return OverlayEffect(textures)
  }

  private fun parseSpans(raw: Any?): List<OverlaySpan> {
    val list = raw as? List<*> ?: return emptyList()
    val spans = ArrayList<OverlaySpan>()
    for (item in list) {
      val span = item as? Map<*, *> ?: continue
      val start = (span["startMs"] as? Number)?.toLong() ?: 0L
      val end = (span["endMs"] as? Number)?.toLong() ?: 0L
      if (end <= start) continue
      val sourceStart = (span["sourceStartMs"] as? Number)?.toLong() ?: start
      spans.add(OverlaySpan(start, end, sourceStart))
    }
    return spans
  }

  private fun parseSegments(
    rawSegments: List<*>,
    fallbackPath: String = "",
  ): List<ExportSegment> {
    val parsed = ArrayList<ExportSegment>()
    for (raw in rawSegments) {
      val segment = raw as? Map<*, *> ?: continue
      val startMs = (segment["startMs"] as? Number)?.toLong() ?: 0L
      val endMs = (segment["endMs"] as? Number)?.toLong() ?: startMs
      val media = (endMs - startMs).coerceAtLeast(0L)
      val durationMs = (segment["durationMs"] as? Number)?.toLong()?.coerceAtLeast(0L)
        ?: media
      val path = (segment["sourcePath"] as? String)?.takeIf { it.isNotBlank() }
        ?: fallbackPath
      parsed.add(
        ExportSegment(
          startMs = startMs,
          endMs = endMs,
          durationMs = if (durationMs > 0L) durationMs else media,
          sourcePath = path,
          sourceDurationMs = (segment["sourceDurationMs"] as? Number)?.toLong() ?: endMs,
          mediaKind = (segment["kind"] as? String)?.lowercase(Locale.US) ?: "video",
          frame = ClipFrame.parse(segment["frame"]),
          transitionMs = (segment["transitionDurationMs"] as? Number)?.toLong() ?: 0L,
          effect = (segment["transitionEffect"] as? String)?.lowercase(Locale.US) ?: "fade",
          layers = parseMotionLayers(segment["transitionLayers"]),
          kind = (segment["transitionKind"] as? String)?.lowercase(Locale.US) ?: "",
          reverse = segment["transitionReverse"] as? Boolean ?: false,
          edge = ((segment["transitionParams"] as? Map<*, *>)?.get("edge") as? String)
            ?.lowercase(Locale.US) ?: "",
          scaleFrom = ((segment["transitionParams"] as? Map<*, *>)?.get("incomingScaleFrom") as? Number)
            ?.toFloat() ?: 0.84f,
          scaleTo = ((segment["transitionParams"] as? Map<*, *>)?.get("incomingScaleTo") as? Number)
            ?.toFloat() ?: 1f,
        ),
      )
    }
    return parsed
  }

  /**
   * Adjacent hard cuts of the **same file** are one source range.
   */
  private fun coalesceHardCuts(segments: List<ExportSegment>): List<ExportSegment> {
    if (segments.isEmpty()) return segments
    val merged = ArrayList<ExportSegment>()
    var current = segments.first()
    for (index in 1 until segments.size) {
      val next = segments[index]
      if (!current.isImage &&
        !next.isImage &&
        current.sourcePath.isNotEmpty() &&
        current.sourcePath == next.sourcePath &&
        current.transitionMs <= 0L &&
        current.endMs == next.startMs &&
        current.frame == next.frame &&
        current.sameSpeedAs(next)
      ) {
        current = current.copy(
          endMs = next.endMs,
          durationMs = current.durationMs + next.durationMs,
          transitionMs = next.transitionMs,
          effect = next.effect,
          layers = next.layers,
          kind = next.kind,
          reverse = next.reverse,
          edge = next.edge,
          scaleFrom = next.scaleFrom,
          scaleTo = next.scaleTo,
        )
      } else {
        merged.add(current)
        current = next
      }
    }
    merged.add(current)
    return merged
  }

  private fun pieceOf(
    seg: ExportSegment,
    compStartMs: Long,
    compDurMs: Long,
    srcStartMs: Long,
    srcDurMs: Long,
  ): VideoPiece {
    // Images: hold one frame across the composition duration.
    if (seg.isImage) {
      return VideoPiece(
        compStartMs = compStartMs,
        compDurMs = compDurMs,
        srcStartMs = 0L,
        srcDurMs = compDurMs.coerceAtLeast(1L),
        sourcePath = seg.sourcePath,
        mediaKind = seg.mediaKind,
        frame = seg.frame,
      )
    }
    return VideoPiece(
      compStartMs = compStartMs,
      compDurMs = compDurMs,
      srcStartMs = srcStartMs,
      srcDurMs = srcDurMs.coerceAtLeast(1L),
      sourcePath = seg.sourcePath,
      mediaKind = seg.mediaKind,
      frame = seg.frame,
    )
  }

  /** Same duration-preserving packing as iOS: timeline length is the sum of segment lengths. */
  private fun packSegments(segments: List<ExportSegment>): ExportPlan {
    val tracks = arrayOf(ArrayList<VideoPiece>(), ArrayList<VideoPiece>())
    val blends = ArrayList<BlendWindow>()
    val audioSpans = ArrayList<VideoPiece>()
    var cursor = 0L
    var prevTd = 0L
    for (index in segments.indices) {
      val seg = segments[index]
      val mediaDur = (seg.endMs - seg.startMs).coerceAtLeast(0L)
      val segDur = if (seg.durationMs > 0L) seg.durationMs else mediaDur
      // Clip speed: media ms played in [timelineMs]. Photos hold one frame.
      val changesSpeed = !seg.isImage && seg.changesSpeed
      fun mediaMs(timelineMs: Long): Long =
        if (changesSpeed) (timelineMs * mediaDur + segDur / 2) / segDur else timelineMs
      if (segDur > 0L) {
        audioSpans.add(
          pieceOf(
            seg,
            compStartMs = cursor,
            compDurMs = segDur,
            srcStartMs = seg.startMs,
            srcDurMs = if (mediaDur > 0L) mediaDur else segDur,
          ),
        )
      }
      val track = index % 2
      // Last segment may carry an outro into the black pad past picture EOF.
      val td = seg.transitionMs.coerceAtLeast(0L)
      val inHalf = transitionHalf(prevTd)
      val outHalf = transitionHalf(td)
      // One run from this clip's first shown frame to its last: past its cuts
      // it plays on into the trimmed-away part of the file at normal speed;
      // with none left the edge frame is held (same as iOS).
      val lead = if (prevTd > 0L) inHalf.first else 0L
      val tail = if (td > 0L) outHalf.second else 0L
      val head = if (seg.isImage) lead else handleMs(lead, seg.startMs, mediaDur, segDur)
      val foot =
        if (seg.isImage) tail
        else handleMs(tail, seg.sourceDurationMs - seg.endMs, mediaDur, segDur)
      val srcFrom = (seg.startMs - mediaMs(head)).coerceAtLeast(0L)
      val srcTo = seg.endMs + mediaMs(foot)
      if (lead > head) {
        tracks[track].add(pieceOf(seg, cursor - lead, lead - head, srcFrom, 1L))
      }
      if (segDur > 0L) {
        tracks[track].add(
          pieceOf(seg, cursor - head, head + segDur + foot, srcFrom, srcTo - srcFrom),
        )
      }
      if (tail > foot) {
        tracks[track].add(
          pieceOf(seg, cursor + segDur + foot, tail - foot, (srcTo - HOLD_SLICE_MS).coerceAtLeast(0L), 1L),
        )
      }
      if (td > 0L && outHalf.first > 0L) {
        val blendStart = cursor + segDur - outHalf.first
        // Last segment outro → black pad: no next clip on the other track.
        val endCut = index == segments.lastIndex
        blends.add(
          BlendWindow(
            startMs = blendStart,
            durationMs = td,
            effect = seg.effect,
            outgoingTrack = track,
            incomingTrack = if (endCut) -1 else (track + 1) % 2,
            layers = seg.layers,
            kind = seg.kind,
            reverse = seg.reverse,
            edge = seg.edge,
            scaleFrom = seg.scaleFrom,
            scaleTo = seg.scaleTo,
            toBlack = endCut,
          ),
        )
      }
      cursor += segDur
      prevTd = td
    }
    tracks[0].sortBy { it.compStartMs }
    tracks[1].sortBy { it.compStartMs }
    return ExportPlan(tracks, blends, cursor, audioSpans)
  }

  /**
   * Playback stays one sequence, so the player does not wait for a second clip
   * at the blend. The outgoing picture stays on screen through the blend.
   */
  private fun playbackPieces(plan: ExportPlan): ArrayList<VideoPiece> {
    val out = ArrayList<VideoPiece>()
    var cursor = 0L
    while (cursor < plan.totalMs) {
      val blend = plan.blends.firstOrNull { cursor < it.startMs + it.durationMs }
      val active = blend?.takeIf { cursor >= it.startMs }
      val limit = when {
        active != null -> active.startMs + active.durationMs
        blend != null -> blend.startMs
        else -> plan.totalMs
      }
      val track = if (active != null) active.outgoingTrack else trackCovering(plan, cursor)
      if (track < 0) break
      val piece = plan.tracks[track].firstOrNull {
        !it.hidden && cursor >= it.compStartMs && cursor < it.compStartMs + it.compDurMs
      } ?: break
      val end = min(limit, piece.compStartMs + piece.compDurMs)
      val sliced = slicePiece(piece, cursor, end) ?: break
      out.add(sliced)
      cursor = end
    }
    return out
  }

  private fun trackCovering(plan: ExportPlan, cursor: Long): Int {
    for (track in plan.tracks.indices) {
      val hit = plan.tracks[track].any {
        !it.hidden && cursor >= it.compStartMs && cursor < it.compStartMs + it.compDurMs
      }
      if (hit) return track
    }
    return -1
  }

  private fun slicePiece(piece: VideoPiece, from: Long, to: Long): VideoPiece? {
    val compDur = to - from
    if (compDur <= 0L || piece.compDurMs <= 0L) return null
    val srcOffset = (from - piece.compStartMs) * piece.srcDurMs / piece.compDurMs
    val srcDur = compDur * piece.srcDurMs / piece.compDurMs
    if (srcDur <= 0L) return null
    return piece.copy(
      compStartMs = from,
      compDurMs = compDur,
      srcStartMs = piece.srcStartMs + srcOffset,
      srcDurMs = srcDur,
    )
  }

  /**
   * CompositionPlayer waits for a frame from every input. A gap produces none,
   * so a transition project stays BUFFERING at position 0. Copy the other
   * track into that gap and mark it hidden — the compositor draws alpha 0,
   * but the decoder still releases buffers.
   */
  private fun fillDecoderGaps(plan: ExportPlan): ExportPlan {
    val filled = arrayOf(
      fillGaps(plan.tracks[0], plan.tracks[1], plan.totalMs),
      fillGaps(plan.tracks[1], plan.tracks[0], plan.totalMs),
    )
    return ExportPlan(filled, plan.blends, plan.totalMs, plan.audioSpans)
  }

  private fun fillGaps(
    mine: List<VideoPiece>,
    other: List<VideoPiece>,
    totalMs: Long,
  ): ArrayList<VideoPiece> {
    val visible = mine.filter { !it.hidden }.sortedBy { it.compStartMs }
    val donors = other.filter { !it.hidden }.sortedBy { it.compStartMs }
    val out = ArrayList<VideoPiece>()
    var cursor = 0L
    for (piece in visible) {
      if (piece.compStartMs > cursor) {
        out.addAll(hiddenCovering(donors, cursor, piece.compStartMs))
      }
      out.add(piece)
      cursor = max(cursor, piece.compStartMs + piece.compDurMs)
    }
    if (cursor < totalMs) {
      out.addAll(hiddenCovering(donors, cursor, totalMs))
    }
    return out
  }

  private fun hiddenCovering(
    donors: List<VideoPiece>,
    from: Long,
    to: Long,
  ): List<VideoPiece> {
    val result = ArrayList<VideoPiece>()
    var cursor = from
    while (cursor < to) {
      val donor = donors.firstOrNull { piece ->
        cursor >= piece.compStartMs && cursor < piece.compStartMs + piece.compDurMs
      } ?: break
      val gapEnd = min(to, donor.compStartMs + donor.compDurMs)
      val compDur = gapEnd - cursor
      if (compDur <= 0L || donor.compDurMs <= 0L) break
      val srcDur = compDur * donor.srcDurMs / donor.compDurMs
      val srcOffset = (cursor - donor.compStartMs) * donor.srcDurMs / donor.compDurMs
      if (srcDur > 0L) {
        result.add(
          VideoPiece(
            compStartMs = cursor,
            compDurMs = compDur,
            srcStartMs = donor.srcStartMs + srcOffset,
            srcDurMs = srcDur,
            hidden = true,
          ),
        )
      }
      cursor = gapEnd
    }
    return result
  }

  /**
   * Timeline ms of a [wantMs] transition overhang the file can fill with
   * [spareSrcMs] of picture beyond the cut. A rest under one frame plays too.
   */
  private fun handleMs(wantMs: Long, spareSrcMs: Long, mediaDur: Long, segDur: Long): Long {
    if (mediaDur <= 0L || segDur <= 0L) return 0L
    val have = min(wantMs, spareSrcMs.coerceAtLeast(0L) * segDur / mediaDur)
    return if (wantMs - have <= HOLD_SLICE_MS) wantMs else have
  }

  private fun transitionHalf(tdMs: Long): Pair<Long, Long> {
    val before = tdMs / 2
    return before to (tdMs - before)
  }
}

/** End slice of the file shown as a held frame; also the rest not worth one. */
private const val HOLD_SLICE_MS = 10L

private data class ExportSegment(
  val startMs: Long,
  val endMs: Long,
  val durationMs: Long,
  val sourcePath: String,
  /** Length of the whole file; what lies past [endMs] is trimmed away. */
  val sourceDurationMs: Long = endMs,
  val mediaKind: String = "video",
  val frame: ClipFrame? = null,
  val transitionMs: Long,
  val effect: String,
  val layers: List<MotionLayer> = emptyList(),
  val kind: String = "",
  val reverse: Boolean = false,
  val edge: String = "",
  val scaleFrom: Float = 0.84f,
  val scaleTo: Float = 1f,
) {
  val isImage: Boolean get() = mediaKind == "image"
  val mediaMs: Long get() = (endMs - startMs).coerceAtLeast(0L)

  /** Plays faster or slower than recorded; 1 ms apart is only rounding. */
  val changesSpeed: Boolean
    get() = mediaMs > 0L && durationMs > 0L && kotlin.math.abs(mediaMs - durationMs) > 1L

  fun sameSpeedAs(other: ExportSegment): Boolean {
    if (!changesSpeed && !other.changesSpeed) return true
    if (changesSpeed != other.changesSpeed) return false
    val mine = mediaMs.toDouble() / durationMs
    val theirs = other.mediaMs.toDouble() / other.durationMs
    return kotlin.math.abs(mine - theirs) < 0.05
  }
}

internal data class VideoPiece(
  val compStartMs: Long,
  val compDurMs: Long,
  val srcStartMs: Long,
  val srcDurMs: Long,
  val sourcePath: String = "",
  val mediaKind: String = "video",
  val hidden: Boolean = false,
  val frame: ClipFrame? = null,
) {
  val isImage: Boolean get() = mediaKind == "image"
}

internal data class BlendWindow(
  val startMs: Long,
  val durationMs: Long,
  val effect: String,
  val outgoingTrack: Int,
  val incomingTrack: Int,
  val layers: List<MotionLayer> = emptyList(),
  val kind: String = "",
  val reverse: Boolean = false,
  val edge: String = "",
  val scaleFrom: Float = 0.84f,
  val scaleTo: Float = 1f,
  /** Last-segment outro into the black pad (no incoming clip). */
  val toBlack: Boolean = false,
)

internal data class MotionLayer(
  val property: String,
  val from: Float,
  val to: Float,
  val easing: String,
  val target: String,
  val start: Float,
  val end: Float,
  val mode: String = "",
  val columns: Int = 0,
  val rows: Int = 0,
  val gap: Float = 0f,
  val stagger: Float = 0f,
  /** Ripple bend strength (catalog intensity). */
  val amount: Float = 0.7f,
)

internal data class MotionPose(
  var opacity: Float = 1f,
  var scale: Float = 1f,
  var turns: Float = 0f,
  var tx: Float = 0f,
  var ty: Float = 0f,
  var blur: Float = 0f,
  var blurMode: String = "",
  var brightness: Float = 0f,
  var wipe: Float = 0f,
  var wipeEdge: String = "left",
  var ripple: Float = 0f,
  var rotationY: Float = 0f,
)

private fun parseMotionLayers(raw: Any?): List<MotionLayer> {
  val list = raw as? List<*> ?: return emptyList()
  val layers = ArrayList<MotionLayer>()
  for (item in list) {
    val map = item as? Map<*, *> ?: continue
    val property = map["property"] as? String ?: continue
    val start = (map["start"] as? Number)?.toFloat() ?: 0f
    val end = (map["end"] as? Number)?.toFloat() ?: 1f
    layers.add(
      MotionLayer(
        property = property,
        from = (map["from"] as? Number)?.toFloat() ?: 0f,
        to = (map["to"] as? Number)?.toFloat() ?: 0f,
        easing = map["easing"] as? String ?: "linear",
        target = map["target"] as? String ?: "A",
        start = start,
        end = max(start, end),
        mode = (map["mode"] as? String)?.lowercase(Locale.US) ?: "",
        columns = ((map["grid"] as? Map<*, *>)?.get("columns") as? Number)?.toInt() ?: 0,
        rows = ((map["grid"] as? Map<*, *>)?.get("rows") as? Number)?.toInt() ?: 0,
        gap = ((map["grid"] as? Map<*, *>)?.get("gap") as? Number)?.toFloat() ?: 0f,
        stagger = ((map["grid"] as? Map<*, *>)?.get("stagger") as? Number)?.toFloat() ?: 0f,
        amount = (map["amount"] as? Number)?.toFloat() ?: 0.7f,
      ),
    )
  }
  return layers
}

internal fun motionEase(t: Float, name: String): Float {
  val u = t.coerceIn(0f, 1f)
  return when (name) {
    "easeOut" -> 1f - (1f - u) * (1f - u) * (1f - u)
    "easeIn" -> u * u * u
    "easeInOut" ->
      if (u < 0.5f) 4f * u * u * u
      else {
        val v = -2f * u + 2f
        1f - (v * v * v) / 2f
      }
    else -> u
  }
}

/** Same pose evaluation as iOS [evaluateExportPoses], for fields OverlaySettings can draw. */
/**
 * True when both clips stay stacked on the same frame (no slide, wipe, flip,
 * ripple or grid). Such blends cross-fade, and the clip underneath is drawn
 * at min(1, bottom + top) opacity so the mix never dips toward black
 * (spec §4.4b). Same rule as iOS and the Flutter preview.
 */
internal fun motionLayersOverlap(layers: List<MotionLayer>): Boolean {
  return !topSpinsPastFade(layers) && layers.none {
    it.columns > 0 || it.property == "translateX" || it.property == "translateY" ||
      it.property == "wipe" || it.property == "rotationY" || it.property == "ripple"
  }
}

/**
 * The top clip still turns after the clip under it has faded out. It does not
 * cover the frame then, so the faded clip must really be gone.
 */
private fun topSpinsPastFade(layers: List<MotionLayer>): Boolean {
  val top = if (motionOutgoingOnTop(layers)) "A" else "B"
  val fade = layers.lastOrNull {
    it.property == "opacity" && it.target != top && it.target != "both" && it.to <= 0f
  } ?: return false
  return layers.any {
    it.property == "rotation" && it.target == top && it.from != it.to && it.end > fade.end
  }
}

internal fun motionOutgoingOnTop(layers: List<MotionLayer>): Boolean {
  var top: String? = null
  for (layer in layers) {
    if (layer.target == "A" || layer.target == "B") top = layer.target
  }
  return top == "A"
}

internal fun evaluateMotionPoses(layers: List<MotionLayer>, t: Float): Pair<MotionPose, MotionPose> {
  val outgoing = MotionPose()
  val incoming = MotionPose(opacity = 0f)
  val hasOpacity = layers.any { it.property == "opacity" }
  if (!hasOpacity) {
    val spatial = layers.any {
      it.property == "translateX" || it.property == "translateY" ||
        it.property == "rotation" || it.property == "rotationY" ||
        it.property == "ripple" || it.property == "wipe"
    }
    if (spatial) {
      outgoing.opacity = 1f
      incoming.opacity = 1f
    } else {
      outgoing.opacity = 1f - t
      incoming.opacity = t
    }
  }
  // The incoming clip can already show before one of its moves starts; it
  // waits at that move's first value instead of flashing full size.
  val written = HashSet<String>()
  for (layer in layers) {
    if (layer.target == "A" || !written.add(layer.property)) continue
    if (layer.target != "B" || t >= layer.start) continue
    when (layer.property) {
      "scale" -> incoming.scale = layer.from
      "rotation" -> incoming.turns = layer.from
      "translateX" -> incoming.tx = layer.from
      "translateY" -> incoming.ty = layer.from
      "blur" -> {
        incoming.blur = layer.from
        if (layer.mode.isNotEmpty()) incoming.blurMode = layer.mode
      }
    }
  }
  var outgoingOpacity = false
  var incomingOpacity = false
  for (layer in layers) {
    if (t < layer.start) continue
    val span = max(layer.end - layer.start, 0.0001f)
    val local = ((t - layer.start) / span).coerceIn(0f, 1f)
    val value = layer.from + (layer.to - layer.from) * motionEase(local, layer.easing)
    fun apply(pose: MotionPose, markOpacity: Boolean): Boolean {
      when (layer.property) {
        "opacity" -> {
          pose.opacity = value.coerceIn(0f, 1f)
          return true
        }
        "scale" -> pose.scale = value
        "rotation" -> pose.turns = value
        "translateX" -> pose.tx = value
        "translateY" -> pose.ty = value
        "blur" -> {
          pose.blur = value
          if (layer.mode.isNotEmpty()) pose.blurMode = layer.mode
        }
        "brightness" -> pose.brightness = value
        "wipe" -> {
          pose.wipe = value.coerceIn(0f, 1f)
          if (layer.mode.isNotEmpty()) pose.wipeEdge = layer.mode
        }
        "ripple" -> pose.ripple = value.coerceIn(0f, 1f)
        "rotationY" -> pose.rotationY = value
      }
      return markOpacity
    }
    if (layer.target == "A" || layer.target == "both") {
      outgoingOpacity = apply(outgoing, outgoingOpacity)
    }
    if (layer.target == "B" || layer.target == "both") {
      incomingOpacity = apply(incoming, incomingOpacity)
    }
  }
  if (hasOpacity) {
    // §4.4: only a side with no authored opacity layer mirrors the other.
    // A side whose opacity layer has not started yet keeps its own value.
    val authoredA = layers.any { it.property == "opacity" && (it.target == "A" || it.target == "both") }
    val authoredB = layers.any { it.property == "opacity" && (it.target == "B" || it.target == "both") }
    if (outgoingOpacity && !authoredB) incoming.opacity = 1f - outgoing.opacity
    if (incomingOpacity && !authoredA) outgoing.opacity = 1f - incoming.opacity
  }
  return outgoing to incoming
}

private fun motionLayersDrawable(layers: List<MotionLayer>): Boolean {
  return layers.any {
    it.property == "opacity" || it.property == "scale" || it.property == "rotation" ||
      it.property == "translateX" || it.property == "translateY"
  }
}

internal data class ExportPlan(
  val tracks: Array<ArrayList<VideoPiece>>,
  val blends: List<BlendWindow>,
  val totalMs: Long,
  /**
   * Clip sound, back to back at 1x like the export mixdown: each clip from its
   * cut to the next, never the stretched transition halves (MediaPlayer plays
   * at 1x, so following those re-seeked and replayed the blend's first half).
   */
  val audioSpans: List<VideoPiece> = emptyList(),
)

private class ConstantSpeed(private val speed: Float) : SpeedProvider {
  override fun getSpeed(timeUs: Long): Float = speed
  override fun getNextSpeedChangeTimeUs(timeUs: Long): Long = C.TIME_UNSET
}

private class PiecewiseSpeed(
  private val changes: List<Pair<Long, Float>>,
) : SpeedProvider {
  override fun getSpeed(timeUs: Long): Float {
    var speed = changes.first().second
    for ((at, value) in changes) {
      if (at > timeUs) break
      speed = value
    }
    return speed
  }

  override fun getNextSpeedChangeTimeUs(timeUs: Long): Long {
    for ((at, _) in changes) {
      if (at > timeUs) return at
    }
    return C.TIME_UNSET
  }
}

/**
 * Blend windows the timeline mixer reads on every frame.
 * Applying a transition replaces this list. The player stays open.
 */
internal class TimelineMix {
  val blends = ArrayList<BlendWindow>()
  val tracks = arrayOf(ArrayList<VideoPiece>(), ArrayList<VideoPiece>())
  var sourcePath: String = ""
  /** Called on the GL thread after the output frame for [ms] is drawn. */
  @Volatile var onDrawnMs: ((Long) -> Unit)? = null
  private val playback = arrayOf(ArrayList<VideoPiece>(), ArrayList<VideoPiece>())

  fun set(plan: ExportPlan) {
    blends.clear()
    blends.addAll(plan.blends)
    tracks[0].clear()
    tracks[0].addAll(plan.tracks[0])
    tracks[1].clear()
    tracks[1].addAll(plan.tracks[1])
  }

  fun setPlayback(plan: ExportPlan) {
    playback[0].clear()
    playback[0].addAll(plan.tracks[0])
    playback[1].clear()
    playback[1].addAll(plan.tracks[1])
  }

  /** Source time of the incoming clip at [compMs], in microseconds. */
  fun incomingSourceUs(compMs: Long): Long {
    val blend = blends.firstOrNull { compMs >= it.startMs && compMs < it.startMs + it.durationMs }
      ?: return compMs * 1000L
    val pieces = tracks.getOrNull(blend.incomingTrack) ?: return compMs * 1000L
    val piece = pieces.firstOrNull {
      !it.hidden && compMs >= it.compStartMs && compMs < it.compStartMs + it.compDurMs
    } ?: return compMs * 1000L
    if (piece.compDurMs <= 0L) return piece.srcStartMs * 1000L
    val t = (compMs - piece.compStartMs).toDouble() / piece.compDurMs.toDouble()
    return ((piece.srcStartMs + t * piece.srcDurMs) * 1000.0).toLong()
  }

  fun matchesPlayback(plan: ExportPlan): Boolean {
    if (playback[0].size != plan.tracks[0].size || playback[1].size != plan.tracks[1].size) {
      return false
    }
    for (track in playback.indices) {
      for (index in playback[track].indices) {
        val have = playback[track][index]
        val want = plan.tracks[track][index]
        if (have.compStartMs != want.compStartMs ||
          have.compDurMs != want.compDurMs ||
          have.srcStartMs != want.srcStartMs ||
          have.srcDurMs != want.srcDurMs
        ) {
          return false
        }
      }
    }
    return true
  }

  fun matches(plan: ExportPlan): Boolean {
    if (tracks[0].size != plan.tracks[0].size || tracks[1].size != plan.tracks[1].size) {
      return false
    }
    for (track in tracks.indices) {
      for (index in tracks[track].indices) {
        val have = tracks[track][index]
        val want = plan.tracks[track][index]
        if (have.compStartMs != want.compStartMs ||
          have.compDurMs != want.compDurMs ||
          have.srcStartMs != want.srcStartMs ||
          have.srcDurMs != want.srcDurMs ||
          have.hidden != want.hidden
        ) {
          return false
        }
      }
    }
    return true
  }
}

@UnstableApi
private class TransitionCompositor(
  private val width: Int,
  private val height: Int,
  private val mix: TimelineMix,
) : VideoCompositorSettings {
  private var overlayLogs = 0
  private var lastOverlayKey = ""

  override fun getOutputSize(inputSizes: List<Size>): Size = Size(width, height)

  override fun getOverlaySettings(inputId: Int, presentationTimeUs: Long): OverlaySettings {
    val ms = presentationTimeUs / 1000L
    val blend = mix.blends.firstOrNull { ms >= it.startMs && ms < it.startMs + it.durationMs }
    val packed = blend != null && (inputId == blend.outgoingTrack || inputId == blend.incomingTrack)
    val covered = covers(inputId, ms)
    val action = when {
      packed -> "pack"
      covered -> "opaque"
      else -> "hidden"
    }
    val key = "$inputId:$action:${blend?.startMs ?: -1}:${ms / 250}"
    if (overlayLogs < 24 || key != lastOverlayKey) {
      Log.i(
        "NativeVideoEngine",
        "composite input=$inputId tUs=$presentationTimeUs ms=$ms action=$action " +
          "blendStart=${blend?.startMs ?: -1} covers=$covered " +
          "windows=${mix.blends.joinToString { "${it.startMs}+${it.durationMs}" }}",
      )
      overlayLogs++
      lastOverlayKey = key
    }
    if (blend != null && packed) return packHalf(inputId == blend.outgoingTrack)
    return if (covered) opaque() else hidden()
  }

  private fun packHalf(left: Boolean): OverlaySettings {
    return StaticOverlaySettings.Builder()
      .setAlphaScale(1f)
      .setScale(0.5f, 1f)
      .setBackgroundFrameAnchor(if (left) -0.5f else 0.5f, 0f)
      .build()
  }

  private fun covers(track: Int, ms: Long): Boolean {
    val pieces = mix.tracks.getOrNull(track) ?: return false
    return pieces.any {
      !it.hidden && ms >= it.compStartMs && ms < it.compStartMs + it.compDurMs
    }
  }

  private fun blendSettings(inputId: Int, blend: BlendWindow, t: Float): OverlaySettings {
    if (motionLayersDrawable(blend.layers)) {
      val (outgoing, incoming) = evaluateMotionPoses(blend.layers, t)
      val pose = if (inputId == blend.outgoingTrack) outgoing else incoming
      return poseSettings(pose)
    }
    return when (blend.effect) {
      "slideleft", "pushleft" ->
        shift(if (inputId == blend.outgoingTrack) -t else 1f - t, 0f)
      "slideright", "pushright" ->
        shift(if (inputId == blend.outgoingTrack) t else -(1f - t), 0f)
      "slideup", "pushup" ->
        shift(0f, if (inputId == blend.outgoingTrack) t else -(1f - t))
      "slidedown", "pushdown" ->
        shift(0f, if (inputId == blend.outgoingTrack) -t else 1f - t)
      "coverleft" -> cover(inputId, blend, axisX = true, incomingFrom = 1f, t = t)
      "coverright" -> cover(inputId, blend, axisX = true, incomingFrom = -1f, t = t)
      "coverup" -> cover(inputId, blend, axisX = false, incomingFrom = -1f, t = t)
      "coverdown" -> cover(inputId, blend, axisX = false, incomingFrom = 1f, t = t)
      else -> fade(inputId, blend, t)
    }
  }

  private fun cover(
    inputId: Int,
    blend: BlendWindow,
    axisX: Boolean,
    incomingFrom: Float,
    t: Float,
  ): OverlaySettings {
    val incomingOnTop = blend.incomingTrack == 0
    if (incomingOnTop) {
      if (inputId != blend.incomingTrack) return opaque()
      val delta = incomingFrom * (1f - t)
      return if (axisX) shift(delta, 0f) else shift(0f, delta)
    }
    if (inputId != blend.outgoingTrack) return opaque()
    val delta = -incomingFrom * t
    return if (axisX) shift(delta, 0f) else shift(0f, delta)
  }

  private fun fade(inputId: Int, blend: BlendWindow, t: Float): OverlaySettings {
    val outgoingOnTop = blend.outgoingTrack == 0
    val alpha = if (inputId == blend.outgoingTrack) {
      if (outgoingOnTop) 1f - t else 1f
    } else if (outgoingOnTop) {
      1f
    } else {
      t
    }
    return StaticOverlaySettings.Builder().setAlphaScale(alpha).build()
  }

  private fun shift(x: Float, y: Float): OverlaySettings {
    val cx = x.coerceIn(-1f, 1f)
    val cy = y.coerceIn(-1f, 1f)
    if (cx == 0f && cy == 0f) return opaque()
    return StaticOverlaySettings.Builder()
      .setAlphaScale(1f)
      .setOverlayFrameAnchor(-cx, -cy)
      .setBackgroundFrameAnchor(cx, cy)
      .build()
  }

  private fun poseSettings(pose: MotionPose): OverlaySettings {
    if (pose.opacity <= 0.001f || kotlin.math.abs(pose.scale) < 0.001f) return hidden()
    val builder = StaticOverlaySettings.Builder()
      .setAlphaScale(pose.opacity.coerceIn(0f, 1f))
      .setScale(pose.scale, pose.scale)
      .setRotationDegrees(pose.turns * 360f)
    val cx = pose.tx.coerceIn(-1f, 1f)
    val cy = pose.ty.coerceIn(-1f, 1f)
    if (cx != 0f || cy != 0f) {
      builder.setOverlayFrameAnchor(-cx, -cy).setBackgroundFrameAnchor(cx, cy)
    }
    return builder.build()
  }

  private fun opaque(): OverlaySettings = StaticOverlaySettings.Builder().setAlphaScale(1f).build()

  private fun hidden(): OverlaySettings = StaticOverlaySettings.Builder().setAlphaScale(0f).build()
}

private data class OverlaySpan(
  val startMs: Long,
  val endMs: Long,
  val sourceStartMs: Long,
)

private fun entranceFrameIndex(
  elapsedMs: Long,
  durationMs: Int,
  frameCount: Int,
  loop: Boolean = false,
): Int {
  if (frameCount <= 1) return 0
  if (loop) {
    if (durationMs <= 0) return 0
    val t = if (elapsedMs < 0L) 0L else elapsedMs % durationMs
    return ((t.toDouble() / durationMs.toDouble()) * frameCount)
      .toInt()
      .coerceIn(0, frameCount - 1)
  }
  if (durationMs <= 0 || elapsedMs >= durationMs) return frameCount - 1
  if (elapsedMs <= 0L) return 0
  val progress = elapsedMs.toDouble() / durationMs.toDouble()
  return (progress * (frameCount - 1)).roundToInt().coerceIn(0, frameCount - 1)
}

@UnstableApi
private class TimedBitmapOverlay(
  private val overlay: Map<*, *>,
  private val spans: List<OverlaySpan>,
) : BitmapOverlay() {
  private val cache = HashMap<String, Bitmap>()

  override fun getBitmap(presentationTimeUs: Long): Bitmap {
    val path = imagePath(presentationTimeUs / 1000L) ?: return emptyBitmap
    synchronized(cache) {
      cache[path]?.let { if (!it.isRecycled) return it }
      val decoded = BitmapFactory.decodeFile(path) ?: return emptyBitmap
      val placed = fullFrame(decoded, rectFor(path))
      cache[path] = placed
      return placed
    }
  }

  /** Where a PNG cut to its painted pixels sits in the raster frame. */
  private fun rectFor(path: String): List<Int>? {
    fun ints(raw: Any?): List<Int>? {
      val values = (raw as? List<*>)?.map { (it as? Number)?.toInt() ?: return null }
      return values?.takeIf { it.size == 4 }
    }
    if (overlay["path"] as? String == path) return ints(overlay["rect"])
    val index = Regex("""frame_(\d+)\.png$""").find(path)?.groupValues?.get(1)?.toIntOrNull()
      ?: return null
    return ints((overlay["frameRects"] as? List<*>)?.getOrNull(index - 1))
  }

  /** This overlay path draws full-frame bitmaps: put a cut PNG back in place. */
  private fun fullFrame(bitmap: Bitmap, rect: List<Int>?): Bitmap {
    val w = (overlay["rasterWidth"] as? Number)?.toInt() ?: 0
    val h = (overlay["rasterHeight"] as? Number)?.toInt() ?: 0
    if (rect == null || w <= 0 || h <= 0) return bitmap
    val frame = Bitmap.createBitmap(w, h, Bitmap.Config.ARGB_8888)
    android.graphics.Canvas(frame).drawBitmap(
      bitmap,
      null,
      android.graphics.Rect(rect[0], rect[1], rect[0] + rect[2], rect[1] + rect[3]),
      null,
    )
    bitmap.recycle()
    return frame
  }

  override fun getOverlaySettings(presentationTimeUs: Long): OverlaySettings {
    val ms = presentationTimeUs / 1000L
    val on = spans.any { ms in it.startMs until it.endMs }
    return StaticOverlaySettings.Builder().setAlphaScale(if (on) 1f else 0f).build()
  }

  private fun imagePath(timeMs: Long): String? {
    val file = overlay["path"] as? String
    if (file != null) return file
    val dir = overlay["sequenceDir"] as? String ?: return null
    val count = (overlay["frameCount"] as? Number)?.toInt() ?: return null
    if (count <= 0) return null
    if (spans.isEmpty()) return null
    val overlayStart = (overlay["overlayStartMs"] as? Number)?.toInt() ?: 0
    val duration = (overlay["entranceDurationMs"] as? Number)?.toInt() ?: 0
    val loop = when (val raw = overlay["loop"]) {
      is Boolean -> raw
      is Number -> raw.toInt() != 0
      else -> false
    }
    val span = spans.firstOrNull { timeMs in it.startMs until it.endMs } ?: spans.first()
    val elapsed = (span.sourceStartMs - overlayStart + (timeMs - span.startMs)).coerceAtLeast(0L)
    val index = entranceFrameIndex(elapsed, duration, count, loop)
    return String.format(Locale.US, "%s/frame_%04d.png", dir, index + 1)
  }

  companion object {
    private val emptyBitmap: Bitmap = Bitmap.createBitmap(1, 1, Bitmap.Config.ARGB_8888)
  }
}

@UnstableApi
private object WaveformDecoder {
  private const val DEQUEUE_TIMEOUT_US = 5_000L

  /** Decoder rounds in a row without any input or output before giving up. */
  private const val MAX_IDLE_ROUNDS = 1_000

  /**
   * Loudest level in each of [peakCount] equal parts of the whole file, scaled
   * to 0..1. Only the peaks are kept while decoding, so memory does not grow
   * with the length. Empty when there is no audio stream or it can't be read.
   */
  fun decodePeaks(path: String, peakCount: Int, fileDurationMs: Long): List<Double> {
    val extractor = android.media.MediaExtractor()
    var codec: android.media.MediaCodec? = null
    try {
      extractor.setDataSource(path)
      val track = (0 until extractor.trackCount).firstOrNull { i ->
        MimeTypes.isAudio(extractor.getTrackFormat(i).getString(MediaFormat.KEY_MIME))
      } ?: return emptyList()
      val format = extractor.getTrackFormat(track)
      // The timeline places peaks by the file's length, so prefer that one.
      val durationUs = when {
        fileDurationMs > 0 -> fileDurationMs * 1_000
        format.containsKey(MediaFormat.KEY_DURATION) -> format.getLong(MediaFormat.KEY_DURATION)
        else -> 0L
      }
      if (durationUs <= 0) return emptyList()
      extractor.selectTrack(track)
      val decoder = android.media.MediaCodec.createDecoderByType(
        format.getString(MediaFormat.KEY_MIME)!!,
      )
      codec = decoder
      decoder.configure(format, null, null, 0)
      decoder.start()
      return normalize(readLoudest(extractor, decoder, format, peakCount, durationUs))
    } catch (e: Exception) {
      Log.w("NativeVideoEngine", "waveform decode failed", e)
      return emptyList()
    } finally {
      codec?.release()
      extractor.release()
    }
  }

  private fun readLoudest(
    extractor: android.media.MediaExtractor,
    codec: android.media.MediaCodec,
    inputFormat: MediaFormat,
    peakCount: Int,
    durationUs: Long,
  ): IntArray {
    val loudest = IntArray(peakCount)
    var sampleRate = inputFormat.getInteger(MediaFormat.KEY_SAMPLE_RATE)
    var channels = inputFormat.getInteger(MediaFormat.KEY_CHANNEL_COUNT)
    var chunk = ShortArray(0)
    // An mp3 frame says where it ends, so many fit in one buffer. Handing them
    // over one by one (26 ms each) took 12 s for 100 s of music on a slow phone.
    val packed = inputFormat.getString(MediaFormat.KEY_MIME) == MimeTypes.AUDIO_MPEG
    val info = android.media.MediaCodec.BufferInfo()
    var inputDone = false
    var idleRounds = 0
    while (true) {
      idleRounds++
      if (!inputDone) {
        val inIndex = codec.dequeueInputBuffer(DEQUEUE_TIMEOUT_US)
        if (inIndex >= 0) {
          idleRounds = 0
          val input = codec.getInputBuffer(inIndex)!!
          var size = extractor.readSampleData(input, 0)
          if (size < 0) {
            codec.queueInputBuffer(
              inIndex, 0, 0, 0, android.media.MediaCodec.BUFFER_FLAG_END_OF_STREAM,
            )
            inputDone = true
          } else {
            val timeUs = extractor.sampleTime
            extractor.advance()
            while (packed && extractor.sampleSize in 1..(input.capacity() - size).toLong()) {
              size += extractor.readSampleData(input, size)
              extractor.advance()
            }
            codec.queueInputBuffer(inIndex, 0, size, timeUs, 0)
          }
        }
      }
      val outIndex = codec.dequeueOutputBuffer(info, if (inputDone) DEQUEUE_TIMEOUT_US else 0)
      if (outIndex == android.media.MediaCodec.INFO_OUTPUT_FORMAT_CHANGED) {
        // The decoder's real output can differ from the file's header.
        sampleRate = codec.outputFormat.getInteger(MediaFormat.KEY_SAMPLE_RATE)
        channels = codec.outputFormat.getInteger(MediaFormat.KEY_CHANNEL_COUNT)
        continue
      }
      if (outIndex < 0) {
        check(idleRounds < MAX_IDLE_ROUNDS) { "audio decoder stalled" }
        continue
      }
      idleRounds = 0
      // Position and limit are already set to this buffer's samples.
      val out = codec.getOutputBuffer(outIndex)!!.order(ByteOrder.LITTLE_ENDIAN).asShortBuffer()
      val count = out.remaining()
      if (chunk.size < count) chunk = ShortArray(count)
      out.get(chunk, 0, count)
      codec.releaseOutputBuffer(outIndex, false)
      for (i in 0 until count) {
        val timeUs = info.presentationTimeUs + (i / channels) * 1_000_000L / sampleRate
        if (timeUs < 0) continue
        val bucket = (timeUs * peakCount / durationUs).toInt()
        if (bucket >= peakCount) break
        val level = abs(chunk[i].toInt())
        if (level > loudest[bucket]) loudest[bucket] = level
      }
      if (info.flags and android.media.MediaCodec.BUFFER_FLAG_END_OF_STREAM != 0) return loudest
    }
  }

  /** Same rule as iOS: near-silent files keep their raw, small values. */
  private fun normalize(loudest: IntArray): List<Double> {
    val peaks = loudest.map { (it / 32768.0).coerceIn(0.0, 1.0) }
    val tallest = peaks.maxOrNull() ?: return emptyList()
    if (tallest <= 0.05) return peaks
    return peaks.map { (it / tallest).coerceIn(0.0, 1.0) }
  }
}

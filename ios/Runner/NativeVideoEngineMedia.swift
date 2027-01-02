import AVFoundation
import Accelerate
#if os(iOS)
import Flutter
import UIKit
#else
import AppKit
import FlutterMacOS
#endif

// MARK: - Probe / waveform / export (AVFoundation + VideoToolbox)

private var activeExportSession: AVAssetExportSession?

enum NativeVideoEngineMedia {
  static func cancelExport() {
    activeExportSession?.cancelExport()
  }

  static func probe(path: String) throws -> [String: Any] {
    let url = URL(fileURLWithPath: path)
    let asset = AVURLAsset(url: url)
    let video = asset.tracks(withMediaType: .video).first
    let audio = asset.tracks(withMediaType: .audio).first
    var width = 1080
    var height = 1920
    if let video {
      let size = video.naturalSize.applying(video.preferredTransform)
      width = Int(abs(size.width).rounded())
      height = Int(abs(size.height).rounded())
    } else if let size = engineImagePixelSize(path: path) {
      // Stills: the size with EXIF orientation applied, so a portrait
      // photo reports portrait (the canvas may follow a first-clip photo).
      width = Int(size.width.rounded())
      height = Int(size.height.rounded())
    }
    let durationMs = wholeMs(asset.duration) ?? 0
    return [
      // Files of the same format share a decoder in the export.
      "format": (video == nil ? nil : videoFormatKey(path: path)) as Any? ?? NSNull(),
      "hasAudio": audio != nil,
      "durationMs": max(0, durationMs),
      "width": max(1, width),
      "height": max(1, height),
      "fps": Double(video?.nominalFrameRate ?? 0),
    ]
  }

  static func decodeWaveform(path: String, peakCount: Int) throws -> [String: Any] {
    let url = URL(fileURLWithPath: path)
    // Prefer AVAudioFile for pure audio; fall back to AVAssetReader for video.
    if let fileResult = try? decodeWaveformAudioFile(url: url, peakCount: peakCount) {
      return fileResult
    }
    return try decodeWaveformAssetReader(url: url, peakCount: peakCount)
  }

  /// Reads the sound in small chunks: a whole hour in one buffer took 2 GB and
  /// iOS killed the app.
  private static func decodeWaveformAudioFile(url: URL, peakCount: Int) throws -> [String: Any] {
    let file = try AVAudioFile(forReading: url)
    let format = file.processingFormat
    let channels = Int(format.channelCount)
    let frames = Int(file.length)
    let chunkFrames = 65_536
    guard frames > 0, channels > 0,
          let buffer = AVAudioPCMBuffer(
            pcmFormat: format,
            frameCapacity: AVAudioFrameCount(min(chunkFrames, frames))
          )
    else {
      throw NSError(domain: "NativeVideoEngine", code: 10)
    }
    let buckets = max(1, peakCount)
    let bucketSize = max(1, frames / buckets)
    // Loudest sum of |channel| values in each bucket.
    var sums = [Float](repeating: 0, count: buckets)
    var level = [Float](repeating: 0, count: Int(buffer.frameCapacity))
    var channelLevel = level
    var position = 0
    while position < frames {
      try file.read(into: buffer)
      let count = Int(buffer.frameLength)
      guard count > 0, let data = buffer.floatChannelData else { break }
      vDSP_vabs(data[0], 1, &level, 1, vDSP_Length(count))
      for channel in 1..<max(channels, 1) {
        vDSP_vabs(data[channel], 1, &channelLevel, 1, vDSP_Length(count))
        vDSP_vadd(level, 1, channelLevel, 1, &level, 1, vDSP_Length(count))
      }
      var offset = 0
      while offset < count {
        let bucket = (position + offset) / bucketSize
        if bucket >= buckets { break }
        let end = min(count, (bucket + 1) * bucketSize - position)
        var loudest: Float = 0
        level.withUnsafeBufferPointer { samples in
          vDSP_maxv(samples.baseAddress! + offset, 1, &loudest, vDSP_Length(end - offset))
        }
        sums[bucket] = max(sums[bucket], loudest)
        offset = end
      }
      position += count
    }
    guard position > 0 else { return ["peaks": [Double](), "durationMs": 0] }

    var peaks = sums.map { Double($0 / Float(channels)).clamped(to: 0...1) }
    if let tallest = peaks.max(), tallest > 0.05 {
      peaks = peaks.map { ($0 / tallest).clamped(to: 0...1) }
    }
    let durationMs = Int((Double(position) / format.sampleRate) * 1000)
    return ["peaks": peaks, "durationMs": durationMs]
  }

  private static func decodeWaveformAssetReader(url: URL, peakCount: Int) throws -> [String: Any] {
    let asset = AVURLAsset(url: url)
    guard let track = asset.tracks(withMediaType: .audio).first else {
      // No audio stream — empty peaks (never fabricate a flat "waveform").
      return ["peaks": [Double](), "durationMs": 0]
    }
    let reader = try AVAssetReader(asset: asset)
    let output = AVAssetReaderTrackOutput(
      track: track,
      outputSettings: [
        AVFormatIDKey: kAudioFormatLinearPCM,
        AVLinearPCMBitDepthKey: 16,
        AVLinearPCMIsBigEndianKey: false,
        AVLinearPCMIsFloatKey: false,
        AVLinearPCMIsNonInterleaved: false,
      ]
    )
    reader.add(output)
    reader.startReading()

    var samples = [Int16]()
    samples.reserveCapacity(64_000)
    while let sample = output.copyNextSampleBuffer() {
      guard let block = CMSampleBufferGetDataBuffer(sample) else { continue }
      var length = 0
      var dataPointer: UnsafeMutablePointer<Int8>?
      CMBlockBufferGetDataPointer(block, atOffset: 0, lengthAtOffsetOut: nil, totalLengthOut: &length, dataPointerOut: &dataPointer)
      if let dataPointer, length >= 2 {
        let count = length / 2
        dataPointer.withMemoryRebound(to: Int16.self, capacity: count) { ptr in
          for i in 0..<count {
            if samples.count >= 250_000 { break }
            samples.append(ptr[i])
          }
        }
      }
      if samples.count >= 250_000 { break }
    }

    let durationMs = wholeMs(asset.duration) ?? 0
    if samples.isEmpty {
      return ["peaks": [Double](), "durationMs": durationMs]
    }
    let buckets = max(1, peakCount)
    let bucketSize = max(1, samples.count / buckets)
    var peaks = [Double](repeating: 0, count: buckets)
    var tallest = 0.0
    for i in 0..<buckets {
      let start = i * bucketSize
      if start >= samples.count { break }
      let end = min(start + bucketSize, samples.count)
      var maxAbs = 0
      for s in start..<end {
        maxAbs = max(maxAbs, abs(Int(samples[s])))
      }
      let v = (Double(maxAbs) / 32768.0).clamped(to: 0...1)
      peaks[i] = v
      tallest = max(tallest, v)
    }
    if tallest > 0.05 {
      for i in 0..<peaks.count {
        peaks[i] = (peaks[i] / tallest).clamped(to: 0...1)
      }
    }
    return ["peaks": peaks, "durationMs": durationMs]
  }

  static func export(
    args: [String: Any],
    onProgress: @escaping (Double) -> Void,
    completion: @escaping (Result<String, Error>) -> Void
  ) {
    do {
      let request = try ExportRequest(args: args)
      if request.streamCopy {
        try exportStreamCopy(request: request, onProgress: onProgress, completion: completion)
      } else {
        try exportReencode(
          request: request,
          shareFormats: true,
          onProgress: onProgress
        ) { result in
          // Once more with a track per file, in case sharing was the reason.
          guard case .failure(let error) = result, sharingMayHaveFailed(error, request) else {
            completion(result)
            return
          }
          DispatchQueue.main.async {
            do {
              try exportReencode(
                request: request,
                shareFormats: false,
                onProgress: onProgress,
                completion: completion
              )
            } catch {
              completion(.failure(exportFailure(error)))
            }
          }
        }
      }
    } catch {
      completion(.failure(exportFailure(error)))
    }
  }

  /// The export failed on its own (not cancelled, interrupted or out of space)
  /// and files of one format shared a track.
  private static func sharingMayHaveFailed(_ error: Error, _ request: ExportRequest) -> Bool {
    if wasInterrupted(error) || error.localizedDescription == "export_cancelled"
      || (error as NSError).code == AVError.Code.diskFull.rawValue {
      return false
    }
    func tracks(shareFormats: Bool) -> Int {
      planExportVideoTracks(
        segments: request.segments,
        fallbackSourcePath: request.sourcePath,
        shareFormats: shareFormats
      ).count
    }
    return tracks(shareFormats: true) < tracks(shareFormats: false)
  }

  /// iOS stopped the encoder because the app left the screen or the phone was
  /// locked, or restarted the media services meanwhile. Nothing is wrong with
  /// the project: the same export works again in the foreground.
  static func wasInterrupted(_ error: Error) -> Bool {
    #if os(iOS)
    let code = (error as NSError).code
    return code == AVError.Code.operationInterrupted.rawValue
      || code == AVError.Code.mediaServicesWereReset.rawValue
    #else
    // A Mac app keeps encoding in the background.
    return false
    #endif
  }
}

private extension Comparable {
  func clamped(to range: ClosedRange<Self>) -> Self {
    min(max(self, range.lowerBound), range.upperBound)
  }
}

private struct ExportRequest {
  let sourcePath: String
  let outputPath: String
  let width: Int
  let height: Int
  let rotationDegrees: Double
  let durationMs: Int
  let streamCopy: Bool
  /// Video bits per second to aim for; nil = the encoder's best quality.
  let videoBitrate: Int?
  let fps: Int
  let segments: [[String: Any]]
  let overlays: [[String: Any]]
  let music: [[String: Any]]
  /// 4x5 colour matrix for the picture (offsets 0-255); empty = unchanged.
  let colorMatrix: [CGFloat]
  let beatMotion: BeatMotionTrack?

  init(args: [String: Any]) throws {
    guard let sourcePath = args["sourcePath"] as? String,
          let outputPath = args["outputPath"] as? String
    else {
      throw NSError(domain: "NativeVideoEngine", code: 20, userInfo: [
        NSLocalizedDescriptionKey: "Missing export paths",
      ])
    }
    self.sourcePath = sourcePath
    self.outputPath = outputPath
    width = args["width"] as? Int ?? 1080
    height = args["height"] as? Int ?? 1920
    rotationDegrees = args["rotationDegrees"] as? Double ?? 0
    durationMs = args["durationMs"] as? Int ?? 0
    streamCopy = args["streamCopy"] as? Bool ?? false
    videoBitrate = args["videoBitrate"] as? Int
    fps = args["fps"] as? Int ?? 30
    segments = args["segments"] as? [[String: Any]] ?? []
    overlays = args["overlays"] as? [[String: Any]] ?? []
    music = args["music"] as? [[String: Any]] ?? []
    colorMatrix = (args["colorMatrix"] as? [NSNumber] ?? []).map { CGFloat($0.doubleValue) }
    beatMotion = BeatMotionTrack(args["beatMotion"])
  }
}

/// Reports the session's progress until the caller stops the timer when the
/// export ends. Never stops by itself: a long timeline is still `.waiting` on
/// the first ticks, and stopping there left the progress stuck at the start.
private func startExportProgress(
  of session: AVAssetExportSession,
  rendered: ExportRenderedTime? = nil,
  onProgress: @escaping (Double) -> Void
) -> Timer {
  let total = CMTimeGetSeconds(session.timeRange.duration)
  return Timer.scheduledTimer(withTimeInterval: 0.1, repeats: true) { _ in
    let drawn = total > 0 ? min(1, (rendered?.seconds ?? 0) / total) : 0
    onProgress(max(Double(session.progress), drawn))
  }
}

/// How far into the timeline an export has drawn frames, so the progress
/// moves even while the session itself reports none.
final class ExportRenderedTime {
  private let lock = NSLock()
  private var latest = 0.0

  var seconds: Double {
    lock.lock()
    defer { lock.unlock() }
    return latest
  }

  func reached(_ seconds: Double) {
    lock.lock()
    latest = max(latest, seconds)
    lock.unlock()
  }
}

private func exportStreamCopy(
  request: ExportRequest,
  onProgress: @escaping (Double) -> Void,
  completion: @escaping (Result<String, Error>) -> Void
) throws {
  let asset = AVURLAsset(url: URL(fileURLWithPath: request.sourcePath))
  guard let segment = request.segments.first,
        let startMs = segment["startMs"] as? Int,
        let endMs = segment["endMs"] as? Int,
        let session = AVAssetExportSession(asset: asset, presetName: AVAssetExportPresetPassthrough)
  else {
    throw NSError(domain: "NativeVideoEngine", code: 21, userInfo: [
      NSLocalizedDescriptionKey: "Passthrough export unavailable",
    ])
  }
  try? FileManager.default.removeItem(atPath: request.outputPath)
  session.outputURL = URL(fileURLWithPath: request.outputPath)
  session.outputFileType = .mp4
  let start = CMTime(value: CMTimeValue(startMs), timescale: 1000)
  let duration = CMTime(value: CMTimeValue(max(0, endMs - startMs)), timescale: 1000)
  session.timeRange = CMTimeRange(start: start, duration: duration)
  activeExportSession = session

  let timer = startExportProgress(of: session, onProgress: onProgress)
  session.exportAsynchronously {
    timer.invalidate()
    if activeExportSession === session { activeExportSession = nil }
    switch session.status {
    case .completed:
      onProgress(1)
      completion(.success(request.outputPath))
    case .cancelled:
      try? FileManager.default.removeItem(atPath: request.outputPath)
      completion(.failure(NSError(domain: "NativeVideoEngine", code: 26, userInfo: [
        NSLocalizedDescriptionKey: "export_cancelled",
      ])))
    default:
      completion(.failure(exportFailure(
        session.error ?? NSError(domain: "NativeVideoEngine", code: 22, userInfo: [
          NSLocalizedDescriptionKey: "Passthrough status \(session.status.rawValue)",
        ])
      )))
    }
  }
}

/// AAC bits per second the highest quality preset writes.
private let exportAudioBitrate = 192_000

private func exportReencode(
  request: ExportRequest,
  shareFormats: Bool,
  onProgress: @escaping (Double) -> Void,
  completion: @escaping (Result<String, Error>) -> Void
) throws {
  let source = AVURLAsset(url: URL(fileURLWithPath: request.sourcePath))
  // Photo-only timeline: Dart sends the first photo as sourcePath, which has
  // no video track. Bake a still for the fallback track, like the preview
  // builder does. The still's asset must stay alive until the export ends.
  var stillAssets: [String: AVURLAsset] = [:]
  let sourceVideo = source.tracks(withMediaType: .video).first
    ?? stillFallbackTrack(
      segments: request.segments,
      fallbackPath: request.sourcePath,
      assetCache: &stillAssets
    )
  guard let sourceVideo else {
    throw NSError(domain: "NativeVideoEngine", code: 23, userInfo: [
      NSLocalizedDescriptionKey: "No video track",
    ])
  }

  let composition = AVMutableComposition()
  // Keep audio on one track without overlap so transitions don't double volume.
  let clipAudio = composition.addMutableTrack(
    withMediaType: .audio,
    preferredTrackID: kCMPersistentTrackID_Invalid
  )

  let (videoTracks, placements) = try packClips(
    composition: composition,
    segments: request.segments,
    sourceVideo: sourceVideo,
    compAudio: clipAudio,
    fallbackSourcePath: request.sourcePath,
    shareFormats: shareFormats
  )
  let compAudio = dropIfSilent(clipAudio, from: composition)

  var musicTracks: [(track: AVMutableCompositionTrack, clip: [String: Any])] = []
  for clip in request.music {
    guard let path = clip["path"] as? String else { continue }
    let musicAsset = AVURLAsset(url: URL(fileURLWithPath: path))
    guard let musicTrack = musicAsset.tracks(withMediaType: .audio).first,
          let dest = composition.addMutableTrack(
            withMediaType: .audio,
            preferredTrackID: kCMPersistentTrackID_Invalid
          )
    else { continue }
    let offsetMs = clip["sourceOffsetMs"] as? Int ?? 0
    let durationMs = clip["durationMs"] as? Int ?? 0
    let timelineMs = clip["timelineStartMs"] as? Int ?? 0
    let srcRange = CMTimeRange(
      start: CMTime(value: CMTimeValue(offsetMs), timescale: 1000),
      duration: CMTime(value: CMTimeValue(durationMs), timescale: 1000)
    )
    let at = CMTime(value: CMTimeValue(timelineMs), timescale: 1000)
    try? dest.insertTimeRange(srcRange, of: musicTrack, at: at)
    musicTracks.append((track: dest, clip: clip))
  }

  let renderSize = CGSize(width: request.width, height: request.height)

  let rendered = ExportRenderedTime()
  let videoComp = AVMutableVideoComposition()
  videoComp.renderSize = renderSize
  videoComp.frameDuration = CMTime(value: 1, timescale: CMTimeScale(request.fps))
  let videoEnd = placements.last?.end ?? composition.duration
  let requested = request.durationMs > 0
    ? CMTime(value: CMTimeValue(request.durationMs), timescale: 1000)
    : videoEnd
  // Music/text past picture: pad black frames so export length = requested.
  // Sub-frame gaps (ms rounding of the probed length) must not pad: that
  // left a black last frame.
  let needsBlackPad = needsBlackPadding(requested: requested, videoEnd: videoEnd)
  // Keeps the black still's asset alive until the export finishes.
  var padAssets: [String: AVURLAsset] = [:]
  if needsBlackPad {
    let pad = CMTimeSubtract(requested, videoEnd)
    let trackIndex = placements.last?.trackIndex ?? 0
    if trackIndex >= 0, trackIndex < videoTracks.count {
      // A trailing empty edit does not count toward composition.duration, so
      // a text-only tail (no music) was cut at picture EOF. Real black frames
      // make the export reach the requested length.
      let padMs = Int((CMTimeGetSeconds(pad) * 1000).rounded())
      let videoEndMs = Int((CMTimeGetSeconds(videoEnd) * 1000).rounded())
      if let blackPath = blackStillImagePath(),
         let still = ensureStillVideoTrack(
           imagePath: blackPath,
           holdMs: padMs,
           assetCache: &padAssets
         ) {
        try insertScaledClip(
          into: videoTracks[trackIndex],
          from: still,
          srcStartMs: 0,
          srcDurMs: padMs,
          atMs: videoEndMs,
          compDurMs: padMs,
          availableMs: trackDurationMs(still),
          stretchShortSource: true
        )
      } else {
        videoTracks[trackIndex].insertEmptyTimeRange(
          CMTimeRange(start: videoEnd, duration: pad)
        )
      }
    }
  }
  // Every export goes through the frame compositor: it letterboxes each clip
  // into the canvas on its own (a layer-instruction export applied the first
  // clip's transform to all of them) and burns text without Core Animation,
  // which crashes in the simulator (IOSurface / xpc_shmem).
  do {
    ExportOverlayStore.set(request.overlays)
    videoComp.customVideoCompositorClass = ExportFrameCompositor.self
    // Global rotation is applied on top of each clip's own orientation —
    // never replace a still's identity with the first video's transform.
    // Arg name is historical — Dart sends radians (see VideoProject.rotation).
    let global = request.rotationDegrees == 0
      ? CGAffineTransform.identity
      : CGAffineTransform(rotationAngle: CGFloat(request.rotationDegrees))
    var instructions = buildCustomExportInstructions(
      placements: placements,
      videoTracks: videoTracks,
      globalTransform: global
    )
    if needsBlackPad {
      // Empty media on the last video track → compositor paints black while
      // still burning overlays that extend past picture EOF.
      let padTrackIndex = placements.last?.trackIndex ?? 0
      let padTrackID = (padTrackIndex >= 0 && padTrackIndex < videoTracks.count)
        ? videoTracks[padTrackIndex].trackID
        : kCMPersistentTrackID_Invalid
      instructions.append(
        ExportCompositionInstruction(
          timeRange: CMTimeRange(
            start: videoEnd,
            duration: CMTimeSubtract(requested, videoEnd)
          ),
          outgoingTrackID: padTrackID,
          incomingTrackID: kCMPersistentTrackID_Invalid,
          effect: "",
          kind: "",
          reverse: false,
          layers: [],
          preferredTransform: .identity,
          incomingPreferredTransform: .identity,
          incomingScaleFrom: 1,
          incomingScaleTo: 1
        )
      )
    }
    for case let instruction as ExportCompositionInstruction in instructions {
      instruction.rendered = rendered
      instruction.colorMatrix = request.colorMatrix
      instruction.beatMotion = request.beatMotion
    }
    videoComp.instructions = instructions
  }

  try? FileManager.default.removeItem(atPath: request.outputPath)
  guard let session = AVAssetExportSession(
    asset: composition,
    presetName: AVAssetExportPresetHighestQuality
  ) else {
    throw NSError(domain: "NativeVideoEngine", code: 24, userInfo: [
      NSLocalizedDescriptionKey: "Export session unavailable",
    ])
  }
  session.outputURL = URL(fileURLWithPath: request.outputPath)
  session.outputFileType = .mp4
  session.videoComposition = videoComp
  // Sped-up clips keep their pitch, in the export as in the preview.
  session.audioTimePitchAlgorithm = .spectral
  session.audioMix = buildExportAudioMix(
    segments: request.segments,
    clipAudio: compAudio,
    music: musicTracks
  )
  // Prefer requested (video ∪ music ∪ text). Never clamp to picture EOF —
  // black pad + music may extend past placements.last.end.
  let exportDuration = CMTimeMinimum(
    requested > .zero ? requested : composition.duration,
    composition.duration
  )
  session.timeRange = CMTimeRange(start: .zero, duration: exportDuration)
  if let videoBitrate = request.videoBitrate {
    // The session has no bitrate setting. A length limit makes it spread that
    // many bytes over the whole export; nothing is cut off.
    let bitsPerSecond = Double(videoBitrate + exportAudioBitrate)
    session.fileLengthLimit = Int64(bitsPerSecond / 8 * CMTimeGetSeconds(exportDuration))
  }
  activeExportSession = session
  for (index, instruction) in videoComp.instructions.enumerated() {
    let range = instruction.timeRange
    NSLog(
      "NativeVideoEngine instruction %d %.3f-%.3f",
      index,
      CMTimeGetSeconds(range.start),
      CMTimeGetSeconds(CMTimeRangeGetEnd(range))
    )
  }
  NSLog(
    "NativeVideoEngine export start segments=%d composition=%.3fs video=%.3fs requestedMs=%d instructions=%d",
    request.segments.count,
    CMTimeGetSeconds(composition.duration),
    CMTimeGetSeconds(videoEnd),
    request.durationMs,
    videoComp.instructions.count
  )

  let timer = startExportProgress(of: session, rendered: rendered, onProgress: onProgress)
  session.exportAsynchronously {
    withExtendedLifetime(padAssets) {}
    withExtendedLifetime(stillAssets) {}
    timer.invalidate()
    ExportOverlayStore.clear()
    if activeExportSession === session { activeExportSession = nil }
    switch session.status {
    case .completed:
      onProgress(1)
      completion(.success(request.outputPath))
    case .cancelled:
      try? FileManager.default.removeItem(atPath: request.outputPath)
      completion(.failure(NSError(domain: "NativeVideoEngine", code: 26, userInfo: [
        NSLocalizedDescriptionKey: "export_cancelled",
      ])))
    default:
      let error = session.error ?? NSError(domain: "NativeVideoEngine", code: 25, userInfo: [
        NSLocalizedDescriptionKey: "Export status \(session.status.rawValue)",
      ])
      completion(.failure(exportFailure(error)))
    }
  }
}

/// Still video baked from the first segment's photo; nil if it isn't one.
private func stillFallbackTrack(
  segments: [[String: Any]],
  fallbackPath: String,
  assetCache: inout [String: AVURLAsset]
) -> AVAssetTrack? {
  guard let first = segments.first,
        (first["kind"] as? String)?.lowercased() == "image"
  else { return nil }
  let path = (first["sourcePath"] as? String)?
    .trimmingCharacters(in: .whitespacesAndNewlines)
  let imagePath = (path?.isEmpty == false) ? path! : fallbackPath
  let holdMs = first["durationMs"] as? Int ?? 1000
  return ensureStillVideoTrack(
    imagePath: imagePath,
    holdMs: max(holdMs, 1),
    assetCache: &assetCache
  )
}

/// [error] with its domain and code in the message: iOS's own text is often
/// just "The operation could not be completed".
private func exportFailure(_ error: Error) -> NSError {
  let described = describeExportError(error)
  NSLog("NativeVideoEngine export failed %@", described)
  return NSError(domain: "NativeVideoEngine", code: (error as NSError).code, userInfo: [
    NSLocalizedDescriptionKey: described,
  ])
}

private func describeExportError(_ error: Error) -> String {
  let ns = error as NSError
  var parts = ["\(ns.domain)(\(ns.code)): \(ns.localizedDescription)"]
  if let underlying = ns.userInfo[NSUnderlyingErrorKey] as? NSError {
    parts.append("underlying \(underlying.domain)(\(underlying.code)): \(underlying.localizedDescription)")
  }
  return parts.joined(separator: " | ")
}

func exportFitTransform(
  track: AVAssetTrack,
  renderSize: CGSize,
  rotationDegrees: Double
) -> CGAffineTransform {
  let natural = track.naturalSize.applying(track.preferredTransform)
  let srcW = abs(natural.width)
  let srcH = abs(natural.height)
  let scale = min(renderSize.width / max(srcW, 1), renderSize.height / max(srcH, 1))
  var transform = track.preferredTransform
  transform = transform.concatenating(CGAffineTransform(scaleX: scale, y: scale))
  let scaledW = srcW * scale
  let scaledH = srcH * scale
  transform = transform.concatenating(
    CGAffineTransform(translationX: (renderSize.width - scaledW) / 2, y: (renderSize.height - scaledH) / 2)
  )
  if rotationDegrees != 0 {
    let radians = CGFloat(rotationDegrees)
    transform = transform.concatenating(
      CGAffineTransform(translationX: renderSize.width / 2, y: renderSize.height / 2)
        .rotated(by: radians)
        .translatedBy(x: -renderSize.width / 2, y: -renderSize.height / 2)
    )
  }
  return transform
}

/// Crop and turn of one clip (Dart `ClipFrame`): clockwise quarter turns, then
/// a part of the turned picture, 0–1 from its top left corner.
struct ClipFrame {
  let turns: Int
  let crop: CGRect

  init?(_ raw: Any?) {
    guard let map = raw as? [String: Any],
          let turns = map["turns"] as? Int,
          let left = map["left"] as? Double,
          let top = map["top"] as? Double,
          let width = map["width"] as? Double,
          let height = map["height"] as? Double,
          width > 0, height > 0
    else { return nil }
    self.turns = turns
    crop = CGRect(x: left, y: top, width: width, height: height)
  }

  /// Size left of a picture of [size].
  func size(of size: CGSize) -> CGSize {
    let turned = turns % 2 == 1 ? CGSize(width: size.height, height: size.width) : size
    return CGSize(width: turned.width * crop.width, height: turned.height * crop.height)
  }

  /// [image] starts at zero and is upright; so is the result.
  func applied(to image: CIImage) -> CIImage {
    // Core Image counts upwards: clockwise is (x, y) → (y, -x).
    let turn: CGAffineTransform
    switch turns {
    case 1: turn = CGAffineTransform(a: 0, b: -1, c: 1, d: 0, tx: 0, ty: 0)
    case 2: turn = CGAffineTransform(a: -1, b: 0, c: 0, d: -1, tx: 0, ty: 0)
    case 3: turn = CGAffineTransform(a: 0, b: 1, c: -1, d: 0, tx: 0, ty: 0)
    default: turn = .identity
    }
    let turned = orient(image, turn)
    let e = turned.extent
    // Whole pixels: a half covered edge would show as a dark line.
    let left = (crop.minX * e.width).rounded()
    let right = (crop.maxX * e.width).rounded()
    let bottom = ((1 - crop.maxY) * e.height).rounded()
    let top = ((1 - crop.minY) * e.height).rounded()
    let part = CGRect(
      x: left, y: bottom, width: max(right - left, 1), height: max(top - bottom, 1)
    )
    return orient(turned.cropped(to: part), .identity)
  }
}

private struct ExportPlacement {
  let trackIndex: Int
  let start: CMTime
  let end: CMTime
  let transitionMs: Int
  let effect: String
  let motion: [ExportMotion]
  let kind: String
  let reverse: Bool
  let incomingScaleFrom: CGFloat
  let incomingScaleTo: CGFloat
  let wipeEdge: String
  /// Orientation of this segment's source track (identity for baked stills).
  let preferredTransform: CGAffineTransform
  let frame: ClipFrame?
}

/// Duration-preserving packing (all transitions): composition length = A+B.
/// Centered blend [C−⌊td/2⌋, C+⌈td/2⌉): both clips keep their normal speed.
/// A runs on past its out point and B starts before its in point, using the
/// trimmed-away part of the file; with none left the edge frame is held.
private func cmTimeMs(_ ms: Int) -> CMTime {
  CMTime(value: CMTimeValue(max(0, ms)), timescale: 1000)
}

/// before = floor(td/2) (pre-cut), after = td - before (post-cut).
private func transitionHalfMs(_ tdMs: Int) -> (before: Int, after: Int) {
  let before = max(0, tdMs) / 2
  return (before, max(0, tdMs) - before)
}

/// Source slice stretched into a held frame; shorter than one 60 fps frame.
private let transitionHoldSliceMs = 10

/// Timeline ms of a [wantMs] transition overhang that the file can fill with
/// [spareSrcMs] of picture beyond the cut. A rest under one frame is not
/// worth a hold: the whole overhang plays, a hair slower.
private func transitionHandleMs(wantMs: Int, spareSrcMs: Int, rate: Double) -> Int {
  let have = min(wantMs, Int(Double(max(0, spareSrcMs)) / rate))
  return wantMs - have <= transitionHoldSliceMs ? wantMs : have
}

/// What a video file must share with another for both to go on one
/// composition track: codec, size, orientation and colour. Nil when the file
/// has no single known format.
private func videoFormatKey(path: String) -> String? {
  let changed = (try? FileManager.default.attributesOfItem(atPath: path))?[.modificationDate] as? Date
  let cacheKey = "\(path)|\(changed?.timeIntervalSince1970 ?? 0)"
  videoFormatLock.lock()
  let cached = videoFormats[cacheKey]
  videoFormatLock.unlock()
  if let cached { return cached }
  guard let track = loadLocalAsset(path: path).tracks(withMediaType: .video).first,
        track.formatDescriptions.count == 1
  else { return nil }
  let format = track.formatDescriptions[0] as! CMFormatDescription
  let size = CMVideoFormatDescriptionGetDimensions(format)
  let extensions = CMFormatDescriptionGetExtensions(format) as? [String: Any] ?? [:]
  let atoms = extensions[kCMFormatDescriptionExtension_SampleDescriptionExtensionAtoms as String]
    as? [String: Any] ?? [:]
  let described = [
    kCMFormatDescriptionExtension_ColorPrimaries,
    kCMFormatDescriptionExtension_TransferFunction,
    kCMFormatDescriptionExtension_YCbCrMatrix,
    kCMFormatDescriptionExtension_FullRangeVideo,
    kCMFormatDescriptionExtension_Depth,
    "BitsPerComponent" as CFString,
    kCMFormatDescriptionExtension_PixelAspectRatio,
    kCMFormatDescriptionExtension_CleanAperture,
  ].map { extensions[$0 as String].map { "\($0)" } ?? "-" }
  let t = track.preferredTransform
  let key = (
    [
      "\(CMFormatDescriptionGetMediaSubType(format))",
      "\(size.width)x\(size.height)",
      "\(t.a),\(t.b),\(t.c),\(t.d)",
      atoms.keys.sorted().joined(separator: ","),
    ] + described
  ).joined(separator: "|")
  videoFormatLock.lock()
  videoFormats[cacheKey] = key
  videoFormatLock.unlock()
  return key
}

private let videoFormatLock = NSLock()
private var videoFormats: [String: String] = [:]

/// Which composition video track each segment goes on, and how many.
///
/// Every track needs a decoder, and the phone has only so many: one track per
/// piece (66), or per file (12 recordings in 4K), made the export fail with
/// -11819 / -16978. So pieces share a track when they do not overlap in time
/// (a transition overlaps two pieces) and come from the same file or, with
/// [shareFormats], from files of the same format. Mixing formats (video A +
/// photo still + video B) on a track throws "작업을 완료할 수 없습니다".
///
/// [spread]: another file of a format goes on a second track first, so that
/// playback can get it ready while the one before still plays.
func planExportVideoTracks(
  segments: [[String: Any]],
  fallbackSourcePath: String,
  shareFormats: Bool,
  spread: Bool = false
) -> (indices: [Int], count: Int) {
  var indices: [Int] = []
  indices.reserveCapacity(segments.count)
  // Per track: what may go on it, its last file and where that ends (ms).
  var tracks: [(key: String, path: String, endMs: Int)] = []
  var cursorMs = 0
  var prevOutTdMs = 0
  for segment in segments {
    let startMs = segment["startMs"] as? Int ?? 0
    let endMs = segment["endMs"] as? Int ?? startMs
    let segDurMs = max(0, segment["durationMs"] as? Int ?? max(0, endMs - startMs))
    let outTdMs = max(0, segment["transitionDurationMs"] as? Int ?? 0)
    let path = (segment["sourcePath"] as? String)?
      .trimmingCharacters(in: .whitespacesAndNewlines) ?? ""
    let resolvedPath = path.isEmpty ? fallbackSourcePath : path
    let isImage = (segment["kind"] as? String)?.lowercased() == "image"
    let key = shareFormats && !isImage
      ? videoFormatKey(path: resolvedPath) ?? resolvedPath
      : resolvedPath
    // Same span packTransitionPlacements gives the piece.
    let inHalf = transitionHalfMs(prevOutTdMs)
    let outHalf = transitionHalfMs(outTdMs)
    let spanStart = prevOutTdMs > 0 ? cursorMs - inHalf.before : cursorMs
    let spanEnd = outTdMs > 0
      ? cursorMs + segDurMs - outHalf.before + outTdMs
      : cursorMs + segDurMs
    let alike = tracks.indices.filter { tracks[$0].key == key }
    let free = alike.filter { tracks[$0].endMs <= spanStart }
    var chosen = free.first { tracks[$0].path == resolvedPath }
    if chosen == nil, !(spread && alike.count < 2) {
      chosen = free.min { tracks[$0].endMs < tracks[$1].endMs }
    }
    if let chosen {
      tracks[chosen].endMs = spanEnd
      tracks[chosen].path = resolvedPath
      indices.append(chosen)
    } else {
      tracks.append((key: key, path: resolvedPath, endMs: spanEnd))
      indices.append(tracks.count - 1)
    }
    cursorMs += segDurMs
    prevOutTdMs = outTdMs
  }
  return (indices, tracks.count)
}

/// Puts every clip on [composition]. Should clips of one format refuse to
/// share a track after all, each file gets its own.
private func packClips(
  composition: AVMutableComposition,
  segments: [[String: Any]],
  sourceVideo: AVAssetTrack,
  compAudio: AVMutableCompositionTrack?,
  fallbackSourcePath: String,
  shareFormats: Bool,
  spread: Bool = false
) throws -> (videoTracks: [AVMutableCompositionTrack], placements: [ExportPlacement]) {
  let plan = planExportVideoTracks(
    segments: segments,
    fallbackSourcePath: fallbackSourcePath,
    shareFormats: shareFormats,
    spread: spread
  )
  let videoTracks = makeCompositionVideoTracks(composition: composition, count: plan.count)
  do {
    let placements = try packTransitionPlacements(
      segments: segments,
      sourceVideo: sourceVideo,
      videoTracks: videoTracks,
      trackIndices: plan.indices,
      compAudio: compAudio,
      fallbackSourcePath: fallbackSourcePath
    )
    NSLog("NativeVideoEngine packed segments=%d videoTracks=%d", segments.count, plan.count)
    return (videoTracks, placements)
  } catch {
    guard shareFormats else { throw error }
    NSLog("NativeVideoEngine shared tracks refused: %@", describeExportError(error))
    videoTracks.forEach(composition.removeTrack)
    compAudio?.removeTimeRange(CMTimeRange(start: .zero, duration: .positiveInfinity))
    return try packClips(
      composition: composition,
      segments: segments,
      sourceVideo: sourceVideo,
      compAudio: compAudio,
      fallbackSourcePath: fallbackSourcePath,
      shareFormats: false
    )
  }
}

/// At least two tracks (transition blends); [count] from
/// [planExportVideoTracks].
private func makeCompositionVideoTracks(
  composition: AVMutableComposition,
  count: Int
) -> [AVMutableCompositionTrack] {
  let n = max(2, count)
  var tracks: [AVMutableCompositionTrack] = []
  tracks.reserveCapacity(n)
  for _ in 0..<n {
    tracks.append(
      composition.addMutableTrack(
        withMediaType: .video,
        preferredTrackID: kCMPersistentTrackID_Invalid
      )!
    )
  }
  return tracks
}

private func loadLocalAsset(path: String) -> AVURLAsset {
  let asset = AVURLAsset(url: URL(fileURLWithPath: path))
  let keys = ["tracks", "duration", "playable"]
  var status = asset.statusOfValue(forKey: "tracks", error: nil)
  if status != .loaded {
    let sem = DispatchSemaphore(value: 0)
    asset.loadValuesAsynchronously(forKeys: keys) { sem.signal() }
    _ = sem.wait(timeout: .now() + 5.0)
    status = asset.statusOfValue(forKey: "tracks", error: nil)
  }
  return asset
}

/// Removes the clip sound track when no clip put sound on it, and returns nil.
/// A track with no samples makes AVAssetExportSession fail at once
/// (AVErrorOperationNotSupportedForAsset -11838, underlying -16976).
private func dropIfSilent(
  _ track: AVMutableCompositionTrack?,
  from composition: AVMutableComposition
) -> AVMutableCompositionTrack? {
  guard let track else { return nil }
  if track.segments.contains(where: { !$0.isEmpty }) { return track }
  composition.removeTrack(track)
  return nil
}

private func packTransitionPlacements(
  segments: [[String: Any]],
  sourceVideo: AVAssetTrack,
  videoTracks: [AVMutableCompositionTrack],
  trackIndices: [Int],
  compAudio: AVMutableCompositionTrack?,
  fallbackSourcePath: String = ""
) throws -> [ExportPlacement] {
  var placements = [ExportPlacement]()
  var cursorMs = 0
  var prevOutTdMs = 0
  var assetCache: [String: AVURLAsset] = [:]

  func asset(for path: String) -> AVURLAsset {
    if let cached = assetCache[path] { return cached }
    let loaded = loadLocalAsset(path: path)
    assetCache[path] = loaded
    return loaded
  }

  for (index, segment) in segments.enumerated() {
    let startMs = segment["startMs"] as? Int ?? 0
    let endMs = segment["endMs"] as? Int ?? startMs
    let mediaDurMs = max(0, endMs - startMs)
    let mediaKind = (segment["kind"] as? String)?.lowercased() ?? "video"
    let isImage = mediaKind == "image"
    let declaredDur = segment["durationMs"] as? Int ?? mediaDurMs
    let segDurMs = max(0, declaredDur)
    // Clip speed: media ms per timeline ms (2 = twice as fast). Photos hold;
    // 1 ms apart is rounding, not a speed.
    let rate = isImage || segDurMs == 0 || mediaDurMs == 0 || abs(mediaDurMs - segDurMs) <= 1
      ? 1.0
      : Double(mediaDurMs) / Double(segDurMs)
    func mediaMs(_ timelineMs: Int) -> Int {
      rate == 1 ? timelineMs : Int((Double(timelineMs) * rate).rounded())
    }
    let path = (segment["sourcePath"] as? String)?.trimmingCharacters(in: .whitespacesAndNewlines)
    let resolvedPath = (path?.isEmpty == false ? path! : fallbackSourcePath)
    // Only files of one format share a track (see planExportVideoTracks).
    let trackIndex = min(
      index < trackIndices.count ? trackIndices[index] : index,
      videoTracks.count - 1
    )

    let segAsset = asset(for: resolvedPath)
    let segVideo: AVAssetTrack? = {
      if isImage {
        // Must keep the still AVURLAsset alive in assetCache — a track whose
        // asset was released makes insertTimeRange fail with
        // "작업을 완료할 수 없습니다" even for a valid source range.
        return ensureStillVideoTrack(
          imagePath: resolvedPath,
          holdMs: max(segDurMs, 1),
          assetCache: &assetCache
        )
      }
      return segAsset.tracks(withMediaType: .video).first ?? sourceVideo
    }()
    let segAudio = isImage ? nil : segAsset.tracks(withMediaType: .audio).first

    // Last segment may carry an outro into the black pad past picture EOF.
    let outTdMs = max(0, segment["transitionDurationMs"] as? Int ?? 0)
    let effect = (segment["transitionEffect"] as? String)?.lowercased() ?? "fade"
    let motion = exportMotionLayers(segment["transitionLayers"])
    let kind = (segment["transitionKind"] as? String)?.lowercased() ?? ""
    let reverse = segment["transitionReverse"] as? Bool ?? false
    let params = segment["transitionParams"] as? [String: Any]
    let scaleFrom = exportOptionalNumber(params?["incomingScaleFrom"]) ?? 0.84
    let scaleTo = exportOptionalNumber(params?["incomingScaleTo"]) ?? 1
    let wipeEdge = (params?["edge"] as? String)?.lowercased() ?? ""

    let inHalf = transitionHalfMs(prevOutTdMs)
    let outHalf = transitionHalfMs(outTdMs)
    guard let videoTrack = segVideo else {
      throw NSError(domain: "NativeVideoEngine", code: 32, userInfo: [
        NSLocalizedDescriptionKey: "No video track for segment \(index) (\(resolvedPath))",
      ])
    }
    let availableMs = trackDurationMs(videoTrack)
    // Clamp declared in/out to the real file so insertTimeRange cannot fail.
    let safeStartMs = isImage ? 0 : min(max(0, startMs), max(0, availableMs - 1))
    let safeEndMs = isImage
      ? availableMs
      : min(max(safeStartMs + 1, endMs), availableMs)

    // One run from this clip's first shown frame to its last: the clip itself
    // plus what shows past its cuts while a transition is on. The picture
    // keeps its normal speed there by running on into the trimmed-away part of
    // the file; where the file has nothing more, its edge frame is held (that
    // side of the blend is the fainter one, and the sound cuts there anyway).
    let leadMs = prevOutTdMs > 0 ? inHalf.before : 0
    let tailMs = outTdMs > 0 ? outHalf.after : 0
    let runAtMs = cursorMs - leadMs
    if isImage {
      let runMs = leadMs + segDurMs + tailMs
      try insertScaledClip(
        into: videoTracks[trackIndex],
        from: videoTrack,
        srcStartMs: 0,
        srcDurMs: min(availableMs, max(1, runMs)),
        atMs: runAtMs,
        compDurMs: runMs,
        availableMs: availableMs,
        stretchShortSource: true
      )
    } else {
      let head = transitionHandleMs(wantMs: leadMs, spareSrcMs: safeStartMs, rate: rate)
      let tail = transitionHandleMs(
        wantMs: tailMs,
        spareSrcMs: availableMs - safeEndMs,
        rate: rate
      )
      func hold(srcMs: Int, atMs: Int, durMs: Int) throws {
        try insertScaledClip(
          into: videoTracks[trackIndex],
          from: videoTrack,
          srcStartMs: srcMs,
          srcDurMs: transitionHoldSliceMs,
          atMs: atMs,
          compDurMs: durMs,
          availableMs: availableMs,
          stretchShortSource: false
        )
      }
      let srcFrom = max(0, safeStartMs - mediaMs(head))
      let srcTo = min(availableMs, safeEndMs + mediaMs(tail))
      try hold(srcMs: srcFrom, atMs: runAtMs, durMs: leadMs - head)
      try insertScaledClip(
        into: videoTracks[trackIndex],
        from: videoTrack,
        srcStartMs: srcFrom,
        srcDurMs: max(1, srcTo - srcFrom),
        atMs: cursorMs - head,
        compDurMs: head + segDurMs + tail,
        availableMs: availableMs,
        stretchShortSource: false
      )
      try hold(
        srcMs: srcTo - transitionHoldSliceMs,
        atMs: cursorMs + segDurMs + tail,
        durMs: tailMs - tail
      )
    }

    // Only the clip's own sound: a clip without any (moving background) is
    // silent, never the first video's sound again.
    if let compAudio, let audio = segAudio {
      let audioDur = max(0, safeEndMs - safeStartMs)
      if audioDur > 0 {
        let audioAvail = trackDurationMs(audio)
        let aStart = min(safeStartMs, max(0, audioAvail - 1))
        let aDur = min(audioDur, max(1, audioAvail - aStart))
        do {
          try compAudio.insertTimeRange(
            CMTimeRange(start: cmTimeMs(aStart), duration: cmTimeMs(aDur)),
            of: audio,
            at: cmTimeMs(cursorMs)
          )
          if rate != 1 {
            compAudio.scaleTimeRange(
              CMTimeRange(start: cmTimeMs(cursorMs), duration: cmTimeMs(aDur)),
              toDuration: cmTimeMs(max(1, Int((Double(aDur) / rate).rounded())))
            )
          }
        } catch {
          NSLog("NativeVideoEngine clip audio insert failed: %@", error.localizedDescription)
        }
      }
    }

    let mediaStartMs = prevOutTdMs > 0 ? cursorMs - inHalf.before : cursorMs
    let mediaEndMs = outTdMs > 0
      ? cursorMs + segDurMs - outHalf.before + outTdMs
      : cursorMs + segDurMs

    placements.append(
      ExportPlacement(
        trackIndex: trackIndex,
        start: cmTimeMs(mediaStartMs),
        end: cmTimeMs(mediaEndMs),
        transitionMs: outTdMs,
        effect: effect,
        motion: motion,
        kind: kind,
        reverse: reverse,
        incomingScaleFrom: scaleFrom,
        incomingScaleTo: scaleTo,
        wipeEdge: wipeEdge,
        // Stills bake upright; never inherit another clip's phone rotation.
        preferredTransform: isImage ? .identity : videoTrack.preferredTransform,
        frame: ClipFrame(segment["frame"])
      )
    )

    cursorMs += segDurMs
    prevOutTdMs = outTdMs
  }

  return placements
}

/// Insert [srcDurMs] from [sourceTrack], then scale to [compDurMs] when needed.
///
/// Still holds are often longer than the cached 1s `.hold.mp4` — never ask
/// AVFoundation for a source range past the track end (that throws
/// "작업을 완료할 수 없습니다" / prepare_failed). Pass [stretchShortSource]
/// only for image holds so real video keeps 1:1 timing (a 1s cap + stretch
/// made multi-source playback look frozen on the first frame).
private func insertScaledClip(
  into compositionTrack: AVMutableCompositionTrack,
  from sourceTrack: AVAssetTrack,
  srcStartMs: Int,
  srcDurMs: Int,
  atMs: Int,
  compDurMs: Int,
  availableMs: Int,
  stretchShortSource: Bool
) throws {
  if compDurMs <= 0 { return }

  let trackRange = sourceTrack.timeRange
  guard CMTimeCompare(trackRange.duration, .zero) > 0 else {
    throw NSError(domain: "NativeVideoEngine", code: 34, userInfo: [
      NSLocalizedDescriptionKey: "Source track has empty timeRange",
    ])
  }

  let oneFrame = CMTime(value: 1, timescale: 30)
  let srcRange: CMTimeRange
  if stretchShortSource {
    // Still bake is ≤1s; take a short slice then scale to the hold length.
    let maxSlice = CMTimeMultiply(oneFrame, multiplier: 30)
    var range = CMTimeRange(
      start: trackRange.start,
      duration: CMTimeMinimum(trackRange.duration, maxSlice)
    )
    if srcStartMs > 0 {
      let start = CMTimeAdd(trackRange.start, cmTimeMs(srcStartMs))
      let want = cmTimeMs(max(1, min(srcDurMs, 1000)))
      range = CMTimeRangeGetIntersection(
        CMTimeRange(start: start, duration: want),
        otherRange: trackRange
      )
    }
    if CMTimeCompare(range.duration, .zero) <= 0 {
      range = CMTimeRange(
        start: trackRange.start,
        duration: CMTimeMinimum(trackRange.duration, oneFrame)
      )
    }
    srcRange = range
  } else {
    // Real video: insert the requested media range 1:1 (no 1s cap).
    let clampedStart = min(max(0, srcStartMs), max(0, availableMs - 1))
    let clampedDur = min(
      max(1, srcDurMs),
      max(1, availableMs - clampedStart)
    )
    var range = CMTimeRangeGetIntersection(
      CMTimeRange(
        start: CMTimeAdd(trackRange.start, cmTimeMs(clampedStart)),
        duration: cmTimeMs(clampedDur)
      ),
      otherRange: trackRange
    )
    if CMTimeCompare(range.duration, .zero) <= 0 {
      range = CMTimeRange(
        start: trackRange.start,
        duration: CMTimeMinimum(trackRange.duration, oneFrame)
      )
    }
    srcRange = range
  }

  let targetDur = cmTimeMs(compDurMs)
  let desiredStart = cmTimeMs(atMs)

  // Empty-track + insert at t>0 fails on Simulator ("작업을 완료할 수 없습니다").
  // Insert at 0 → scale → push with empty time so the clip lands at atMs.
  if compositionTrack.segments.isEmpty {
    do {
      try compositionTrack.insertTimeRange(srcRange, of: sourceTrack, at: .zero)
    } catch {
      let trackDurMs = wholeMs(trackRange.duration) ?? 0
      throw NSError(domain: "NativeVideoEngine", code: 33, userInfo: [
        NSLocalizedDescriptionKey:
          "insertTimeRange(at:0) failed wantAt=\(atMs)ms trackDur=\(trackDurMs)ms "
          + "availArg=\(availableMs)ms: \(error.localizedDescription)",
      ])
    }
    if CMTimeCompare(srcRange.duration, targetDur) != 0 {
      compositionTrack.scaleTimeRange(
        CMTimeRange(start: .zero, duration: srcRange.duration),
        toDuration: targetDur
      )
    }
    if atMs > 0 {
      compositionTrack.insertEmptyTimeRange(
        CMTimeRange(start: .zero, duration: desiredStart)
      )
    }
    return
  }

  // A shared track: a later piece starts after a gap
  // (another track played meanwhile). Insert time past the end must not
  // slide; fill the gap with an empty edit first.
  let trackEnd = compositionTrack.timeRange.end
  if CMTimeCompare(desiredStart, trackEnd) > 0 {
    compositionTrack.insertEmptyTimeRange(
      CMTimeRange(start: trackEnd, duration: CMTimeSubtract(desiredStart, trackEnd))
    )
  } else if CMTimeCompare(desiredStart, trackEnd) < 0,
            CMTimeCompare(CMTimeSubtract(trackEnd, desiredStart), CMTime(value: 1, timescale: 30)) < 0 {
    // Scaling rounded the last piece a hair long: inserting inside it would
    // push its tail after this piece.
    compositionTrack.removeTimeRange(CMTimeRange(start: desiredStart, end: trackEnd))
  }
  do {
    try compositionTrack.insertTimeRange(srcRange, of: sourceTrack, at: desiredStart)
  } catch {
    let trackDurMs = wholeMs(trackRange.duration) ?? 0
    throw NSError(domain: "NativeVideoEngine", code: 33, userInfo: [
      NSLocalizedDescriptionKey:
        "insertTimeRange failed at=\(atMs)ms trackDur=\(trackDurMs)ms "
        + "availArg=\(availableMs)ms: \(error.localizedDescription)",
    ])
  }
  if CMTimeCompare(srcRange.duration, targetDur) != 0 {
    compositionTrack.scaleTimeRange(
      CMTimeRange(start: desiredStart, duration: srcRange.duration),
      toDuration: targetDur
    )
  }
}

/// [time] in whole ms; nil when it has none (invalid, indefinite: a player
/// whose item failed, a file with no known length). `Int(_:)` on those ends
/// the app.
func wholeMs(_ time: CMTime) -> Int? {
  let seconds = CMTimeGetSeconds(time)
  guard seconds.isFinite else { return nil }
  return Int((seconds * 1000).rounded())
}

/// Track length in whole ms, rounded **down** so clamped clip ranges never
/// reach past the last real sample (29.2067s must be 29206, not 29207).
private func trackDurationMs(_ track: AVAssetTrack) -> Int {
  let seconds = CMTimeGetSeconds(track.timeRange.duration)
  if seconds.isFinite && seconds > 0 {
    return max(1, Int((seconds * 1000).rounded(.down)))
  }
  let assetSeconds = CMTimeGetSeconds(track.asset?.duration ?? .zero)
  if assetSeconds.isFinite && assetSeconds > 0 {
    return max(1, Int((assetSeconds * 1000).rounded(.down)))
  }
  return 1000
}

/// Black padding is only for real extra length (music / text past the
/// picture), i.e. more than one frame; smaller gaps are rounding noise.
func needsBlackPadding(requested: CMTime, videoEnd: CMTime) -> Bool {
  let oneFrame = CMTime(value: 1, timescale: 30)
  return CMTimeCompare(requested, CMTimeAdd(videoEnd, oneFrame)) > 0
}

/// Small black PNG used to fill the export past picture EOF.
private func blackStillImagePath() -> String? {
  let path = (NSTemporaryDirectory() as NSString)
    .appendingPathComponent("aveditor_black_pad.png")
  if FileManager.default.fileExists(atPath: path) { return path }
  guard let data = engineBlackPNG(side: 64) else { return nil }
  return FileManager.default.createFile(atPath: path, contents: data) ? path : nil
}

/// Clip volume / fades and music volume / fades, the same envelope the
/// preview plays (AudioEnvelope.volumeAt in Dart). Without this the export
/// ignored muted clips and music fades.
private func buildExportAudioMix(
  segments: [[String: Any]],
  clipAudio: AVMutableCompositionTrack?,
  music: [(track: AVMutableCompositionTrack, clip: [String: Any])]
) -> AVAudioMix? {
  var inputs = [AVMutableAudioMixInputParameters]()
  if let clipAudio {
    let params = AVMutableAudioMixInputParameters(track: clipAudio)
    var cursorMs = 0
    for segment in segments {
      let durationMs = max(0, segment["durationMs"] as? Int ?? 0)
      applyAudioEnvelope(
        params,
        startMs: cursorMs,
        durationMs: durationMs,
        volume: exportOptionalNumber(segment["volume"]) ?? 1,
        fadeInMs: segment["fadeInMs"] as? Int ?? 0,
        fadeOutMs: segment["fadeOutMs"] as? Int ?? 0
      )
      cursorMs += durationMs
    }
    inputs.append(params)
  }
  for entry in music {
    let params = AVMutableAudioMixInputParameters(track: entry.track)
    applyAudioEnvelope(
      params,
      startMs: entry.clip["timelineStartMs"] as? Int ?? 0,
      durationMs: entry.clip["durationMs"] as? Int ?? 0,
      volume: exportOptionalNumber(entry.clip["volume"]) ?? 1,
      fadeInMs: entry.clip["fadeInMs"] as? Int ?? 0,
      fadeOutMs: entry.clip["fadeOutMs"] as? Int ?? 0,
      ducking: (entry.clip["ducking"] as? [[String: Any]] ?? []).compactMap { point in
        guard let ms = point["ms"] as? Int,
              let gain = exportOptionalNumber(point["gain"])
        else { return nil }
        return (ms: ms, gain: Float(gain))
      }
    )
    inputs.append(params)
  }
  guard !inputs.isEmpty else { return nil }
  let mix = AVMutableAudioMix()
  mix.inputParameters = inputs
  return mix
}

/// Cubic ease-out fades (AudioEnvelope.fadeGain) as short linear ramps, times
/// [ducking]: corners of the "lower while speaking" curve on the timeline
/// (VoiceDucking.points in Dart).
private func applyAudioEnvelope(
  _ params: AVMutableAudioMixInputParameters,
  startMs: Int,
  durationMs: Int,
  volume: CGFloat,
  fadeInMs: Int,
  fadeOutMs: Int,
  ducking: [(ms: Int, gain: Float)] = []
) {
  guard durationMs > 0 else { return }
  let level = Float(min(max(volume, 0), 1))
  let endMs = startMs + durationMs
  var fadeIn = max(0, min(fadeInMs, durationMs))
  var fadeOut = max(0, min(fadeOutMs, durationMs))
  if fadeIn + fadeOut > durationMs {
    let scale = Double(durationMs) / Double(fadeIn + fadeOut)
    fadeIn = Int(Double(fadeIn) * scale)
    fadeOut = durationMs - fadeIn
  }

  func eased(_ part: Int, of whole: Int) -> Float {
    guard whole > 0 else { return 1 }
    let u = 1 - min(max(Double(part) / Double(whole), 0), 1)
    return Float(1 - u * u * u)
  }
  func duckingGain(_ ms: Int) -> Float {
    guard let next = ducking.firstIndex(where: { $0.ms >= ms }) else { return 1 }
    guard next > 0 else { return ducking[0].ms == ms ? ducking[0].gain : 1 }
    let a = ducking[next - 1]
    let b = ducking[next]
    return a.gain + (b.gain - a.gain) * Float(ms - a.ms) / Float(max(b.ms - a.ms, 1))
  }
  func gain(_ ms: Int) -> Float {
    level
      * min(eased(ms - startMs, of: fadeIn), eased(endMs - ms, of: fadeOut))
      * duckingGain(ms)
  }

  let steps = 8
  var corners: Set<Int> = [startMs, endMs]
  for k in 0...steps {
    corners.insert(startMs + fadeIn * k / steps)
    corners.insert(endMs - fadeOut + fadeOut * k / steps)
  }
  for point in ducking where point.ms > startMs && point.ms < endMs {
    corners.insert(point.ms)
  }
  let times = corners.sorted()
  params.setVolume(gain(startMs), at: cmTimeMs(startMs))
  for (from, to) in zip(times, times.dropFirst()) {
    let a = gain(from)
    let b = gain(to)
    // Level stretches keep the volume the last ramp ended on.
    if a == b { continue }
    params.setVolumeRamp(
      fromStartVolume: a,
      toEndVolume: b,
      timeRange: CMTimeRange(start: cmTimeMs(from), duration: cmTimeMs(to - from))
    )
  }
}

/// Returns a video track for a still image (cached H.264 beside the image).
///
/// [assetCache] retains the still's AVURLAsset for the whole pack — tracks
/// become unusable for insertTimeRange once their asset is released.
private func ensureStillVideoTrack(
  imagePath: String,
  holdMs: Int,
  assetCache: inout [String: AVURLAsset]
) -> AVAssetTrack? {
  let hold = max(holdMs, 1)
  // Cap cache variants; long holds still scale from a short still.
  // ".v4" applies EXIF/imageOrientation when baking (v3 drew raw cgImage).
  let bakeMs = min(hold, 1000)
  let cachePath = imagePath + ".\(bakeMs).hold.v4.mp4"
  if !FileManager.default.fileExists(atPath: cachePath) {
    guard writeStillVideo(imagePath: imagePath, outputPath: cachePath, durationMs: bakeMs) else {
      NSLog("NativeVideoEngine still bake failed path=%@", imagePath)
      return nil
    }
  }
  if let cached = assetCache[cachePath] {
    return cached.tracks(withMediaType: .video).first
  }
  let asset = loadLocalAsset(path: cachePath)
  assetCache[cachePath] = asset
  return asset.tracks(withMediaType: .video).first
}

private func writeStillVideo(imagePath: String, outputPath: String, durationMs: Int) -> Bool {
  // Upright pixels: EXIF orientation applied, so portrait photos bake
  // upright instead of sideways / upside-down.
  guard let cgImage = engineOrientedImage(path: imagePath) else { return false }
  // Cap still bake size — full camera photos are huge and slow to encode,
  // and odd sizes break H.264. Preview/export scale to canvas anyway.
  let maxEdge = 1280
  var width = cgImage.width
  var height = cgImage.height
  let longest = max(width, height)
  if longest > maxEdge {
    let scale = CGFloat(maxEdge) / CGFloat(longest)
    width = Int((CGFloat(width) * scale).rounded())
    height = Int((CGFloat(height) * scale).rounded())
  }
  width -= width % 2
  height -= height % 2
  guard width > 0, height > 0 else { return false }
  let url = URL(fileURLWithPath: outputPath)
  try? FileManager.default.removeItem(at: url)
  guard let writer = try? AVAssetWriter(outputURL: url, fileType: .mp4) else { return false }
  // Without a profile/bitrate, Simulator stills look "playable" but
  // insertTimeRange into AVMutableComposition fails with
  // "작업을 완료할 수 없습니다".
  let settings: [String: Any] = [
    AVVideoCodecKey: AVVideoCodecType.h264,
    AVVideoWidthKey: width,
    AVVideoHeightKey: height,
    AVVideoCompressionPropertiesKey: [
      AVVideoAverageBitRateKey: max(400_000, width * height * 2),
      AVVideoProfileLevelKey: AVVideoProfileLevelH264BaselineAutoLevel,
    ],
  ]
  let input = AVAssetWriterInput(mediaType: .video, outputSettings: settings)
  input.expectsMediaDataInRealTime = false
  let adaptor = AVAssetWriterInputPixelBufferAdaptor(
    assetWriterInput: input,
    sourcePixelBufferAttributes: [
      // BGRA is the format AVAssetWriter H.264 expects most reliably.
      kCVPixelBufferPixelFormatTypeKey as String: Int(kCVPixelFormatType_32BGRA),
      kCVPixelBufferWidthKey as String: width,
      kCVPixelBufferHeightKey as String: height,
    ]
  )
  guard writer.canAdd(input) else { return false }
  writer.add(input)
  guard writer.startWriting() else {
    NSLog("NativeVideoEngine still writer start failed: %@", writer.error?.localizedDescription ?? "?")
    return false
  }
  writer.startSession(atSourceTime: .zero)
  // Pixel buffer pool can be nil briefly after startWriting.
  var poolTries = 0
  while adaptor.pixelBufferPool == nil && poolTries < 50 {
    usleep(10_000)
    poolTries += 1
  }
  guard let pool = adaptor.pixelBufferPool else { return false }
  var buffer: CVPixelBuffer?
  CVPixelBufferPoolCreatePixelBuffer(nil, pool, &buffer)
  guard let pixelBuffer = buffer else { return false }
  CVPixelBufferLockBaseAddress(pixelBuffer, [])
  if let ctx = CGContext(
    data: CVPixelBufferGetBaseAddress(pixelBuffer),
    width: width,
    height: height,
    bitsPerComponent: 8,
    bytesPerRow: CVPixelBufferGetBytesPerRow(pixelBuffer),
    space: CGColorSpaceCreateDeviceRGB(),
    bitmapInfo: CGImageAlphaInfo.premultipliedFirst.rawValue
      | CGBitmapInfo.byteOrder32Little.rawValue
  ) {
    ctx.interpolationQuality = .medium
    ctx.draw(cgImage, in: CGRect(x: 0, y: 0, width: width, height: height))
  }
  CVPixelBufferUnlockBaseAddress(pixelBuffer, [])
  let frameDuration = CMTime(value: 1, timescale: 30)
  var frameTime = CMTime.zero
  // Write one extra frame past the requested end so the track duration is
  // never shorter than durationMs (frame-aligned writers often undershoot).
  let end = CMTimeAdd(
    CMTime(value: CMTimeValue(max(1, durationMs)), timescale: 1000),
    frameDuration
  )
  while frameTime < end {
    while !input.isReadyForMoreMediaData { usleep(5_000) }
    if !adaptor.append(pixelBuffer, withPresentationTime: frameTime) {
      NSLog("NativeVideoEngine still append failed: %@", writer.error?.localizedDescription ?? "?")
      return false
    }
    frameTime = CMTimeAdd(frameTime, frameDuration)
  }
  input.markAsFinished()
  let done = DispatchSemaphore(value: 0)
  writer.finishWriting { done.signal() }
  done.wait()
  if writer.status != .completed {
    NSLog("NativeVideoEngine still finish failed: %@", writer.error?.localizedDescription ?? "?")
    return false
  }
  return true
}

struct ExportMotion {
  let property: String
  let from: CGFloat
  let to: CGFloat
  let easing: String
  let target: String
  let start: CGFloat
  let end: CGFloat
  let mode: String
  /// 0 = whole frame. Otherwise this layer is sampled per cell.
  let columns: Int
  let rows: Int
  let gap: CGFloat
  let stagger: CGFloat
  /// Ripple bend strength (catalog intensity, default 0.7).
  var amount: CGFloat = 0.7
}

func exportMotionLayers(_ raw: Any?) -> [ExportMotion] {
  guard let list = raw as? [Any] else { return [] }
  return list.compactMap { item in
    guard let map = item as? [String: Any],
          let property = map["property"] as? String
    else { return nil }
    let start = map["start"] == nil ? 0 : exportNumber(map["start"])
    let end = map["end"] == nil ? 1 : exportNumber(map["end"])
    var columns = 0
    var rows = 0
    var gap: CGFloat = 0
    var stagger: CGFloat = 0
    if let grid = map["grid"] as? [String: Any] {
      columns = gridAxisCount(grid["columns"], fallback: 4)
      rows = gridAxisCount(grid["rows"], fallback: 4)
      gap = min(0.4, max(0, exportOptionalNumber(grid["gap"]) ?? 0))
      stagger = min(0.95, max(0, exportOptionalNumber(grid["stagger"]) ?? 0))
    }
    return ExportMotion(
      property: property,
      from: exportNumber(map["from"]),
      to: exportNumber(map["to"]),
      easing: (map["easing"] as? String) ?? "linear",
      target: (map["target"] as? String) ?? "A",
      start: start,
      end: max(start, end),
      mode: (map["mode"] as? String)?.lowercased() ?? "",
      columns: columns,
      rows: rows,
      gap: gap,
      stagger: stagger,
      amount: exportOptionalNumber(map["amount"]) ?? 0.7
    )
  }
}

private func exportNumber(_ value: Any?) -> CGFloat {
  if let number = value as? NSNumber { return CGFloat(number.doubleValue) }
  return 0
}

func gridAxisCount(_ value: Any?, fallback: Int) -> Int {
  guard let number = exportOptionalNumber(value) else { return fallback }
  return min(8, max(1, Int(number.rounded())))
}

func exportOptionalNumber(_ value: Any?) -> CGFloat? {
  guard let number = value as? NSNumber else { return nil }
  return CGFloat(number.doubleValue)
}

private enum ExportOverlayStore {
  private static let lock = NSLock()
  private static var overlays: [[String: Any]] = []

  static func set(_ value: [[String: Any]]) {
    lock.lock()
    overlays = value
    lock.unlock()
  }

  static func current() -> [[String: Any]] {
    lock.lock()
    defer { lock.unlock() }
    return overlays
  }

  static func clear() {
    set([])
  }
}

private func exportEase(_ t: CGFloat, _ name: String) -> CGFloat {
  let u = min(1, max(0, t))
  switch name {
  case "easeOut":
    return 1 - pow(1 - u, 3)
  case "easeIn":
    return pow(u, 3)
  case "easeInOut":
    return u < 0.5 ? 4 * u * u * u : 1 - pow(-2 * u + 2, 3) / 2
  default:
    return u
  }
}

private func exportMotionValue(
  _ layers: [ExportMotion],
  property: String,
  target: String,
  t: CGFloat,
  identity: CGFloat
) -> CGFloat {
  guard let layer = layers.first(where: {
    $0.property == property && ($0.target == target || $0.target == "both")
  }) else {
    return identity
  }
  let u = exportEase(t, layer.easing)
  return layer.from + (layer.to - layer.from) * u
}

/// Keyframed scale/rotation so spin is not flattened into a crossfade.
/// Returns false when the catalog has no spatial motion.
private func exportMotionSteps(
  motion: [ExportMotion],
  fromTrack: AVAssetTrack,
  toTrack: AVAssetTrack,
  timeRange: CMTimeRange,
  baseTransform: CGAffineTransform,
  renderSize: CGSize,
  into instructions: inout [AVMutableVideoCompositionInstruction]
) -> Bool {
  let spatial = motion.contains { $0.property == "scale" || $0.property == "rotation" }
  if !spatial || CMTimeCompare(timeRange.duration, .zero) <= 0 { return false }

  // Last A/B target in authored layers is on top (matches preview / dashboard).
  let outgoingOnTop = exportAOnTop(motion)
  let steps = 24

  for step in 0..<steps {
    let start = CMTimeAdd(
      timeRange.start,
      CMTimeMultiplyByRatio(timeRange.duration, multiplier: Int32(step), divisor: Int32(steps))
    )
    let end = CMTimeAdd(
      timeRange.start,
      CMTimeMultiplyByRatio(timeRange.duration, multiplier: Int32(step + 1), divisor: Int32(steps))
    )
    if CMTimeCompare(end, start) <= 0 { continue }
    let progress = CGFloat(step) / CGFloat(steps - 1)
    let outgoing = exportCenteredPose(
      baseTransform,
      scale: exportMotionValue(motion, property: "scale", target: "A", t: progress, identity: 1),
      turns: exportMotionValue(motion, property: "rotation", target: "A", t: progress, identity: 0),
      size: renderSize
    )
    let incoming = exportCenteredPose(
      baseTransform,
      scale: exportMotionValue(motion, property: "scale", target: "B", t: progress, identity: 1),
      turns: exportMotionValue(motion, property: "rotation", target: "B", t: progress, identity: 0),
      size: renderSize
    )
    let from = AVMutableVideoCompositionLayerInstruction(assetTrack: fromTrack)
    let to = AVMutableVideoCompositionLayerInstruction(assetTrack: toTrack)
    from.setTransform(outgoing, at: start)
    to.setTransform(incoming, at: start)
    from.setOpacity(1, at: start)
    to.setOpacity(1, at: start)
    let instr = AVMutableVideoCompositionInstruction()
    instr.timeRange = CMTimeRange(start: start, end: end)
    instr.layerInstructions = outgoingOnTop ? [from, to] : [to, from]
    instructions.append(instr)
  }
  NSLog("NativeVideoEngine motion steps=%d outgoingOnTop=%@", steps, outgoingOnTop ? "yes" : "no")
  return true
}

private func exportCenteredPose(
  _ base: CGAffineTransform,
  scale: CGFloat,
  turns: CGFloat,
  size: CGSize
) -> CGAffineTransform {
  let cx = size.width / 2
  let cy = size.height / 2
  return base
    .concatenating(CGAffineTransform(translationX: -cx, y: -cy))
    .concatenating(CGAffineTransform(scaleX: scale, y: scale))
    .concatenating(CGAffineTransform(rotationAngle: turns * 2 * .pi))
    .concatenating(CGAffineTransform(translationX: cx, y: cy))
}

private func exportTransitionLayers(
  effect: String,
  fromTrack: AVAssetTrack,
  toTrack: AVAssetTrack,
  timeRange: CMTimeRange,
  baseTransform: CGAffineTransform,
  renderSize: CGSize
) -> [AVVideoCompositionLayerInstruction] {
  let from = AVMutableVideoCompositionLayerInstruction(assetTrack: fromTrack)
  let to = AVMutableVideoCompositionLayerInstruction(assetTrack: toTrack)
  from.setTransform(baseTransform, at: timeRange.start)
  to.setTransform(baseTransform, at: timeRange.start)

  let w = renderSize.width
  let h = renderSize.height
  let name = effect.lowercased()

  func translated(_ tx: CGFloat, _ ty: CGFloat) -> CGAffineTransform {
    baseTransform.concatenating(CGAffineTransform(translationX: tx, y: ty))
  }

  switch name {
  case "slideleft", "pushleft":
    from.setTransformRamp(fromStart: baseTransform, toEnd: translated(-w, 0), timeRange: timeRange)
    to.setTransformRamp(fromStart: translated(w, 0), toEnd: baseTransform, timeRange: timeRange)
    from.setOpacity(1, at: timeRange.start)
    to.setOpacity(1, at: timeRange.start)
    return [to, from]

  case "slideright", "pushright":
    from.setTransformRamp(fromStart: baseTransform, toEnd: translated(w, 0), timeRange: timeRange)
    to.setTransformRamp(fromStart: translated(-w, 0), toEnd: baseTransform, timeRange: timeRange)
    from.setOpacity(1, at: timeRange.start)
    to.setOpacity(1, at: timeRange.start)
    return [to, from]

  case "slideup", "pushup":
    from.setTransformRamp(fromStart: baseTransform, toEnd: translated(0, h), timeRange: timeRange)
    to.setTransformRamp(fromStart: translated(0, -h), toEnd: baseTransform, timeRange: timeRange)
    from.setOpacity(1, at: timeRange.start)
    to.setOpacity(1, at: timeRange.start)
    return [to, from]

  case "slidedown", "pushdown":
    from.setTransformRamp(fromStart: baseTransform, toEnd: translated(0, -h), timeRange: timeRange)
    to.setTransformRamp(fromStart: translated(0, h), toEnd: baseTransform, timeRange: timeRange)
    from.setOpacity(1, at: timeRange.start)
    to.setOpacity(1, at: timeRange.start)
    return [to, from]

  case "coverleft":
    from.setOpacity(1, at: timeRange.start)
    to.setTransformRamp(fromStart: translated(w, 0), toEnd: baseTransform, timeRange: timeRange)
    to.setOpacity(1, at: timeRange.start)
    return [to, from]

  case "coverright":
    from.setOpacity(1, at: timeRange.start)
    to.setTransformRamp(fromStart: translated(-w, 0), toEnd: baseTransform, timeRange: timeRange)
    to.setOpacity(1, at: timeRange.start)
    return [to, from]

  case "coverup":
    from.setOpacity(1, at: timeRange.start)
    to.setTransformRamp(fromStart: translated(0, -h), toEnd: baseTransform, timeRange: timeRange)
    to.setOpacity(1, at: timeRange.start)
    return [to, from]

  case "coverdown":
    from.setOpacity(1, at: timeRange.start)
    to.setTransformRamp(fromStart: translated(0, h), toEnd: baseTransform, timeRange: timeRange)
    to.setOpacity(1, at: timeRange.start)
    return [to, from]

  default:
    // dissolve / fade / wipe / circle / doorway bridges → opacity crossfade.
    from.setOpacityRamp(fromStartOpacity: 1, toEndOpacity: 0, timeRange: timeRange)
    to.setOpacityRamp(fromStartOpacity: 0, toEndOpacity: 1, timeRange: timeRange)
    return [to, from]
  }
}

private func buildCustomExportInstructions(
  placements: [ExportPlacement],
  videoTracks: [AVMutableCompositionTrack],
  globalTransform: CGAffineTransform
) -> [AVVideoCompositionInstructionProtocol] {
  var instructions: [ExportCompositionInstruction] = []
  func oriented(_ placement: ExportPlacement) -> CGAffineTransform {
    placement.preferredTransform.concatenating(globalTransform)
  }
  for (index, placement) in placements.enumerated() {
    let tdMs = max(0, placement.transitionMs)
    let td = cmTimeMs(tdMs)
    // Last segment may outro into black pad (no next placement).
    let hasTransition = tdMs > 0
    let endCut = hasTransition && index >= placements.count - 1
    // Placement includes ±td/2 handles; solo excludes the full centered blend.
    let incomingMs = index > 0 ? placements[index - 1].transitionMs : 0
    let soloStart = CMTimeAdd(placement.start, cmTimeMs(incomingMs))
    let soloEnd = hasTransition
      ? CMTimeSubtract(placement.end, td)
      : placement.end
    let outTx = oriented(placement)
    if CMTimeCompare(soloEnd, soloStart) > 0 {
      instructions.append(
        ExportCompositionInstruction(
          timeRange: CMTimeRange(
            start: soloStart,
            duration: CMTimeSubtract(soloEnd, soloStart)
          ),
          outgoingTrackID: videoTracks[placement.trackIndex].trackID,
          incomingTrackID: kCMPersistentTrackID_Invalid,
          effect: "",
          kind: "",
          reverse: false,
          layers: [],
          preferredTransform: outTx,
          incomingPreferredTransform: outTx,
          incomingScaleFrom: 0.84,
          incomingScaleTo: 1,
          outgoingFrame: placement.frame
        )
      )
    }
    if hasTransition {
      NSLog(
        "NativeVideoEngine export transition effect=%@ kind=%@ layers=%d reverse=%@ endCut=%@",
        placement.effect,
        placement.kind,
        placement.motion.count,
        placement.reverse ? "yes" : "no",
        endCut ? "yes" : "no"
      )
      if endCut {
        // Incoming = black pad (no track). Renderer composes against CI black.
        instructions.append(
          ExportCompositionInstruction(
            timeRange: CMTimeRange(start: soloEnd, duration: td),
            outgoingTrackID: videoTracks[placement.trackIndex].trackID,
            incomingTrackID: kCMPersistentTrackID_Invalid,
            effect: placement.effect,
            kind: placement.kind,
            reverse: placement.reverse,
            layers: placement.motion,
            preferredTransform: outTx,
            incomingPreferredTransform: .identity,
            incomingScaleFrom: placement.incomingScaleFrom,
            incomingScaleTo: placement.incomingScaleTo,
            wipeEdge: placement.wipeEdge,
            outgoingFrame: placement.frame
          )
        )
      } else {
        let next = placements[index + 1]
        instructions.append(
          ExportCompositionInstruction(
            timeRange: CMTimeRange(start: soloEnd, duration: td),
            outgoingTrackID: videoTracks[placement.trackIndex].trackID,
            incomingTrackID: videoTracks[next.trackIndex].trackID,
            effect: placement.effect,
            kind: placement.kind,
            reverse: placement.reverse,
            layers: placement.motion,
            preferredTransform: outTx,
            incomingPreferredTransform: oriented(next),
            incomingScaleFrom: placement.incomingScaleFrom,
            incomingScaleTo: placement.incomingScaleTo,
            wipeEdge: placement.wipeEdge,
            outgoingFrame: placement.frame,
            incomingFrame: next.frame
          )
        )
      }
    }
  }
  return instructions
}

struct TimelinePreview {
  let item: AVPlayerItem
  let width: Int
  let height: Int
  /// Width / height of the canvas clip itself, also when the user chose
  /// another ratio for the frame.
  let sourceAspect: Double
}

func makeTimelinePreviewItem(args: [String: Any]) throws -> TimelinePreview {
  guard let sourcePath = args["sourcePath"] as? String,
        let segments = args["segments"] as? [[String: Any]],
        !segments.isEmpty
  else {
    throw NSError(domain: "NativeVideoEngine", code: 30, userInfo: [
      NSLocalizedDescriptionKey: "Missing timeline",
    ])
  }
  // Prefer a real video asset for canvas size; images use a cached still track.
  var probePath = sourcePath
  for segment in segments {
    let kind = (segment["kind"] as? String)?.lowercased() ?? "video"
    if kind == "image" { continue }
    if let path = segment["sourcePath"] as? String, !path.isEmpty {
      probePath = path
      break
    }
  }
  // Retained for the whole build — AVAssetTracks are unusable after their
  // owning AVURLAsset is released.
  var retainedAssets: [String: AVURLAsset] = [:]
  let source = loadLocalAsset(path: probePath)
  retainedAssets[probePath] = source
  var sourceVideo = source.tracks(withMediaType: .video).first
  if sourceVideo == nil {
    // Image-only timeline: synthesize a still video for sizing/fallback.
    if let first = segments.first,
       let path = (first["sourcePath"] as? String) ?? Optional(sourcePath),
       let hold = first["durationMs"] as? Int {
      sourceVideo = ensureStillVideoTrack(
        imagePath: path,
        holdMs: max(hold, 1),
        assetCache: &retainedAssets
      )
    }
  }
  guard let sourceVideo else {
    throw NSError(domain: "NativeVideoEngine", code: 31, userInfo: [
      NSLocalizedDescriptionKey: "No video track",
    ])
  }
  let composition = AVMutableComposition()
  let clipAudio = composition.addMutableTrack(
    withMediaType: .audio,
    preferredTrackID: kCMPersistentTrackID_Invalid
  )

  // Duration-preserving composition: total = A+B (hard-cut length).
  // Centered blend uses ±td/2 handles so solo→blend→solo never rewinds.
  let (videoTracks, placements) = try packClips(
    composition: composition,
    segments: segments,
    sourceVideo: sourceVideo,
    compAudio: clipAudio,
    fallbackSourcePath: sourcePath,
    shareFormats: true,
    spread: true
  )
  _ = dropIfSilent(clipAudio, from: composition)

  // Canvas follows the clip Dart pinned at load (`canvasSource`), else the
  // first clip — never list position after a reorder. Other clips are fitted
  // (letterboxed) into it by the compositor.
  var canvasVideo = sourceVideo
  let canvasSegment = segments.first { ($0["canvasSource"] as? Bool) == true } ?? segments.first
  if let canvasSegment,
     let canvasPath = canvasSegment["sourcePath"] as? String, !canvasPath.isEmpty {
    if (canvasSegment["kind"] as? String)?.lowercased() == "image" {
      if let still = ensureStillVideoTrack(
        imagePath: canvasPath,
        holdMs: max((canvasSegment["durationMs"] as? Int) ?? 1000, 1),
        assetCache: &retainedAssets
      ) {
        canvasVideo = still
      }
    } else {
      let canvasAsset = retainedAssets[canvasPath] ?? loadLocalAsset(path: canvasPath)
      retainedAssets[canvasPath] = canvasAsset
      if let track = canvasAsset.tracks(withMediaType: .video).first {
        canvasVideo = track
      }
    }
  }
  let natural = canvasVideo.naturalSize.applying(canvasVideo.preferredTransform)
  let upright = CGSize(width: abs(natural.width), height: abs(natural.height))
  let oriented = ClipFrame(canvasSegment?["canvasFrame"])?.size(of: upright) ?? upright
  // The chosen ratio around the canvas clip: each clip is then fitted into the
  // real frame, as in the export, not into the shape of the first one.
  let sourceAspect = oriented.width / max(oriented.height, 1)
  var frame = oriented
  if let chosen = canvasSegment?["canvasAspect"] as? Double, chosen > 0 {
    if chosen < sourceAspect {
      frame.height = oriented.width / chosen
    } else {
      frame.width = oriented.height * chosen
    }
  }
  let fit = min(1.0, 720.0 / max(frame.width, 1))
  let renderSize = CGSize(
    width: max(2, floor(frame.width * fit / 2) * 2),
    height: max(2, floor(frame.height * fit / 2) * 2)
  )
  // Per-clip preferredTransform lives on each placement. Using the probe
  // video's transform for every instruction flipped stills (photo upside-down).
  let videoComp = AVMutableVideoComposition()
  videoComp.renderSize = renderSize
  videoComp.frameDuration = CMTime(value: 1, timescale: 30)
  videoComp.customVideoCompositorClass = ExportFrameCompositor.self
  var instructions = buildCustomExportInstructions(
    placements: placements,
    videoTracks: videoTracks,
    globalTransform: .identity
  )
  // Music/text past picture: pad black frames so preview length matches export.
  let videoEnd = placements.last?.end ?? composition.duration
  let requestedMs = args["durationMs"] as? Int ?? 0
  let requested = requestedMs > 0
    ? CMTime(value: CMTimeValue(requestedMs), timescale: 1000)
    : videoEnd
  if needsBlackPadding(requested: requested, videoEnd: videoEnd) {
    let pad = CMTimeSubtract(requested, videoEnd)
    let trackIndex = placements.last?.trackIndex ?? 0
    if trackIndex >= 0, trackIndex < videoTracks.count {
      videoTracks[trackIndex].insertEmptyTimeRange(
        CMTimeRange(start: videoEnd, duration: pad)
      )
    }
    let padTrackIndex = placements.last?.trackIndex ?? 0
    let padTrackID = (padTrackIndex >= 0 && padTrackIndex < videoTracks.count)
      ? videoTracks[padTrackIndex].trackID
      : kCMPersistentTrackID_Invalid
    instructions.append(
      ExportCompositionInstruction(
        timeRange: CMTimeRange(start: videoEnd, duration: pad),
        outgoingTrackID: padTrackID,
        incomingTrackID: kCMPersistentTrackID_Invalid,
        effect: "",
        kind: "",
        reverse: false,
        layers: [],
        preferredTransform: .identity,
        incomingPreferredTransform: .identity,
        incomingScaleFrom: 1,
        incomingScaleTo: 1
      )
    )
  }
  videoComp.instructions = instructions
  let item = AVPlayerItem(asset: composition)
  item.videoComposition = videoComp
  item.audioTimePitchAlgorithm = .spectral
  item.seekingWaitsForVideoCompositionRendering = true
  // Touch retainedAssets so still/probe AVURLAssets stay alive through build.
  _ = retainedAssets.count
  return TimelinePreview(
    item: item,
    width: Int(renderSize.width),
    height: Int(renderSize.height),
    sourceAspect: Double(sourceAspect)
  )
}

private func buildSourceTimePreviewInstructions(
  placements: [ExportPlacement],
  videoTracks: [AVMutableCompositionTrack],
  baseTransform: CGAffineTransform
) -> [AVVideoCompositionInstructionProtocol] {
  // Prefer each placement's own orientation; fall back to baseTransform only
  // for gap passthrough (no media).
  var instructions: [ExportCompositionInstruction] = []
  func passthrough(_ range: CMTimeRange) {
    if CMTimeCompare(range.duration, .zero) <= 0 { return }
    instructions.append(
      ExportCompositionInstruction(
        timeRange: range,
        outgoingTrackID: videoTracks[0].trackID,
        incomingTrackID: kCMPersistentTrackID_Invalid,
        effect: "",
        kind: "",
        reverse: false,
        layers: [],
        preferredTransform: baseTransform,
        incomingScaleFrom: 0.84,
        incomingScaleTo: 1
      )
    )
  }
  var covered = CMTime.zero
  for (index, placement) in placements.enumerated() {
    if CMTimeCompare(placement.start, covered) > 0 {
      passthrough(CMTimeRange(start: covered, end: placement.start))
    }
    let tdMs = max(0, placement.transitionMs)
    let td = cmTimeMs(tdMs)
    // Last segment may outro into black pad (no next placement).
    let hasTransition = tdMs > 0
    let endCut = hasTransition && index >= placements.count - 1
    // Placement includes ±td/2 handles; solo excludes the full centered blend.
    let incomingMs = index > 0 ? placements[index - 1].transitionMs : 0
    let soloStart = CMTimeAdd(placement.start, cmTimeMs(incomingMs))
    let soloEnd = hasTransition
      ? CMTimeSubtract(placement.end, td)
      : placement.end
    let outTx = placement.preferredTransform
    if CMTimeCompare(soloEnd, soloStart) > 0 {
      instructions.append(
        ExportCompositionInstruction(
          timeRange: CMTimeRange(start: soloStart, end: soloEnd),
          outgoingTrackID: videoTracks[placement.trackIndex].trackID,
          incomingTrackID: kCMPersistentTrackID_Invalid,
          effect: "",
          kind: "",
          reverse: false,
          layers: [],
          preferredTransform: outTx,
          incomingPreferredTransform: outTx,
          incomingScaleFrom: 0.84,
          incomingScaleTo: 1
        )
      )
    }
    if hasTransition {
      if endCut {
        instructions.append(
          ExportCompositionInstruction(
            timeRange: CMTimeRange(start: soloEnd, duration: td),
            outgoingTrackID: videoTracks[placement.trackIndex].trackID,
            incomingTrackID: kCMPersistentTrackID_Invalid,
            effect: placement.effect,
            kind: placement.kind,
            reverse: placement.reverse,
            layers: placement.motion,
            preferredTransform: outTx,
            incomingPreferredTransform: .identity,
            incomingScaleFrom: placement.incomingScaleFrom,
            incomingScaleTo: placement.incomingScaleTo,
            wipeEdge: placement.wipeEdge
          )
        )
      } else {
        let next = placements[index + 1]
        instructions.append(
          ExportCompositionInstruction(
            timeRange: CMTimeRange(start: soloEnd, duration: td),
            outgoingTrackID: videoTracks[placement.trackIndex].trackID,
            incomingTrackID: videoTracks[next.trackIndex].trackID,
            effect: placement.effect,
            kind: placement.kind,
            reverse: placement.reverse,
            layers: placement.motion,
            preferredTransform: outTx,
            incomingPreferredTransform: next.preferredTransform,
            incomingScaleFrom: placement.incomingScaleFrom,
            incomingScaleTo: placement.incomingScaleTo,
            wipeEdge: placement.wipeEdge
          )
        )
      }
    }
    covered = placement.end
  }
  return instructions
}

/// Where beat hits put the whole picture, worked out in Dart (`beatPoseTrack`):
/// `ms, scale, dx, dy, white` one after another, straight lines in between.
final class BeatMotionTrack {
  struct Pose {
    let scale: CGFloat
    /// Right and down, in frame widths and heights.
    let dx: CGFloat
    let dy: CGFloat
    let white: CGFloat
  }

  private static let width = 5
  private let values: [Double]
  private var count: Int { values.count / Self.width }

  init?(_ raw: Any?) {
    guard let numbers = raw as? [NSNumber], numbers.count >= Self.width * 2,
          numbers.count % Self.width == 0
    else { return nil }
    values = numbers.map(\.doubleValue)
  }

  /// Nil while the picture lies still.
  func pose(atMs ms: Double) -> Pose? {
    // First entry after `ms`.
    var low = 0
    var high = count
    while low < high {
      let middle = (low + high) / 2
      if values[middle * Self.width] <= ms { low = middle + 1 } else { high = middle }
    }
    guard low > 0, low < count else { return nil }
    let from = (low - 1) * Self.width
    let to = low * Self.width
    let share = (ms - values[from]) / max(values[to] - values[from], 1e-9)
    func at(_ i: Int) -> CGFloat {
      CGFloat(values[from + i] + (values[to + i] - values[from + i]) * share)
    }
    let pose = Pose(scale: at(1), dx: at(2), dy: at(3), white: at(4))
    return pose.scale == 1 && pose.white == 0 ? nil : pose
  }
}

final class ExportCompositionInstruction: NSObject, AVVideoCompositionInstructionProtocol {
  let timeRange: CMTimeRange
  let enablePostProcessing = true
  let containsTweening = true
  /// Set for exports only; the preview draws with the same class.
  var rendered: ExportRenderedTime?
  /// Exports only: the preview's colours are changed by Flutter.
  var colorMatrix: [CGFloat] = []
  /// Exports only, for the same reason.
  var beatMotion: BeatMotionTrack?
  let requiredSourceTrackIDs: [NSValue]?
  let passthroughTrackID: CMPersistentTrackID = kCMPersistentTrackID_Invalid
  let outgoingTrackID: CMPersistentTrackID
  let incomingTrackID: CMPersistentTrackID
  let effect: String
  let kind: String
  let reverse: Bool
  let layers: [ExportMotion]
  let preferredTransform: CGAffineTransform
  let incomingPreferredTransform: CGAffineTransform
  let incomingScaleFrom: CGFloat
  let incomingScaleTo: CGFloat
  let wipeEdge: String
  let outgoingFrame: ClipFrame?
  let incomingFrame: ClipFrame?

  init(
    timeRange: CMTimeRange,
    outgoingTrackID: CMPersistentTrackID,
    incomingTrackID: CMPersistentTrackID,
    effect: String,
    kind: String,
    reverse: Bool,
    layers: [ExportMotion],
    preferredTransform: CGAffineTransform,
    incomingPreferredTransform: CGAffineTransform? = nil,
    incomingScaleFrom: CGFloat,
    incomingScaleTo: CGFloat,
    wipeEdge: String = "",
    outgoingFrame: ClipFrame? = nil,
    incomingFrame: ClipFrame? = nil
  ) {
    self.timeRange = timeRange
    self.outgoingFrame = outgoingFrame
    self.incomingFrame = incomingFrame
    self.outgoingTrackID = outgoingTrackID
    self.incomingTrackID = incomingTrackID
    self.effect = effect
    self.kind = kind
    self.reverse = reverse
    self.layers = layers
    self.preferredTransform = preferredTransform
    self.incomingPreferredTransform = incomingPreferredTransform ?? preferredTransform
    self.incomingScaleFrom = incomingScaleFrom
    self.incomingScaleTo = incomingScaleTo
    self.wipeEdge = wipeEdge
    if incomingTrackID == kCMPersistentTrackID_Invalid {
      requiredSourceTrackIDs = [NSNumber(value: outgoingTrackID)]
    } else {
      requiredSourceTrackIDs = [
        NSNumber(value: outgoingTrackID),
        NSNumber(value: incomingTrackID),
      ]
    }
    super.init()
  }
}

final class ExportFrameCompositor: NSObject, AVVideoCompositing {
  private let renderer = ExportFrameRenderer()
  var sourcePixelBufferAttributes: [String: Any]? = [
    kCVPixelBufferPixelFormatTypeKey as String: Int(kCVPixelFormatType_32BGRA),
  ]
  var requiredPixelBufferAttributesForRenderContext: [String: Any] = [
    kCVPixelBufferPixelFormatTypeKey as String: Int(kCVPixelFormatType_32BGRA),
  ]

  func renderContextChanged(_ newRenderContext: AVVideoCompositionRenderContext) {}

  func cancelAllPendingVideoCompositionRequests() {}

  func startRequest(_ request: AVAsynchronousVideoCompositionRequest) {
    // Finish before returning. Queueing frames retains every source buffer
    // until the serial queue catches up, which jetsams a 4GB phone (~2GB limit).
    autoreleasepool {
      guard let instruction = request.videoCompositionInstruction as? ExportCompositionInstruction,
            let dst = request.renderContext.newPixelBuffer()
      else {
        request.finish(with: NSError(domain: "ExportFrameCompositor", code: 1, userInfo: [
          NSLocalizedDescriptionKey: "Missing composition instruction",
        ]))
        return
      }
      let outBuf = request.sourceFrame(byTrackID: instruction.outgoingTrackID)
      let incoming = instruction.incomingTrackID == kCMPersistentTrackID_Invalid
        ? nil
        : request.sourceFrame(byTrackID: instruction.incomingTrackID)
      let duration = CMTimeGetSeconds(instruction.timeRange.duration)
      let elapsed = CMTimeGetSeconds(request.compositionTime) - CMTimeGetSeconds(instruction.timeRange.start)
      let t = duration > 0.0001 ? CGFloat(min(1, max(0, elapsed / duration))) : 1
      let compositionSeconds = CMTimeGetSeconds(request.compositionTime)
      if outBuf == nil && incoming == nil {
        renderer.renderBlack(into: dst)
      } else {
        renderer.render(
          outgoing: outBuf,
          incoming: incoming,
          destination: dst,
          progress: t,
          compositionSeconds: compositionSeconds,
          instruction: instruction
        )
      }
      instruction.rendered?.reached(compositionSeconds)
      request.finish(withComposedVideoFrame: dst)
    }
  }
}

private struct ExportPose {
  var opacity: CGFloat = 1
  var scale: CGFloat = 1
  var turns: CGFloat = 0
  var rotationY: CGFloat = 0
  /// Concentric wave progress. 0 = outgoing, 1 = incoming.
  var ripple: CGFloat = 0
  var tx: CGFloat = 0
  var ty: CGFloat = 0
  var blur: CGFloat = 0
  var brightness: CGFloat = 0
  /// `"zoom"` → radial zoom blur (server `mode`); otherwise gaussian.
  var blurMode: String = ""
  /// 0 = full, 1 = fully wiped away.
  var wipe: CGFloat = 0
  /// Edge erased first: left | right | top | bottom.
  var wipeEdge: String = "left"
}

/// iOS refuses GPU work from an app in the background. While the app is
/// there (an export that goes on after the user left), frames render on the
/// CPU: slower, but the export finishes. Set by BackgroundWorkChannel.swift.
enum ExportGpuGate {
  private static let lock = NSLock()
  private static var _useCpu = false

  static var useCpu: Bool {
    get { lock.lock(); defer { lock.unlock() }; return _useCpu }
    set { lock.lock(); _useCpu = newValue; lock.unlock() }
  }
}

private final class ExportFrameRenderer {
  private let gpuContext: CIContext
  private let cpuContext: CIContext
  private var context: CIContext { ExportGpuGate.useCpu ? cpuContext : gpuContext }
  private let lock = NSLock()
  private var overlayCache: [String: CIImage] = [:]
  /// Entrance frames are full-canvas bitmaps. Keep only the recent ones.
  private var sequenceFrameCache: [String: CIImage] = [:]
  private var renderedFrames = 0

  init() {
    let options: [CIContextOption: Any] = [
      .cacheIntermediates: false,
      .workingFormat: NSNumber(value: CIFormat.BGRA8.rawValue),
      .workingColorSpace: CGColorSpaceCreateDeviceRGB(),
    ]
    cpuContext = CIContext(options: options.merging([.useSoftwareRenderer: true]) { _, new in new })
    if let device = MTLCreateSystemDefaultDevice() {
      gpuContext = CIContext(mtlDevice: device, options: options)
    } else {
      gpuContext = cpuContext
    }
  }

  func renderBlack(into destination: CVPixelBuffer) {
    let w = CGFloat(CVPixelBufferGetWidth(destination))
    let h = CGFloat(CVPixelBufferGetHeight(destination))
    let canvas = CGRect(x: 0, y: 0, width: w, height: h)
    renderImage(CIImage(color: .black).cropped(to: canvas), to: destination, canvas: canvas)
  }

  func render(
    outgoing: CVPixelBuffer?,
    incoming: CVPixelBuffer?,
    destination: CVPixelBuffer,
    progress t: CGFloat,
    compositionSeconds: Double,
    instruction: ExportCompositionInstruction
  ) {
    let w = CGFloat(CVPixelBufferGetWidth(destination))
    let h = CGFloat(CVPixelBufferGetHeight(destination))
    let canvas = CGRect(x: 0, y: 0, width: w, height: h)
    let outImage = outgoing.map { placed($0, instruction.preferredTransform, instruction.outgoingFrame, canvas) }
    let inImage = incoming.map {
      placed($0, instruction.incomingPreferredTransform, instruction.incomingFrame, canvas)
    }
    let hasFx = !instruction.effect.isEmpty
      || !instruction.kind.isEmpty
      || !instruction.layers.isEmpty
    var composed: CIImage
    if let outImage, let inImage {
      composed = compose(outImage: outImage, inImage: inImage, t: t, instruction: instruction, canvas: canvas)
    } else if let outImage, inImage == nil, hasFx {
      // End-cut outro: no next clip — blend outgoing into solid black.
      let black = CIImage(color: .black).cropped(to: canvas)
      composed = compose(
        outImage: outImage,
        inImage: black,
        t: t,
        instruction: instruction,
        canvas: canvas
      )
    } else {
      composed = outImage ?? inImage ?? CIImage(color: .black).cropped(to: canvas)
    }
    composed = graded(composed, matrix: instruction.colorMatrix)
    if let pose = instruction.beatMotion?.pose(atMs: compositionSeconds * 1000) {
      composed = hit(composed, pose, canvas: canvas)
    }
    composed = applyOverlays(composed, seconds: compositionSeconds, canvas: canvas)
    renderImage(composed, to: destination, canvas: canvas)
  }

  private func renderImage(_ image: CIImage, to destination: CVPixelBuffer, canvas: CGRect) {
    lock.lock()
    let context = self.context
    context.render(image, to: destination, bounds: canvas, colorSpace: CGColorSpaceCreateDeviceRGB())
    renderedFrames += 1
    if renderedFrames % 30 == 0 {
      context.clearCaches()
    }
    lock.unlock()
  }

  private func compose(
    outImage: CIImage,
    inImage: CIImage,
    t: CGFloat,
    instruction: ExportCompositionInstruction,
    canvas: CGRect
  ) -> CIImage {
    if instruction.kind == "doorway" {
      return composeDoorway(
        outImage,
        inImage,
        t: t,
        scaleFrom: instruction.incomingScaleFrom,
        scaleTo: instruction.incomingScaleTo,
        canvas: canvas
      )
    }
    if instruction.kind == "puzzle" {
      return composePuzzle(outImage, inImage, t: t, reverse: instruction.reverse, canvas: canvas)
    }
    if instruction.kind == "wipe" {
      return composeWipe(outImage, inImage, t: t, edge: instruction.wipeEdge, canvas: canvas)
    }
    if !instruction.layers.isEmpty {
      return composeLayers(outImage, inImage, layers: instruction.layers, t: t, canvas: canvas)
    }
    return composeNamed(outImage, inImage, effect: instruction.effect, t: t, canvas: canvas)
  }

  private func composeLayers(
    _ outgoing: CIImage,
    _ incoming: CIImage,
    layers: [ExportMotion],
    t: CGFloat,
    canvas: CGRect
  ) -> CIImage {
    if layers.contains(where: { $0.property == "ripple" }) {
      return composeRipple(outgoing, incoming, layers: layers, t: t, canvas: canvas)
    }
    if layers.contains(where: { $0.columns > 0 || $0.property == "rotationY" }) {
      return composeCells(outgoing, incoming, layers: layers, t: t, canvas: canvas)
    }
    var (outPose, inPose, outgoingOnTop) = evaluateExportPoses(layers, t: t)
    if exportLayersOverlap(layers) {
      // Cross-fade without a mid-blend dip (spec §4.4b): the clip underneath
      // is drawn at min(1, bottom + top), so the mix is (1-t)·A + t·B.
      if outgoingOnTop {
        inPose.opacity = min(1, inPose.opacity + outPose.opacity)
      } else {
        outPose.opacity = min(1, outPose.opacity + inPose.opacity)
      }
    }
    let outLayer = applyPose(outgoing, outPose, canvas: canvas)
    let inLayer = applyPose(incoming, inPose, canvas: canvas)
    let bottom = outgoingOnTop ? inLayer : outLayer
    let top = outgoingOnTop ? outLayer : inLayer
    var image = top.composited(over: bottom.composited(over: CIImage(color: .black).cropped(to: canvas)))
    let veil = sharedVeil(outPose, inPose)
    if veil > 0.001 {
      let color: CIColor = outPose.brightness >= 0 ? CIColor(red: 1, green: 1, blue: 1, alpha: veil) : CIColor(red: 0, green: 0, blue: 0, alpha: veil)
      image = CIImage(color: color).cropped(to: canvas).composited(over: image)
    }
    return image.cropped(to: canvas)
  }

  /// `ripple` layer value is the wave progress. The ring displaces the source
  /// frames; inside the front the incoming clip is revealed. A shading image is
  /// not used — a white one replaces the video with a blank ripple.
  private func composeRipple(
    _ outgoing: CIImage,
    _ incoming: CIImage,
    layers: [ExportMotion],
    t: CGFloat,
    canvas: CGRect
  ) -> CIImage {
    let poses = evaluateExportPoses(layers, t: t)
    let progress = min(1, max(poses.0.ripple, poses.1.ripple))
    let from = outgoing.cropped(to: canvas)
    let to = incoming.cropped(to: canvas)
    if progress <= 0.001 { return from }
    if progress >= 0.999 { return to }

    let side = min(canvas.width, canvas.height)
    let front = progress * hypot(canvas.width, canvas.height) * 0.62
    let ring = side * 0.16
    let warpedFrom: CIImage
    let warpedTo: CIImage
    if let map = rippleDisplacementMap(canvas: canvas, progress: progress, front: front, ring: ring) {
      // Bend scales with the catalog intensity (0.7 = the original look).
      let amount = layers.first(where: { $0.property == "ripple" })?.amount ?? 0.7
      let scale = side * 0.18 * (amount / 0.7)
      warpedFrom = displace(from, map: map, scale: scale, canvas: canvas)
      warpedTo = displace(to, map: map, scale: scale, canvas: canvas)
    } else {
      warpedFrom = from
      warpedTo = to
    }
    let mask = rippleRevealMask(canvas: canvas, radius: front, softness: ring * 0.9)
    return warpedTo.applyingFilter("CIBlendWithMask", parameters: [
      kCIInputBackgroundImageKey: warpedFrom,
      kCIInputMaskImageKey: mask,
    ]).cropped(to: canvas)
  }

  /// Concentric displacement. Mid-gray (0.5) is no shift; the crest moves pixels
  /// radially so the source image bends instead of being covered.
  private func rippleDisplacementMap(
    canvas: CGRect,
    progress: CGFloat,
    front: CGFloat,
    ring: CGFloat
  ) -> CIImage? {
    let width = 180
    let height = max(1, Int((canvas.height / max(canvas.width, 1) * CGFloat(width)).rounded()))
    let rowBytes = width * 4
    var pixels = [UInt8](repeating: 128, count: height * rowBytes)
    let scaleX = canvas.width / CGFloat(width)
    let scaleY = canvas.height / CGFloat(height)
    let cx = CGFloat(width - 1) * 0.5
    let cy = CGFloat(height - 1) * 0.5
    let env = sin(progress * .pi)
    let sigma = max(ring * 0.42, 1)
    for y in 0..<height {
      for x in 0..<width {
        let px = (CGFloat(x) - cx) * scaleX
        let py = (CGFloat(y) - cy) * scaleY
        let r = hypot(px, py)
        var mag: CGFloat = 0
        if r > 0.5 {
          for k in 0..<3 {
            let crest = front - CGFloat(k) * ring * 0.72
            let dist = r - crest
            let band = exp(-(dist * dist) / (sigma * sigma))
            let wave = sin(dist / max(ring, 1) * (.pi * 2))
            mag += wave * band * env * (k == 0 ? 1 : 0.45)
          }
          mag = min(1, max(-1, mag))
        }
        let inv = r > 0.5 ? 1 / r : 0
        let ox = px * inv * mag
        let oy = py * inv * mag
        let i = y * rowBytes + x * 4
        pixels[i] = UInt8(clamping: Int((0.5 + ox * 0.5) * 255))
        pixels[i + 1] = UInt8(clamping: Int((0.5 + oy * 0.5) * 255))
        pixels[i + 2] = 128
        pixels[i + 3] = 255
      }
    }
    let bitmap = CIImage(
      bitmapData: Data(pixels),
      bytesPerRow: rowBytes,
      size: CGSize(width: width, height: height),
      format: .RGBA8,
      colorSpace: CGColorSpaceCreateDeviceRGB()
    )
    // Copy now. The bitmap buffer must not be read lazily after this returns.
    guard let cg = context.createCGImage(bitmap, from: bitmap.extent) else { return nil }
    let sx = canvas.width / CGFloat(width)
    let sy = canvas.height / CGFloat(height)
    return CIImage(cgImage: cg)
      .transformed(by: CGAffineTransform(scaleX: sx, y: sy))
      .cropped(to: canvas)
  }

  private func displace(_ image: CIImage, map: CIImage, scale: CGFloat, canvas: CGRect) -> CIImage {
    guard let filter = CIFilter(name: "CIDisplacementDistortion") else { return image }
    filter.setValue(image, forKey: kCIInputImageKey)
    filter.setValue(map, forKey: "inputDisplacementImage")
    filter.setValue(scale, forKey: kCIInputScaleKey)
    return (filter.outputImage ?? image).cropped(to: canvas)
  }

  /// White shows the incoming frame. The soft edge is the ghosted ring.
  private func rippleRevealMask(canvas: CGRect, radius: CGFloat, softness: CGFloat) -> CIImage {
    let inner = max(0, radius - softness)
    let outer = max(inner + 1, radius + softness * 0.2)
    let clear = CIImage(color: .black).cropped(to: canvas)
    guard let gradient = CIFilter(name: "CIRadialGradient") else { return clear }
    gradient.setValue(CIVector(x: canvas.midX, y: canvas.midY), forKey: kCIInputCenterKey)
    gradient.setValue(inner, forKey: "inputRadius0")
    gradient.setValue(outer, forKey: "inputRadius1")
    gradient.setValue(CIColor.white, forKey: "inputColor0")
    gradient.setValue(CIColor.black, forKey: "inputColor1")
    return (gradient.outputImage ?? clear).cropped(to: canvas)
  }

  private func composeWipe(
    _ outgoing: CIImage,
    _ incoming: CIImage,
    t: CGFloat,
    edge: String,
    canvas: CGRect
  ) -> CIImage {
    let w = canvas.width
    let h = canvas.height
    let resolved: String
    switch edge {
    case "right", "top", "bottom", "left":
      resolved = edge
    default:
      // Legacy name bridge when edge omitted.
      resolved = "left"
    }
    return wipe(incoming, over: outgoing, t: t, canvas: canvas) {
      switch resolved {
      case "right":
        return CGRect(x: w * (1 - t), y: 0, width: w * t, height: h)
      case "top":
        return CGRect(x: 0, y: h * (1 - t), width: w, height: h * t)
      case "bottom":
        return CGRect(x: 0, y: 0, width: w, height: h * t)
      default: // left
        return CGRect(x: 0, y: 0, width: w * t, height: h)
      }
    }
  }

  private func composeNamed(
    _ outgoing: CIImage,
    _ incoming: CIImage,
    effect: String,
    t: CGFloat,
    canvas: CGRect
  ) -> CIImage {
    let w = canvas.width
    let h = canvas.height
    switch effect {
    case "wipeleft":
      return wipe(incoming, over: outgoing, t: t, canvas: canvas) {
        CGRect(x: w * (1 - t), y: 0, width: w * t, height: h)
      }
    case "wiperight":
      return wipe(incoming, over: outgoing, t: t, canvas: canvas) {
        CGRect(x: 0, y: 0, width: w * t, height: h)
      }
    case "wipeup":
      return wipe(incoming, over: outgoing, t: t, canvas: canvas) {
        CGRect(x: 0, y: h * (1 - t), width: w, height: h * t)
      }
    case "wipedown":
      return wipe(incoming, over: outgoing, t: t, canvas: canvas) {
        CGRect(x: 0, y: 0, width: w, height: h * t)
      }
    case "circleclose":
      return circleMask(foreground: outgoing, background: incoming, radiusFactor: 1 - t, canvas: canvas)
    case "circleopen", "radial":
      return circleMask(foreground: incoming, background: outgoing, radiusFactor: t, canvas: canvas)
    case "slideleft", "pushleft":
      return translated(outgoing, dx: -w * t, dy: 0, canvas: canvas)
        .composited(over: CIImage(color: .black).cropped(to: canvas))
        .applying(incoming, dx: w * (1 - t), dy: 0, canvas: canvas)
    case "slideright", "pushright":
      return translated(outgoing, dx: w * t, dy: 0, canvas: canvas)
        .applying(incoming, dx: -w * (1 - t), dy: 0, canvas: canvas)
    case "slideup", "pushup":
      return translated(outgoing, dx: 0, dy: h * t, canvas: canvas)
        .applying(incoming, dx: 0, dy: -h * (1 - t), canvas: canvas)
    case "slidedown", "pushdown":
      return translated(outgoing, dx: 0, dy: -h * t, canvas: canvas)
        .applying(incoming, dx: 0, dy: h * (1 - t), canvas: canvas)
    case "fadeblack":
      return dip(outgoing, incoming, t: t, white: false, canvas: canvas)
    case "fadewhite":
      return dip(outgoing, incoming, t: t, white: true, canvas: canvas)
    default:
      // Incoming fades in over an opaque outgoing clip: (1-t)·A + t·B.
      return applyPose(incoming, ExportPose(opacity: t), canvas: canvas)
        .composited(over: applyPose(outgoing, ExportPose(opacity: 1), canvas: canvas))
    }
  }

  private func composeDoorway(
    _ outgoing: CIImage,
    _ incoming: CIImage,
    t: CGFloat,
    scaleFrom: CGFloat,
    scaleTo: CGFloat,
    canvas: CGRect
  ) -> CIImage {
    let u = exportEase(t, "easeInOut")
    let door = canvas.width * 0.5 * (1 - u)
    let bScale = scaleFrom + (scaleTo - scaleFrom) * exportEase(u, "easeOut")
    let incomingPosed = applyPose(incoming, ExportPose(scale: bScale), canvas: canvas)
    if door < 0.5 {
      return incomingPosed.cropped(to: canvas)
    }
    let left = outgoing.cropped(to: CGRect(x: 0, y: 0, width: door, height: canvas.height))
    let right = outgoing.cropped(to: CGRect(x: canvas.width - door, y: 0, width: door, height: canvas.height))
    return right.composited(over: left.composited(over: incomingPosed.composited(over: CIImage(color: .black).cropped(to: canvas))))
  }

  /// Same stagger as Flutter `gridCellProgress` and the dashboard.
  private func gridCellProgress(index: Int, t: CGFloat, stagger: CGFloat) -> CGFloat {
    let progress = min(1, max(0, t))
    let spread = min(0.95, max(0, stagger))
    if spread <= 0.0001 { return progress }
    let phase = (CGFloat(index) * 0.618033988749895).truncatingRemainder(dividingBy: 1)
    let start = phase * spread
    return min(1, max(0, (progress - start) / (1 - spread)))
  }

  /// How open the grid's gaps are: 0 at both ends of the transition, so the
  /// lattice does not pop in on its first frame and out on its last. Same as
  /// Flutter `gridGapOpening`.
  private func gridGapOpening(_ t: CGFloat) -> CGFloat {
    let x = min(1, max(0, min(t, 1 - t) / 0.2))
    return x * x * (3 - 2 * x)
  }

  private func rotationYFace(_ turns: CGFloat) -> (showBack: Bool, face: CGFloat) {
    let angle = turns * 2 * CGFloat.pi
    let showBack = cos(angle) < 0
    let face = showBack ? (angle > 0 ? angle - .pi : angle + .pi) : angle
    return (showBack, face)
  }

  private func applyCellMotion(
    _ layer: ExportMotion,
    t: CGFloat,
    outgoing: inout ExportPose,
    incoming: inout ExportPose
  ) {
    if t < layer.start { return }
    let span = max(layer.end - layer.start, 0.0001)
    let local = min(1, max(0, (t - layer.start) / span))
    let value = layer.from + (layer.to - layer.from) * exportEase(local, layer.easing)
    func apply(_ pose: inout ExportPose) {
      switch layer.property {
      case "opacity": pose.opacity = min(1, max(0, value))
      case "scale": pose.scale = value
      case "rotation": pose.turns = value
      case "rotationY": pose.rotationY = value
      case "ripple": pose.ripple = min(1, max(0, value))
      case "translateX": pose.tx = value
      case "translateY": pose.ty = value
      case "blur":
        pose.blur = value
        if !layer.mode.isEmpty { pose.blurMode = layer.mode }
      case "brightness": pose.brightness = value
      case "wipe":
        pose.wipe = min(1, max(0, value))
        if !layer.mode.isEmpty { pose.wipeEdge = layer.mode }
      default: break
      }
    }
    if layer.target == "A" || layer.target == "both" { apply(&outgoing) }
    if layer.target == "B" || layer.target == "both" { apply(&incoming) }
  }

  /// Cell repeat of catalog layers. `grid` on a layer selects the lattice.
  /// `rotationY` flips that target; the back face is the other clip.
  private func composeCells(
    _ outgoing: CIImage,
    _ incoming: CIImage,
    layers: [ExportMotion],
    t: CGFloat,
    canvas: CGRect
  ) -> CIImage {
    let gridLayers = layers.filter { $0.columns > 0 }
    let cellLayers = gridLayers.isEmpty
      ? layers.filter { $0.property == "rotationY" }
      : gridLayers
    let baseLayers = layers.filter { layer in
      if gridLayers.isEmpty { return layer.property != "rotationY" }
      return layer.columns == 0
    }
    let layout = gridLayers.first
    let cols = max(1, layout?.columns ?? 1)
    let rowCount = max(1, layout?.rows ?? 1)
    let gap = (layout?.gap ?? 0) * gridGapOpening(t)
    var image = CIImage(color: .black).cropped(to: canvas)
    let base: (ExportPose, ExportPose)
    if baseLayers.isEmpty {
      base = (ExportPose(), ExportPose())
    } else {
      let evaluated = evaluateExportPoses(baseLayers, t: t)
      base = (evaluated.0, evaluated.1)
    }
    var flipFront = "A"
    var hasFlip = false
    for layer in cellLayers where layer.property == "rotationY" {
      hasFlip = true
      if layer.target == "A" || layer.target == "B" { flipFront = layer.target }
    }
    let cellW = canvas.width / CGFloat(cols)
    let cellH = canvas.height / CGFloat(rowCount)
    for row in 0..<rowCount {
      for col in 0..<cols {
        let index = row * cols + col
        var outPose = base.0
        var inPose = base.1
        for layer in cellLayers {
          let cellT = gridCellProgress(index: index, t: t, stagger: layer.stagger)
          applyCellMotion(layer, t: cellT, outgoing: &outPose, incoming: &inPose)
        }
        let gapX = cellW * gap
        let gapY = cellH * gap
        let cell = CGRect(
          x: CGFloat(col) * cellW + gapX,
          y: canvas.height - CGFloat(row + 1) * cellH + gapY,
          width: max(0, cellW - gapX * 2),
          height: max(0, cellH - gapY * 2)
        )
        if cell.width < 0.5 || cell.height < 0.5 { continue }
        if hasFlip {
          let turns = flipFront == "B" ? inPose.rotationY : outPose.rotationY
          let face = rotationYFace(turns)
          let showIncoming = flipFront == "B" ? !face.showBack : face.showBack
          let source = showIncoming ? incoming : outgoing
          let pose = showIncoming ? inPose : outPose
          if let tile = perspectiveTile(source, cell: cell, pose: pose, face: face.face, canvas: canvas) {
            image = tile.composited(over: image)
          }
        } else {
          let aOnTop = exportAOnTop(layers)
          let bottom = aOnTop ? incoming : outgoing
          let bottomPose = aOnTop ? inPose : outPose
          let top = aOnTop ? outgoing : incoming
          let topPose = aOnTop ? outPose : inPose
          if let under = flatTile(bottom, cell: cell, pose: bottomPose) {
            image = under.composited(over: image)
          }
          if let over = flatTile(top, cell: cell, pose: topPose) {
            image = over.composited(over: image)
          }
        }
      }
    }
    return image.cropped(to: canvas)
  }

  private func perspectiveTile(
    _ source: CIImage,
    cell: CGRect,
    pose: ExportPose,
    face: CGFloat,
    canvas: CGRect
  ) -> CIImage? {
    if pose.opacity <= 0.001 || abs(pose.scale) < 0.001 || pose.wipe >= 0.999 { return nil }
    let cropped = source.cropped(to: cell)
    let scale = max(0.035, abs(cos(face))) * pose.scale
    let halfW = cell.width * 0.5 * scale
    let cx = cell.midX + pose.tx * cell.width
    let cy = cell.midY + pose.ty * cell.height
    let tilt = cell.height * 0.10 * sin(face)
    guard let filter = CIFilter(name: "CIPerspectiveTransform") else { return cropped }
    filter.setValue(cropped, forKey: kCIInputImageKey)
    filter.setValue(CIVector(x: cx - halfW, y: cy + cell.height * 0.5 - tilt), forKey: "inputTopLeft")
    filter.setValue(CIVector(x: cx + halfW, y: cy + cell.height * 0.5 + tilt), forKey: "inputTopRight")
    filter.setValue(CIVector(x: cx - halfW, y: cy - cell.height * 0.5 - tilt), forKey: "inputBottomLeft")
    filter.setValue(CIVector(x: cx + halfW, y: cy - cell.height * 0.5 + tilt), forKey: "inputBottomRight")
    guard let tile = filter.outputImage else { return nil }
    return withOpacity(tile, pose.opacity).cropped(to: canvas)
  }

  private func flatTile(_ source: CIImage, cell: CGRect, pose: ExportPose) -> CIImage? {
    if pose.opacity <= 0.001 || abs(pose.scale) < 0.001 || pose.wipe >= 0.999 { return nil }
    let cx = cell.midX
    let cy = cell.midY
    var image = source.cropped(to: cell)
    image = image
      .transformed(by: CGAffineTransform(translationX: -cx, y: -cy))
      .transformed(by: CGAffineTransform(scaleX: pose.scale, y: pose.scale))
      .transformed(by: CGAffineTransform(rotationAngle: pose.turns * 2 * .pi))
      .transformed(by: CGAffineTransform(translationX: cx + pose.tx * cell.width, y: cy + pose.ty * cell.height))
    return withOpacity(image, pose.opacity).cropped(to: cell.insetBy(dx: -2, dy: -2))
  }

  private func withOpacity(_ image: CIImage, _ opacity: CGFloat) -> CIImage {
    if opacity >= 0.999 { return image }
    guard let filter = CIFilter(name: "CIColorMatrix") else { return image }
    filter.setValue(image, forKey: kCIInputImageKey)
    filter.setValue(CIVector(x: 0, y: 0, z: 0, w: opacity), forKey: "inputAVector")
    return filter.outputImage ?? image
  }

  private func composePuzzle(
    _ outgoing: CIImage,
    _ incoming: CIImage,
    t: CGFloat,
    reverse: Bool,
    canvas: CGRect
  ) -> CIImage {
    let strip = canvas.width / 3
    let columns: [CGFloat] = reverse ? [0, 1, 2] : [2, 1, 0]
    var image = outgoing
    for phase in 0..<3 {
      let local = min(1, max(0, (t - CGFloat(phase) / 3) * 3))
      if local <= 0 { continue }
      let eased = exportEase(local, "easeOut")
      let col = columns[phase]
      let dx: CGFloat
      let dy: CGFloat
      if col == 1 {
        dx = 0
        dy = (reverse ? 1 : -1) * canvas.height * (1 - eased)
      } else {
        dx = (reverse ? 1 : -1) * strip * (1 - eased)
        dy = 0
      }
      let crop = CGRect(x: col * strip, y: 0, width: strip, height: canvas.height)
      let piece = incoming
        .transformed(by: CGAffineTransform(translationX: dx, y: -dy))
        .cropped(to: crop)
      image = piece.composited(over: image)
    }
    return image.cropped(to: canvas)
  }

  private func circleMask(
    foreground: CIImage,
    background: CIImage,
    radiusFactor: CGFloat,
    canvas: CGRect
  ) -> CIImage {
    let radius = hypot(canvas.width, canvas.height) * 0.5 * max(0, radiusFactor)
    if radius < 0.5 { return background.cropped(to: canvas) }
    if radius >= hypot(canvas.width, canvas.height) * 0.5 {
      return foreground.cropped(to: canvas)
    }
    guard let gradient = CIFilter(name: "CIRadialGradient"),
          let blend = CIFilter(name: "CIBlendWithMask")
    else {
      return background
    }
    gradient.setValue(CIVector(x: canvas.midX, y: canvas.midY), forKey: "inputCenter")
    gradient.setValue(radius, forKey: "inputRadius0")
    gradient.setValue(radius + 1.5, forKey: "inputRadius1")
    gradient.setValue(CIColor.white, forKey: "inputColor0")
    gradient.setValue(CIColor.black, forKey: "inputColor1")
    guard let mask = gradient.outputImage?.cropped(to: canvas) else {
      return background
    }
    blend.setValue(foreground, forKey: kCIInputImageKey)
    blend.setValue(background, forKey: kCIInputBackgroundImageKey)
    blend.setValue(mask, forKey: kCIInputMaskImageKey)
    return (blend.outputImage ?? background).cropped(to: canvas)
  }

  private func wipe(
    _ incoming: CIImage,
    over outgoing: CIImage,
    t: CGFloat,
    canvas: CGRect,
    rect: () -> CGRect
  ) -> CIImage {
    if t <= 0.001 { return outgoing.cropped(to: canvas) }
    if t >= 0.999 { return incoming.cropped(to: canvas) }
    let crop = rect()
    if crop.width < 0.5 || crop.height < 0.5 { return outgoing.cropped(to: canvas) }
    return incoming.cropped(to: crop).composited(over: outgoing).cropped(to: canvas)
  }

  private func dip(_ outgoing: CIImage, _ incoming: CIImage, t: CGFloat, white: Bool, canvas: CGRect) -> CIImage {
    let amount = t < 0.5 ? t * 2 : (1 - t) * 2
    let base = t < 0.5 ? outgoing : incoming
    let color = white
      ? CIColor(red: 1, green: 1, blue: 1, alpha: amount)
      : CIColor(red: 0, green: 0, blue: 0, alpha: amount)
    return CIImage(color: color).cropped(to: canvas).composited(over: base)
  }

  private func translated(_ image: CIImage, dx: CGFloat, dy: CGFloat, canvas: CGRect) -> CIImage {
    image.transformed(by: CGAffineTransform(translationX: dx, y: dy)).cropped(to: canvas)
  }

  private func applying(_ background: CIImage, _ image: CIImage, dx: CGFloat, dy: CGFloat, canvas: CGRect) -> CIImage {
    translated(image, dx: dx, dy: dy, canvas: canvas).composited(over: background)
  }

  private func placed(
    _ buffer: CVPixelBuffer,
    _ transform: CGAffineTransform,
    _ frame: ClipFrame?,
    _ canvas: CGRect
  ) -> CIImage {
    // preferredTransform is defined for AVFoundation's top-left buffer.
    // CIImage is bottom-left, so conjugate by a Y flip or a 90° phone
    // recording lands upside down. Then fit the oriented picture inside the
    // canvas: a clip with another aspect is letterboxed on black, never
    // cropped (matches Android's LAYOUT_SCALE_TO_FIT).
    let flip = CGAffineTransform(scaleX: 1, y: -1)
    var img = CIImage(cvPixelBuffer: buffer).transformed(
      by: flip.concatenating(transform).concatenating(flip)
    )
    var extent = img.extent
    img = img.transformed(by: CGAffineTransform(translationX: -extent.origin.x, y: -extent.origin.y))
    if let frame { img = frame.applied(to: img) }
    extent = img.extent
    let fillX = canvas.width / max(extent.width, 1)
    let fillY = canvas.height / max(extent.height, 1)
    let scale = min(fillX, fillY)
    // The canvas has even sides, a crop has any: fill it instead of leaving a
    // hairline of black along one edge.
    let fills = frame != nil && abs(fillX / fillY - 1) < 0.01
    img = img.transformed(
      by: CGAffineTransform(scaleX: fills ? fillX : scale, y: fills ? fillY : scale)
    )
    extent = img.extent
    let tx = (canvas.width - extent.width) / 2 - extent.origin.x
    let ty = (canvas.height - extent.height) / 2 - extent.origin.y
    return img
      .transformed(by: CGAffineTransform(translationX: tx, y: ty))
      .composited(over: CIImage(color: .black).cropped(to: canvas))
      .cropped(to: canvas)
  }

  /// Same arithmetic as Flutter's `ColorFilter.matrix` in the preview: on the
  /// stored (gamma) values, which is what this context works in.
  private func graded(_ image: CIImage, matrix m: [CGFloat]) -> CIImage {
    guard m.count == 20 else { return image }
    func row(_ i: Int) -> CIVector {
      CIVector(x: m[i * 5], y: m[i * 5 + 1], z: m[i * 5 + 2], w: 0)
    }
    return image
      .applyingFilter("CIColorMatrix", parameters: [
        "inputRVector": row(0),
        "inputGVector": row(1),
        "inputBVector": row(2),
        "inputAVector": CIVector(x: 0, y: 0, z: 0, w: 1),
        "inputBiasVector": CIVector(x: m[4] / 255, y: m[9] / 255, z: m[14] / 255, w: 0),
      ])
      .applyingFilter("CIColorClamp")
  }

  /// The picture moved as Flutter's BeatMotion does in the preview.
  private func hit(_ image: CIImage, _ pose: BeatMotionTrack.Pose, canvas: CGRect) -> CIImage {
    // Core Image counts upwards from the bottom.
    let moved = image
      .transformed(by: CGAffineTransform(
        a: pose.scale, b: 0, c: 0, d: pose.scale,
        tx: canvas.midX * (1 - pose.scale) + pose.dx * canvas.width,
        ty: canvas.midY * (1 - pose.scale) - pose.dy * canvas.height
      ))
      .cropped(to: canvas)
    if pose.white <= 0 { return moved }
    let white = CIImage(color: CIColor(red: 1, green: 1, blue: 1, alpha: pose.white))
    return white.cropped(to: canvas).composited(over: moved)
  }

  private func applyOverlays(_ image: CIImage, seconds: Double, canvas: CGRect) -> CIImage {
    let overlays = ExportOverlayStore.current()
    if overlays.isEmpty { return image }
    var result = image
    let ms = Int(seconds * 1000)
    for overlay in overlays {
      guard overlayVisible(overlay, atMs: ms),
            let ci = overlayImage(overlay, canvas: canvas, atMs: ms)
      else { continue }
      result = ci.composited(over: result)
    }
    return result.cropped(to: canvas)
  }

  private func overlayVisible(_ overlay: [String: Any], atMs ms: Int) -> Bool {
    guard let spans = overlay["spans"] as? [[String: Any]], !spans.isEmpty else { return true }
    return spans.contains { span in
      let start = span["startMs"] as? Int ?? 0
      let end = span["endMs"] as? Int ?? 0
      return ms >= start && ms < end
    }
  }

  private func overlayImage(_ overlay: [String: Any], canvas: CGRect, atMs ms: Int) -> CIImage? {
    let path: String?
    let animated: Bool
    var cut: CGRect?
    if let file = overlay["path"] as? String {
      path = file
      animated = false
      cut = overlayRect(overlay["rect"])
    } else if let sequence = sequenceFrame(overlay, atMs: ms) {
      path = sequence.path
      animated = true
      if let rects = overlay["frameRects"] as? [Any], sequence.index < rects.count {
        cut = overlayRect(rects[sequence.index])
      }
    } else {
      path = nil
      animated = false
    }
    guard let path else { return nil }
    let key = "\(path)|\(Int(canvas.width))x\(Int(canvas.height))"
    if let cached = overlayCache[key] ?? sequenceFrameCache[key] { return cached }
    guard let cg = engineCGImage(path: path) else { return nil }
    // Flutter's PNG is already top-row-first. CIImage(cgImage:) keeps that row
    // at the top of the pixel buffer. An extra Y flip turns the glyphs over.
    let ci = CIImage(cgImage: cg)
    let e = ci.extent
    let placed: CIImage
    if let cut,
       let rasterW = (overlay["rasterWidth"] as? NSNumber)?.doubleValue,
       let rasterH = (overlay["rasterHeight"] as? NSNumber)?.doubleValue,
       rasterW > 0, rasterH > 0 {
      // PNG cut to its painted pixels: `cut` is its top-left rect in the
      // rasterW x rasterH frame; Core Image counts y from the bottom.
      let sx = canvas.width / CGFloat(rasterW)
      let sy = canvas.height / CGFloat(rasterH)
      let fitX = cut.width * sx / max(e.width, 1)
      let fitY = cut.height * sy / max(e.height, 1)
      placed = ci
        .transformed(by: CGAffineTransform(translationX: -e.origin.x, y: -e.origin.y))
        .transformed(by: CGAffineTransform(scaleX: fitX, y: fitY))
        .transformed(by: CGAffineTransform(
          translationX: cut.minX * sx,
          y: (CGFloat(rasterH) - cut.maxY) * sy
        ))
        .cropped(to: canvas)
    } else {
      let sx = canvas.width / max(e.width, 1)
      let sy = canvas.height / max(e.height, 1)
      placed = ci
        .transformed(by: CGAffineTransform(scaleX: sx, y: sy))
        .transformed(by: CGAffineTransform(translationX: -e.origin.x * sx, y: -e.origin.y * sy))
        .cropped(to: canvas)
    }
    if animated {
      if sequenceFrameCache[key] == nil, sequenceFrameCache.count >= 4 {
        sequenceFrameCache.remove(at: sequenceFrameCache.startIndex)
      }
      sequenceFrameCache[key] = placed
    } else {
      overlayCache[key] = placed
    }
    return placed
  }

  /// Entrance PNGs are `frame_0001.png` …. Index matches playback:
  /// progress is time since the overlay's own start, divided by the entrance
  /// length. A later clip does not start the entrance over.
  /// `[x, y, width, height]` in raster pixels, top-left origin.
  private func overlayRect(_ raw: Any?) -> CGRect? {
    guard let values = raw as? [NSNumber], values.count == 4 else { return nil }
    return CGRect(
      x: values[0].doubleValue,
      y: values[1].doubleValue,
      width: values[2].doubleValue,
      height: values[3].doubleValue
    )
  }

  private func sequenceFrame(_ overlay: [String: Any], atMs ms: Int) -> (path: String, index: Int)? {
    guard let dir = overlay["sequenceDir"] as? String else { return nil }
    let count = (overlay["frameCount"] as? NSNumber)?.intValue ?? 0
    if count <= 0 { return nil }
    let overlayStart = (overlay["overlayStartMs"] as? NSNumber)?.intValue ?? 0
    let duration = (overlay["entranceDurationMs"] as? NSNumber)?.intValue ?? 0
    let spans = overlay["spans"] as? [[String: Any]] ?? []
    let span = spans.first { span in
      let start = (span["startMs"] as? NSNumber)?.intValue ?? 0
      let end = (span["endMs"] as? NSNumber)?.intValue ?? 0
      return ms >= start && ms < end
    } ?? spans.first
    let exportStart = (span?["startMs"] as? NSNumber)?.intValue ?? 0
    let sourceStart = (span?["sourceStartMs"] as? NSNumber)?.intValue ?? exportStart
    let elapsed = max(0, sourceStart - overlayStart + ms - exportStart)
    let loop = (overlay["loop"] as? Bool) ?? ((overlay["loop"] as? NSNumber)?.boolValue ?? false)
    let index = entranceFrameIndex(
      elapsedMs: elapsed,
      durationMs: duration,
      frameCount: count,
      loop: loop
    )
    return (String(format: "%@/frame_%04d.png", dir, index + 1), index)
  }
}

private func entranceFrameIndex(elapsedMs: Int, durationMs: Int, frameCount: Int, loop: Bool = false) -> Int {
  if frameCount <= 1 { return 0 }
  if loop {
    if durationMs <= 0 { return 0 }
    let t = elapsedMs < 0 ? 0 : elapsedMs % durationMs
    let index = Int(Double(t) / Double(durationMs) * Double(frameCount))
    return min(frameCount - 1, max(0, index))
  }
  if durationMs <= 0 || elapsedMs >= durationMs { return frameCount - 1 }
  if elapsedMs <= 0 { return 0 }
  let progress = Double(elapsedMs) / Double(durationMs)
  let index = Int((progress * Double(frameCount - 1)).rounded())
  return min(frameCount - 1, max(0, index))
}

private extension CIImage {
  func applying(_ image: CIImage, dx: CGFloat, dy: CGFloat, canvas: CGRect) -> CIImage {
    image.transformed(by: CGAffineTransform(translationX: dx, y: dy)).cropped(to: canvas).composited(over: self)
  }
}

private func evaluateExportPoses(_ layers: [ExportMotion], t: CGFloat) -> (ExportPose, ExportPose, Bool) {
  var outgoing = ExportPose()
  var incoming = ExportPose(opacity: 0)
  let hasOpacity = layers.contains { $0.property == "opacity" }
  if !hasOpacity {
    // Match preview: rotation/slide/wipe stay solid. Scale-only still crossfades.
    let spatial = layers.contains {
      ["translateX", "translateY", "rotation", "rotationY", "ripple", "wipe"].contains($0.property)
    }
    if spatial {
      outgoing.opacity = 1
      incoming.opacity = 1
    } else {
      outgoing.opacity = 1 - t
      incoming.opacity = t
    }
  }
  // The incoming clip can already show before one of its moves starts; it
  // waits at that move's first value instead of flashing full size.
  var written = Set<String>()
  for layer in layers {
    if layer.target == "A" || !written.insert(layer.property).inserted { continue }
    if layer.target != "B" || t >= layer.start { continue }
    switch layer.property {
    case "scale": incoming.scale = layer.from
    case "rotation": incoming.turns = layer.from
    case "translateX": incoming.tx = layer.from
    case "translateY": incoming.ty = layer.from
    case "blur":
      incoming.blur = layer.from
      if !layer.mode.isEmpty { incoming.blurMode = layer.mode }
    default: break
    }
  }
  var outgoingOpacity = false
  var incomingOpacity = false
  for layer in layers where t >= layer.start {
    let span = max(layer.end - layer.start, 0.0001)
    let local = min(1, (t - layer.start) / span)
    let value = layer.from + (layer.to - layer.from) * exportEase(local, layer.easing)
    func apply(_ pose: inout ExportPose, opacity: inout Bool) {
      switch layer.property {
      case "opacity":
        pose.opacity = min(1, max(0, value))
        opacity = true
      case "scale": pose.scale = value
      case "rotation": pose.turns = value
      case "rotationY": pose.rotationY = value
      case "ripple": pose.ripple = min(1, max(0, value))
      case "translateX": pose.tx = value
      case "translateY": pose.ty = value
      case "blur":
        pose.blur = value
        if !layer.mode.isEmpty { pose.blurMode = layer.mode }
      case "brightness": pose.brightness = value
      case "wipe":
        pose.wipe = min(1, max(0, value))
        if !layer.mode.isEmpty { pose.wipeEdge = layer.mode }
      default: break
      }
    }
    if layer.target == "A" || layer.target == "both" {
      apply(&outgoing, opacity: &outgoingOpacity)
    }
    if layer.target == "B" || layer.target == "both" {
      apply(&incoming, opacity: &incomingOpacity)
    }
  }
  if hasOpacity {
    // Only a side with no opacity layer at all mirrors the other. One whose
    // layer has not started keeps its own value (it flashed in and out).
    func authored(_ target: String) -> Bool {
      layers.contains { $0.property == "opacity" && ($0.target == target || $0.target == "both") }
    }
    if outgoingOpacity && !authored("B") { incoming.opacity = 1 - outgoing.opacity }
    if incomingOpacity && !authored("A") { outgoing.opacity = 1 - incoming.opacity }
  }
  return (outgoing, incoming, exportAOnTop(layers))
}

/// Both clips stay stacked (no slide, wipe, flip, ripple or grid): the blend
/// is a cross-fade. Same rule as Android and the Flutter preview.
private func exportLayersOverlap(_ layers: [ExportMotion]) -> Bool {
  let moves = layers.contains {
    $0.columns > 0 || ["translateX", "translateY", "wipe", "rotationY", "ripple"].contains($0.property)
  }
  return !moves && !exportTopSpinsPastFade(layers)
}

/// The top clip still turns after the clip under it has faded out. It does
/// not cover the frame then, so the faded clip must really be gone.
private func exportTopSpinsPastFade(_ layers: [ExportMotion]) -> Bool {
  let top = exportAOnTop(layers) ? "A" : "B"
  guard let fadeEnd = layers.last(where: {
    $0.property == "opacity" && $0.target != top && $0.target != "both" && $0.to <= 0
  })?.end else { return false }
  return layers.contains {
    $0.property == "rotation" && $0.target == top && $0.from != $0.to && $0.end > fadeEnd
  }
}

/// Last layer with target A or B paints on top (`both` ignored).

private func exportAOnTop(_ layers: [ExportMotion]) -> Bool {
  var top: String?
  for layer in layers {
    if layer.target == "A" || layer.target == "B" {
      top = layer.target
    }
  }
  return top == "A"
}

private func clearCanvas(_ canvas: CGRect) -> CIImage {
  CIImage(color: CIColor(red: 0, green: 0, blue: 0, alpha: 0)).cropped(to: canvas)
}

private func applyPose(_ image: CIImage, _ pose: ExportPose, canvas: CGRect) -> CIImage {
  if pose.opacity <= 0.001 || abs(pose.scale) < 0.001 || pose.wipe >= 0.999 {
    return clearCanvas(canvas)
  }
  var img = image
  if pose.blur.magnitude > 0.3 {
    if pose.blurMode == "zoom", let zoom = CIFilter(name: "CIZoomBlur") {
      // Server blur units → CIZoomBlur amount (light-streak / radial look).
      zoom.setValue(img, forKey: kCIInputImageKey)
      zoom.setValue(
        CIVector(x: canvas.midX, y: canvas.midY),
        forKey: kCIInputCenterKey
      )
      zoom.setValue(pose.blur.magnitude * 2.4, forKey: kCIInputAmountKey)
      img = (zoom.outputImage ?? img).cropped(to: canvas)
    } else if let blur = CIFilter(name: "CIGaussianBlur") {
      blur.setValue(img, forKey: kCIInputImageKey)
      blur.setValue(pose.blur.magnitude, forKey: kCIInputRadiusKey)
      img = (blur.outputImage ?? img).cropped(to: canvas)
    }
  }
  let cx = canvas.midX
  let cy = canvas.midY
  // Scale/rotate around center, then translate in canvas space (Flutter order).
  img = img
    .transformed(by: CGAffineTransform(translationX: -cx, y: -cy))
    .transformed(by: CGAffineTransform(scaleX: pose.scale, y: pose.scale))
    .transformed(by: CGAffineTransform(rotationAngle: pose.turns * 2 * .pi))
    .transformed(by: CGAffineTransform(
      translationX: cx + canvas.width * pose.tx,
      y: cy - canvas.height * pose.ty
    ))
    .cropped(to: canvas)
  if pose.wipe > 0.001 {
    let w = canvas.width
    let h = canvas.height
    let u = min(1, max(0, pose.wipe))
    let remain = 1 - u
    let crop: CGRect
    switch pose.wipeEdge {
    case "right":
      crop = CGRect(x: canvas.minX, y: canvas.minY, width: w * remain, height: h)
    case "top":
      crop = CGRect(x: canvas.minX, y: canvas.minY, width: w, height: h * remain)
    case "bottom":
      crop = CGRect(x: canvas.minX, y: canvas.minY + h * u, width: w, height: h * remain)
    default: // left
      crop = CGRect(x: canvas.minX + w * u, y: canvas.minY, width: w * remain, height: h)
    }
    let kept = crop.intersection(canvas)
    if kept.isNull || kept.isEmpty {
      return clearCanvas(canvas)
    }
    img = img.cropped(to: kept).composited(over: clearCanvas(canvas)).cropped(to: canvas)
  }
  if pose.opacity < 0.999, let matrix = CIFilter(name: "CIColorMatrix") {
    matrix.setValue(img, forKey: kCIInputImageKey)
    matrix.setValue(CIVector(x: 1, y: 0, z: 0, w: 0), forKey: "inputRVector")
    matrix.setValue(CIVector(x: 0, y: 1, z: 0, w: 0), forKey: "inputGVector")
    matrix.setValue(CIVector(x: 0, y: 0, z: 1, w: 0), forKey: "inputBVector")
    matrix.setValue(CIVector(x: 0, y: 0, z: 0, w: pose.opacity), forKey: "inputAVector")
    matrix.setValue(CIVector(x: 0, y: 0, z: 0, w: 0), forKey: "inputBiasVector")
    img = (matrix.outputImage ?? img).cropped(to: canvas)
  }
  return img
}

private func sharedVeil(_ a: ExportPose, _ b: ExportPose) -> CGFloat {
  if a.brightness.magnitude < 0.001 && b.brightness.magnitude < 0.001 { return 0 }
  if (a.brightness - b.brightness).magnitude < 0.02 && a.brightness.sign == b.brightness.sign {
    return min(1, a.brightness.magnitude)
  }
  return 0
}

private func orient(_ image: CIImage, _ transform: CGAffineTransform) -> CIImage {
  let img = image.transformed(by: transform)
  let e = img.extent
  return img.transformed(by: CGAffineTransform(translationX: -e.origin.x, y: -e.origin.y))
}

private func fit(_ image: CIImage, into target: CGRect) -> CIImage {
  var img = image
  var e = img.extent
  let scale = max(target.width / max(e.width, 1), target.height / max(e.height, 1))
  img = img.transformed(by: CGAffineTransform(scaleX: scale, y: scale))
  e = img.extent
  let tx = (target.width - e.width) / 2 - e.origin.x
  let ty = (target.height - e.height) / 2 - e.origin.y
  return img.transformed(by: CGAffineTransform(translationX: tx, y: ty)).cropped(to: target)
}

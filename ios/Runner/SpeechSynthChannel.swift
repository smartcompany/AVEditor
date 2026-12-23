import AVFoundation
#if os(iOS)
import Flutter
#else
import FlutterMacOS
#endif

/// Device text-to-speech for narration (lib/services/device_speech_service.dart):
/// lists the installed voices for a language and speaks one text into a
/// 16-bit mono WAV file. Shared by the iOS and macOS Runner targets.
final class SpeechSynthChannel: NSObject, AVSpeechSynthesizerDelegate {
  static let shared = SpeechSynthChannel()

  private let synthesizer = AVSpeechSynthesizer()
  /// The running synthesize call; one at a time.
  private var pending: FlutterResult?
  private var output: AVAudioFile?
  private var writeError: String?
  /// Bumped per synthesize call, so a late callback can't end the next one.
  private var runId = 0

  private override init() {
    super.init()
    synthesizer.delegate = self
  }

  static func register(messenger: FlutterBinaryMessenger) {
    let channel = FlutterMethodChannel(
      name: "aveditor/speech_synth", binaryMessenger: messenger)
    channel.setMethodCallHandler { call, result in
      shared.handle(call, result: result)
    }
  }

  private func handle(_ call: FlutterMethodCall, result: @escaping FlutterResult) {
    let args = call.arguments as? [String: Any] ?? [:]
    switch call.method {
    case "voices":
      guard let lang = args["lang"] as? String else {
        result(FlutterError(code: "bad_args", message: "lang", details: nil))
        return
      }
      result(voices(lang: lang))
    case "synthesize":
      guard let text = args["text"] as? String, let path = args["path"] as? String,
        let lang = args["lang"] as? String
      else {
        result(FlutterError(code: "bad_args", message: "text/path/lang", details: nil))
        return
      }
      synthesize(
        text: text, path: path, lang: lang, voiceId: args["voiceId"] as? String,
        rate: args["rate"] as? Double ?? 1, pitch: args["pitch"] as? Double ?? 1,
        result: result)
    case "stop":
      finish(error: "cancelled")
      synthesizer.stopSpeaking(at: .immediate)
      result(nil)
    default:
      result(FlutterMethodNotImplemented)
    }
  }

  /// Voices whose language starts with [lang] (`ko`, `en`, …), best quality
  /// first, then those that say their gender. Novelty, personal and the
  /// robotic Eloquence voices (Grandma, Rocko…) are left out.
  private func voices(lang: String) -> [[String: Any]] {
    let prefix = lang.lowercased()
    let usable = AVSpeechSynthesisVoice.speechVoices()
      .filter { $0.language.lowercased().hasPrefix(prefix) }
      .filter { !$0.identifier.contains(".eloquence.") }
      .filter { voice in
        if #available(iOS 17.0, macOS 14.0, *) {
          return !voice.voiceTraits.contains(.isNoveltyVoice)
            && !voice.voiceTraits.contains(.isPersonalVoice)
        }
        return true
      }
    return usable.enumerated()
      .sorted { a, b in
        let qa = a.element.quality.rawValue
        let qb = b.element.quality.rawValue
        if qa != qb { return qa > qb }
        let ga = a.element.gender != .unspecified
        let gb = b.element.gender != .unspecified
        if ga != gb { return ga }
        return a.offset < b.offset
      }
      .map(\.element)
      .map { voice in
        let gender: String
        switch voice.gender {
        case .female: gender = "female"
        case .male: gender = "male"
        default: gender = ""
        }
        return [
          "id": voice.identifier,
          "name": voice.name,
          "language": voice.language,
          "gender": gender,
          "quality": voice.quality.rawValue,
        ]
      }
  }

  /// [rate] and [pitch] are multipliers of the normal speed and pitch.
  private func synthesize(
    text: String, path: String, lang: String, voiceId: String?, rate: Double,
    pitch: Double, result: @escaping FlutterResult
  ) {
    if pending != nil {
      result(FlutterError(code: "busy", message: nil, details: nil))
      return
    }
    let utterance = AVSpeechUtterance(string: text)
    if let voiceId, let voice = AVSpeechSynthesisVoice(identifier: voiceId) {
      utterance.voice = voice
    } else {
      utterance.voice = AVSpeechSynthesisVoice(language: lang)
    }
    utterance.rate = min(
      max(AVSpeechUtteranceDefaultSpeechRate * Float(rate), AVSpeechUtteranceMinimumSpeechRate),
      AVSpeechUtteranceMaximumSpeechRate)
    utterance.pitchMultiplier = Float(min(max(pitch, 0.5), 2))

    let url = URL(fileURLWithPath: path)
    try? FileManager.default.removeItem(at: url)
    pending = result
    output = nil
    writeError = nil
    runId += 1
    let run = runId
    synthesizer.write(utterance) { [weak self] buffer in
      guard let self else { return }
      guard let pcm = buffer as? AVAudioPCMBuffer else { return }
      // An empty buffer marks the end on most OS versions.
      if pcm.frameLength == 0 {
        DispatchQueue.main.async { self.finish(error: nil, run: run) }
        return
      }
      do {
        if self.output == nil {
          let settings: [String: Any] = [
            AVFormatIDKey: kAudioFormatLinearPCM,
            AVSampleRateKey: pcm.format.sampleRate,
            AVNumberOfChannelsKey: pcm.format.channelCount,
            AVLinearPCMBitDepthKey: 16,
            AVLinearPCMIsFloatKey: false,
            AVLinearPCMIsBigEndianKey: false,
          ]
          self.output = try AVAudioFile(
            forWriting: url, settings: settings,
            commonFormat: pcm.format.commonFormat,
            interleaved: pcm.format.isInterleaved)
        }
        try self.output?.write(from: pcm)
      } catch {
        self.writeError = error.localizedDescription
      }
    }
  }

  /// Ends the running call; [run] limits it to that call.
  private func finish(error: String?, run: Int? = nil) {
    if let run, run != runId { return }
    guard let result = pending else { return }
    pending = nil
    let wrote = output != nil
    output = nil  // closes the file
    if let error = error ?? writeError {
      result(FlutterError(code: "failed", message: error, details: nil))
    } else if !wrote {
      result(FlutterError(code: "empty", message: "no audio", details: nil))
    } else {
      result(true)
    }
  }

  func speechSynthesizer(_ synthesizer: AVSpeechSynthesizer, didFinish utterance: AVSpeechUtterance) {
    // Fallback for OS versions without the closing empty buffer; late, so
    // the last buffers are written first.
    let run = runId
    DispatchQueue.main.asyncAfter(deadline: .now() + 0.5) {
      self.finish(error: nil, run: run)
    }
  }

  func speechSynthesizer(_ synthesizer: AVSpeechSynthesizer, didCancel utterance: AVSpeechUtterance) {
    let run = runId
    DispatchQueue.main.async { self.finish(error: "cancelled", run: run) }
  }
}

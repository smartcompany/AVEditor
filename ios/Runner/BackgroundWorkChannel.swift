import BackgroundTasks
import Flutter
import UIKit

/// Keeps an export or upload running after the user leaves the app
/// (lib/services/background_work_bridge.dart), from `begin` until `end`.
///
/// iOS 26+: a continued-processing task, which the system shows with its own
/// progress and lets run in the background. Earlier iOS (and when the system
/// declines that task): a plain background task, a short grace period.
/// While the app is in the background, export frames render on the CPU
/// ([ExportGpuGate]): iOS refuses GPU work there.
///
/// A locked iPhone that falls asleep pauses the app, continued task or not,
/// and the system then expires the task. The work is not lost: it goes on
/// when the app is opened, so the card says "paused", never "failed", and a
/// new task is requested then.
enum BackgroundWorkChannel {
  private static let prefix = "com.smartcompany.aveditor.work"
  private static var active = false
  /// Identifier of the continued-processing task submitted for this work.
  private static var identifier: String?
  private static var workCount = 0
  private static var fraction = 0.0
  private static var title = ""
  private static var subtitle = ""
  private static var pausedTitle = ""
  private static var pausedSubtitle = ""
  private static var continued: BGTask?
  private static var graceTask: UIBackgroundTaskIdentifier = .invalid

  static func register(messenger: FlutterBinaryMessenger) {
    let channel = FlutterMethodChannel(
      name: "aveditor/background_work",
      binaryMessenger: messenger
    )
    channel.setMethodCallHandler { call, result in
      let args = call.arguments as? [String: Any]
      switch call.method {
      case "begin":
        guard let title = args?["title"] as? String,
              let subtitle = args?["subtitle"] as? String,
              let pausedTitle = args?["pausedTitle"] as? String,
              let pausedSubtitle = args?["pausedSubtitle"] as? String
        else {
          result(FlutterError(code: "bad_args", message: "begin", details: nil))
          return
        }
        self.title = title
        self.subtitle = subtitle
        self.pausedTitle = pausedTitle
        self.pausedSubtitle = pausedSubtitle
        begin()
        result(true)
      case "update":
        guard let value = args?["fraction"] as? Double else {
          result(FlutterError(code: "bad_args", message: "fraction", details: nil))
          return
        }
        update(fraction: value, subtitle: args?["subtitle"] as? String)
        result(nil)
      case "end":
        end(success: args?["success"] as? Bool ?? false)
        result(nil)
      case "keepScreenOn":
        guard let on = args?["on"] as? Bool else {
          result(FlutterError(code: "bad_args", message: "on", details: nil))
          return
        }
        UIApplication.shared.isIdleTimerDisabled = on
        result(nil)
      default:
        result(FlutterMethodNotImplemented)
      }
    }
    // From the moment the app starts leaving: a frame still on the GPU when
    // it reaches the background fails.
    let center = NotificationCenter.default
    center.addObserver(
      forName: UIApplication.willResignActiveNotification,
      object: nil,
      queue: .main
    ) { _ in
      ExportGpuGate.useCpu = true
    }
    center.addObserver(
      forName: UIApplication.didBecomeActiveNotification,
      object: nil,
      queue: .main
    ) { _ in
      ExportGpuGate.useCpu = false
      resume()
    }
  }

  private static func begin() {
    if active { end(success: false) }
    active = true
    fraction = 0
    beginGrace()
    requestContinued()
  }

  /// Back in the app with the work still going: what was used up while away
  /// (grace period, expired task) is asked for again.
  private static func resume() {
    guard active else { return }
    beginGrace()
    if identifier == nil { requestContinued() }
  }

  private static func requestContinued() {
    guard #available(iOS 26.0, *) else { return }
    workCount += 1
    let id = "\(prefix).\(workCount)"
    // Submitting without a handler for this very identifier kills the app.
    // Not registered: the work goes on with the grace period only.
    guard registerHandler(for: id) else {
      NSLog("[BackgroundWork] handler not registered (Info.plist identifiers?)")
      return
    }
    identifier = id
    let request = BGContinuedProcessingTaskRequest(identifier: id, title: title, subtitle: subtitle)
    // Start now or not at all: a queued export would start after it ended.
    request.strategy = .fail
    if #available(iOS 27.0, *) {
      // Apple: not from the main thread.
      DispatchQueue.global(qos: .userInitiated).async {
        BGTaskScheduler.shared.submitTaskRequest(request) { error in
          guard let error else { return }
          DispatchQueue.main.async { refused(id, error) }
        }
      }
    } else {
      do {
        try BGTaskScheduler.shared.submit(request)
      } catch {
        refused(id, error)
      }
    }
  }

  private static func refused(_ id: String, _ error: Error) {
    NSLog("[BackgroundWork] continued task refused: %@", error.localizedDescription)
    if identifier == id { identifier = nil }
  }

  /// The wildcard belongs in Info.plist only: a handler registered for
  /// "work.*" does not serve "work.1". Call once per identifier (a second
  /// registration of the same one kills the app too).
  @available(iOS 26.0, *)
  private static func registerHandler(for id: String) -> Bool {
    BGTaskScheduler.shared.register(
      forTaskWithIdentifier: id,
      using: .main
    ) { task in
      guard let task = task as? BGContinuedProcessingTask,
            active,
            task.identifier == identifier
      else {
        // Its work ended before the task started.
        task.setTaskCompleted(success: true)
        return
      }
      continued = task
      task.progress.totalUnitCount = progressUnits
      task.progress.completedUnitCount = units(fraction)
      task.expirationHandler = {
        // Phone asleep, or stopped by the system or the user (iOS does not
        // say which). The work itself is alive: "failed" would be wrong.
        DispatchQueue.main.async {
          guard continued === task else { return }
          NSLog("[BackgroundWork] continued task expired at %.3f", fraction)
          continued = nil
          identifier = nil
          task.updateTitle(pausedTitle, subtitle: pausedSubtitle)
          task.setTaskCompleted(success: true)
        }
      }
    }
  }

  /// Fine steps: iOS takes a task whose count stands still for stuck and
  /// ends it, and one percent of a long video takes a while.
  private static let progressUnits: Int64 = 1000

  private static func units(_ fraction: Double) -> Int64 {
    Int64(fraction * Double(progressUnits))
  }

  private static func update(fraction value: Double, subtitle next: String?) {
    guard active else { return }
    fraction = min(max(value, 0), 1)
    let changed = next != nil && next != subtitle
    if let next { subtitle = next }
    guard #available(iOS 26.0, *), let task = continued as? BGContinuedProcessingTask else {
      return
    }
    task.progress.completedUnitCount = units(fraction)
    if changed {
      task.updateTitle(task.title, subtitle: subtitle)
    }
  }

  private static func end(success: Bool) {
    guard active else { return }
    active = false
    identifier = nil
    if let task = continued {
      continued = nil
      if #available(iOS 26.0, *), let task = task as? BGContinuedProcessingTask {
        if success { task.progress.completedUnitCount = progressUnits }
      }
      task.setTaskCompleted(success: success)
    }
    endGrace()
  }

  private static func beginGrace() {
    endGrace()
    graceTask = UIApplication.shared.beginBackgroundTask(withName: "EasyCutWork") {
      endGrace()
    }
  }

  private static func endGrace() {
    guard graceTask != .invalid else { return }
    UIApplication.shared.endBackgroundTask(graceTask)
    graceTask = .invalid
  }
}

/// Small uploads at a later time, done by the system even while the app is
/// suspended (lib/services/shorts_thumbnail_service.dart).
final class LaterUploadChannel: NSObject, URLSessionDataDelegate {
  static let shared = LaterUploadChannel()

  private static let resultsKey = "later_upload_results"

  private lazy var session: URLSession = {
    let config = URLSessionConfiguration.background(
      withIdentifier: "com.smartcompany.aveditor.later_upload"
    )
    config.isDiscretionary = false
    // Nothing to do on success: no need to wake the app for it.
    config.sessionSendsLaunchEvents = false
    config.timeoutIntervalForResource = 24 * 60 * 60
    return URLSession(configuration: config, delegate: self, delegateQueue: .main)
  }()

  func register(messenger: FlutterBinaryMessenger) {
    // Also picks up what ended while the app was not running.
    _ = session
    let channel = FlutterMethodChannel(
      name: "aveditor/later_upload",
      binaryMessenger: messenger
    )
    channel.setMethodCallHandler { [weak self] call, result in
      guard let self else { return }
      switch call.method {
      case "schedule":
        guard let args = call.arguments as? [String: Any], self.schedule(args) else {
          result(FlutterError(code: "bad_args", message: nil, details: nil))
          return
        }
        result(nil)
      case "results":
        let defaults = UserDefaults.standard
        result(defaults.array(forKey: Self.resultsKey) ?? [])
        defaults.removeObject(forKey: Self.resultsKey)
      default:
        result(FlutterMethodNotImplemented)
      }
    }
  }

  private func schedule(_ args: [String: Any]) -> Bool {
    guard let url = (args["url"] as? String).flatMap(URL.init(string:)),
          let headers = args["headers"] as? [String: String],
          let path = args["path"] as? String,
          let id = args["id"] as? String,
          let due = args["due"] as? [NSNumber]
    else { return false }
    var request = URLRequest(url: url)
    request.httpMethod = "POST"
    headers.forEach { request.setValue($1, forHTTPHeaderField: $0) }
    for time in due {
      let task = session.uploadTask(with: request, fromFile: URL(fileURLWithPath: path))
      task.earliestBeginDate = Date(timeIntervalSince1970: time.doubleValue / 1000)
      task.taskDescription = "\(time.int64Value)|\(id)"
      task.resume()
    }
    return true
  }

  func urlSession(
    _ session: URLSession,
    task: URLSessionTask,
    didCompleteWithError error: Error?
  ) {
    let parts = (task.taskDescription ?? "").split(separator: "|", maxSplits: 1)
    guard parts.count == 2, let due = Int64(parts[0]) else { return }
    let status = (task.response as? HTTPURLResponse)?.statusCode ?? 0
    NSLog("[LaterUpload] %@ status=%d error=%@", String(parts[1]), status, "\(String(describing: error))")
    let defaults = UserDefaults.standard
    var results = defaults.array(forKey: Self.resultsKey) ?? []
    results.append(["id": String(parts[1]), "due": due, "status": status])
    defaults.set(results, forKey: Self.resultsKey)
  }
}

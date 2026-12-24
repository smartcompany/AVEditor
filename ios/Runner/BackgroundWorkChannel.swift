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
enum BackgroundWorkChannel {
  private static let prefix = "com.smartcompany.aveditor.work"
  private static var active = false
  /// Identifier of the continued-processing task submitted for this work.
  private static var identifier: String?
  private static var workCount = 0
  private static var fraction = 0.0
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
        guard let title = args?["title"] as? String else {
          result(FlutterError(code: "bad_args", message: "title", details: nil))
          return
        }
        begin(title: title, subtitle: args?["subtitle"] as? String ?? "")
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
      default:
        result(FlutterMethodNotImplemented)
      }
    }
    let center = NotificationCenter.default
    center.addObserver(
      forName: UIApplication.didEnterBackgroundNotification,
      object: nil,
      queue: .main
    ) { _ in
      ExportGpuGate.useCpu = true
    }
    center.addObserver(
      forName: UIApplication.willEnterForegroundNotification,
      object: nil,
      queue: .main
    ) { _ in
      ExportGpuGate.useCpu = false
    }
  }

  private static func begin(title: String, subtitle: String) {
    if active { end(success: false) }
    active = true
    fraction = 0
    beginGrace()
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
          NSLog("[BackgroundWork] continued task refused: %@", error.localizedDescription)
        }
      }
    } else {
      do {
        try BGTaskScheduler.shared.submit(request)
      } catch {
        NSLog("[BackgroundWork] continued task refused: %@", error.localizedDescription)
      }
    }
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
        task.setTaskCompleted(success: false)
        return
      }
      continued = task
      task.progress.totalUnitCount = 100
      task.progress.completedUnitCount = Int64(fraction * 100)
      task.expirationHandler = {
        // The system or the user stopped it: the work goes on only for the
        // grace period now.
        DispatchQueue.main.async {
          guard continued === task else { return }
          continued = nil
          task.setTaskCompleted(success: false)
        }
      }
    }
  }

  private static func update(fraction value: Double, subtitle: String?) {
    guard active else { return }
    fraction = min(max(value, 0), 1)
    guard #available(iOS 26.0, *), let task = continued as? BGContinuedProcessingTask else {
      return
    }
    task.progress.completedUnitCount = Int64(fraction * 100)
    if let subtitle {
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
        task.progress.completedUnitCount = success ? 100 : task.progress.completedUnitCount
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

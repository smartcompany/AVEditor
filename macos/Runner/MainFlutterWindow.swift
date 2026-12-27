import Cocoa
import FlutterMacOS
import GTMAppAuth
import GoogleSignIn

class MainFlutterWindow: NSWindow {
  override func awakeFromNib() {
    let flutterViewController = FlutterViewController()
    self.contentViewController = flutterViewController
    // The editor is laid out for a tall screen: open tall, but never taller
    // than the screen, and let people shrink it on a small Mac.
    self.contentMinSize = NSSize(width: 400, height: 560)
    let visible = (self.screen ?? NSScreen.main)?.visibleFrame.size
      ?? NSSize(width: 1280, height: 800)
    let height = min(920, visible.height - 40)
    self.setContentSize(NSSize(width: min(520, visible.width - 40), height: height))
    self.center()
    self.title = "EasyCut"

    keepGoogleSignInInOwnKeychain()
    RegisterGeneratedPlugins(registry: flutterViewController)
    // Shared with iOS (ios/Runner/NativeVideoEngine*.swift).
    NativeVideoEnginePlugin.register(
      with: flutterViewController.registrar(forPlugin: "NativeVideoEnginePlugin"))
    // Device voices for narration (shared with iOS).
    SpeechSynthChannel.register(messenger: flutterViewController.engine.binaryMessenger)

    // Web sharing (export_share_service.dart shareOnWeb): select the exported
    // files in Finder so they can be dragged onto the site's upload page.
    let files = FlutterMethodChannel(
      name: "aveditor/mac_files", binaryMessenger: flutterViewController.engine.binaryMessenger)
    files.setMethodCallHandler { [weak self] call, result in
      #if DEBUG
        // Store screenshot runs (integration_test/store_shots_test.dart) pin
        // the window size so every capture matches.
        if call.method == "debugSetContentSize",
          let args = call.arguments as? [String: Any],
          let width = args["width"] as? Double, let height = args["height"] as? Double,
          let window = self
        {
          let visible = (window.screen ?? NSScreen.main)?.visibleFrame.size ?? NSSize(width: width, height: height)
          window.setContentSize(NSSize(width: min(width, visible.width - 40), height: min(height, visible.height - 60)))
          window.center()
          result(true)
          return
        }
      #endif
      guard call.method == "reveal",
        let args = call.arguments as? [String: Any],
        let paths = args["paths"] as? [String], !paths.isEmpty
      else {
        result(FlutterMethodNotImplemented)
        return
      }
      NSWorkspace.shared.activateFileViewerSelecting(paths.map { URL(fileURLWithPath: $0) })
      result(true)
    }

    super.awakeFromNib()
  }

  /// Google Sign-In saves its session in the Mac login keychain under the name
  /// "auth", which every Mac app using Google's library shares. An item left
  /// there by another app (or an older signature of this one) cannot be
  /// replaced, so signing in fails with "keychain error". The data protection
  /// keychain belongs to this app alone, as on iPhone. The library has no
  /// setting for it, hence the key-value access.
  private func keepGoogleSignInInOwnKeychain() {
    guard class_getInstanceVariable(GIDSignIn.self, "_keychainStore") != nil else {
      assertionFailure("GIDSignIn no longer has _keychainStore")
      return
    }
    let store = KeychainStore(
      itemName: "auth", keychainAttributes: [KeychainAttribute.useDataProtectionKeychain])
    GIDSignIn.sharedInstance.setValue(store, forKey: "keychainStore")
  }
}

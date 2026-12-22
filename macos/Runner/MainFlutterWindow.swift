import Cocoa
import FlutterMacOS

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

    RegisterGeneratedPlugins(registry: flutterViewController)
    // Shared with iOS (ios/Runner/NativeVideoEngine*.swift).
    NativeVideoEnginePlugin.register(
      with: flutterViewController.registrar(forPlugin: "NativeVideoEnginePlugin"))

    super.awakeFromNib()
  }
}

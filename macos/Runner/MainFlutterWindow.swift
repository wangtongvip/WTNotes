import Cocoa
import FlutterMacOS

class MainFlutterWindow: NSWindow {
  /// 记住用户上次调整过的窗口尺寸。
  private static let frameAutosaveName = NSWindow.FrameAutosaveName(
    "WTNotesMainWindow"
  )

  override func awakeFromNib() {
    super.awakeFromNib()

    let flutterViewController = FlutterViewController()
    self.contentViewController = flutterViewController

    if self.setFrameUsingName(MainFlutterWindow.frameAutosaveName) {
      // 已恢复用户上次的尺寸。
    } else {
      self.center()
    }
    self.setFrameAutosaveName(MainFlutterWindow.frameAutosaveName)

    // 允许缩到手机尺寸以验证窄屏布局，同时保证窗口不会被压到不可用。
    self.minSize = NSSize(width: 360, height: 480)

    RegisterGeneratedPlugins(registry: flutterViewController)
    WidgetBridge.shared.register(
      messenger: flutterViewController.engine.binaryMessenger
    )
  }
}

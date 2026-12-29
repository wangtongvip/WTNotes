import Cocoa
import FlutterMacOS

@main
class AppDelegate: FlutterAppDelegate {
  override func applicationShouldTerminateAfterLastWindowClosed(_ sender: NSApplication) -> Bool {
    return true
  }

  override func applicationSupportsSecureRestorableState(_ app: NSApplication) -> Bool {
    return true
  }

  /// 小组件点击通过 `wtnotes://` 唤起 App，这里把链接交给桥接缓存或转发给 Flutter。
  override func application(_ application: NSApplication, open urls: [URL]) {
    var remaining: [URL] = []
    for url in urls {
      if !WidgetBridge.shared.handle(url: url) {
        remaining.append(url)
      }
    }
    if !remaining.isEmpty {
      super.application(application, open: remaining)
    }
  }
}

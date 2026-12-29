import FlutterMacOS
import Foundation
import WidgetKit
import os

/// 小组件桥接：把快照写入主 App 沙盒的 Application Support 并触发 WidgetKit 刷新，同时缓存与转发 `wtnotes://` 链接。
///
/// 备用通道：项目为 ad-hoc 签名且没有开发者团队，无法启用 App Group，因此主 App 把快照写入自身沙盒的
/// `Application Support/wtnotes_widget_snapshot.json`，实际路径为
/// `~/Library/Containers/com.wtnotes.wtnotes/Data/Library/Application Support/wtnotes_widget_snapshot.json`。
/// 沙盒化的 RunnerWidget 扩展通过临时例外只读该目录，改动路径需与 `apple_widget/WidgetSnapshot.swift` 保持一致。
final class WidgetBridge: NSObject, FlutterStreamHandler {
  static let shared = WidgetBridge()

  static let snapshotFileName = "wtnotes_widget_snapshot.json"
  private static let methodChannelName = "com.wtnotes.wtnotes/widget"
  private static let eventChannelName = "com.wtnotes.wtnotes/links"
  private static let urlScheme = "wtnotes"

  private let logger = Logger(subsystem: "com.wtnotes.wtnotes", category: "widget")
  private var eventSink: FlutterEventSink?
  private var pendingInitialLink: String?
  private var initialLinkConsumed = false
  private var pendingLinks: [String] = []

  private override init() {
    super.init()
  }

  /// 在 Flutter 引擎就绪后注册通道。重复调用安全。
  func register(messenger: FlutterBinaryMessenger) {
    let methods = FlutterMethodChannel(
      name: Self.methodChannelName,
      binaryMessenger: messenger
    )
    methods.setMethodCallHandler { [weak self] call, result in
      guard let self else {
        result(
          FlutterError(
            code: "unavailable",
            message: "WidgetBridge released",
            details: nil
          )
        )
        return
      }
      switch call.method {
      case "publish":
        guard let json = call.arguments as? String else {
          result(
            FlutterError(
              code: "invalid_args",
              message: "snapshot JSON string expected",
              details: nil
            )
          )
          return
        }
        do {
          try self.writeSnapshot(json)
          result(nil)
        } catch {
          result(
            FlutterError(
              code: "publish_failed",
              message: "\(error)",
              details: nil
            )
          )
        }
      case "initialLink":
        result(self.consumeInitialLink())
      default:
        result(FlutterMethodNotImplemented)
      }
    }

    let events = FlutterEventChannel(
      name: Self.eventChannelName,
      binaryMessenger: messenger
    )
    events.setStreamHandler(self)
  }

  /// 处理系统转发的链接。非本应用 scheme 返回 false。
  func handle(url: URL) -> Bool {
    guard url.scheme?.lowercased() == Self.urlScheme else { return false }
    deliver(link: url.absoluteString)
    return true
  }

  private func deliver(link: String) {
    if let sink = eventSink {
      sink(link)
      return
    }
    if !initialLinkConsumed && pendingInitialLink == nil {
      pendingInitialLink = link
    } else {
      pendingLinks.append(link)
    }
  }

  private func consumeInitialLink() -> String? {
    initialLinkConsumed = true
    let link = pendingInitialLink
    pendingInitialLink = nil
    return link
  }

  private func writeSnapshot(_ json: String) throws {
    guard let data = json.data(using: .utf8) else {
      logger.error("widget snapshot encoding failed")
      throw SnapshotWriteError.encodingFailed
    }
    guard
      let supportDir = FileManager.default.urls(
        for: .applicationSupportDirectory,
        in: .userDomainMask
      ).first
    else {
      logger.error("Application Support directory unavailable")
      throw SnapshotWriteError.directoryUnavailable
    }
    try FileManager.default.createDirectory(
      at: supportDir,
      withIntermediateDirectories: true
    )
    let fileURL = supportDir.appendingPathComponent(Self.snapshotFileName)
    try data.write(to: fileURL, options: .atomic)
    WidgetCenter.shared.reloadAllTimelines()
    logger.info("widget snapshot written (\(data.count, privacy: .public) bytes)")
  }

  // MARK: - FlutterStreamHandler

  func onListen(
    withArguments arguments: Any?,
    eventSink events: @escaping FlutterEventSink
  ) -> FlutterError? {
    eventSink = events
    let queued = pendingLinks
    pendingLinks.removeAll()
    for link in queued {
      events(link)
    }
    return nil
  }

  func onCancel(withArguments arguments: Any?) -> FlutterError? {
    eventSink = nil
    return nil
  }
}

private enum SnapshotWriteError: Error {
  case directoryUnavailable
  case encodingFailed
}

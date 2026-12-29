import Darwin
import Foundation

/// 小组件快照数据模型，字段与 Flutter 侧 `lib/features/widget/domain/widget_snapshot.dart` 保持一致。
/// `version` 必须等于 `WidgetSnapshot.currentVersion`，否则视为不可用。

struct WidgetSnapshotItem: Codable, Identifiable, Equatable {
  let id: String
  let title: String
  let categoryName: String?
  let categoryColor: Int?
  let dueDate: String?
  let overdue: Bool
}

struct WidgetSnapshot: Codable, Equatable {
  static let currentVersion = 1

  let version: Int
  let generatedAt: String
  let totalPending: Int
  let overdueCount: Int
  let items: [WidgetSnapshotItem]
}

/// 快照读取结果，对应视图的三种展示状态。
enum SnapshotState: Equatable {
  case loaded(WidgetSnapshot)
  case empty
  case unavailable
}

/// 备用通道：项目为 ad-hoc 签名、没有开发者团队，无法启用 App Group。
/// 主 App 把快照写入自身沙盒 `Application Support/wtnotes_widget_snapshot.json`，
/// 实际路径为 `~/Library/Containers/com.wtnotes.wtnotes/Data/Library/Application Support/wtnotes_widget_snapshot.json`；
/// 本扩展保持沙盒，通过 `com.apple.security.temporary-exception.files.home-relative-path.read-only`
/// 只读该目录。路径常量需与 `macos/Runner/WidgetBridge.swift` 同步。
enum SnapshotStore {
  static let appBundleIdentifier = "com.wtnotes.wtnotes"
  static let snapshotFileName = "wtnotes_widget_snapshot.json"

  static var snapshotURL: URL {
    URL(fileURLWithPath: realHomeDirectory, isDirectory: true)
      .appendingPathComponent("Library", isDirectory: true)
      .appendingPathComponent("Containers", isDirectory: true)
      .appendingPathComponent(appBundleIdentifier, isDirectory: true)
      .appendingPathComponent("Data", isDirectory: true)
      .appendingPathComponent("Library", isDirectory: true)
      .appendingPathComponent("Application Support", isDirectory: true)
      .appendingPathComponent(snapshotFileName)
  }

  static func load() -> SnapshotState {
    guard let data = try? Data(contentsOf: snapshotURL),
      let snapshot = try? JSONDecoder().decode(WidgetSnapshot.self, from: data),
      snapshot.version == WidgetSnapshot.currentVersion
    else {
      return .unavailable
    }
    return snapshot.items.isEmpty ? .empty : .loaded(snapshot)
  }

  /// 沙盒内 `FileManager.default.homeDirectoryForCurrentUser` 会被重定向到扩展自己的容器，
  /// 这里从 passwd 取真实用户主目录。
  private static var realHomeDirectory: String {
    guard let pw = getpwuid(getuid()), let dir = pw.pointee.pw_dir else {
      return FileManager.default.homeDirectoryForCurrentUser.path
    }
    return String(cString: dir)
  }
}

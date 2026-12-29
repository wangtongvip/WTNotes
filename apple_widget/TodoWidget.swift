import SwiftUI
import WidgetKit

struct TodoEntry: TimelineEntry {
  let date: Date
  let state: SnapshotState
}

struct TodoTimelineProvider: TimelineProvider {
  func placeholder(in context: Context) -> TodoEntry {
    TodoEntry(date: Date(), state: .loaded(TodoWidgetPreview.snapshot))
  }

  func getSnapshot(in context: Context, completion: @escaping (TodoEntry) -> Void) {
    completion(TodoEntry(date: Date(), state: SnapshotStore.load()))
  }

  func getTimeline(in context: Context, completion: @escaping (Timeline<TodoEntry>) -> Void) {
    let entry = TodoEntry(date: Date(), state: SnapshotStore.load())
    // 快照只在主 App 调用 reloadAllTimelines 时变化，无需定时刷新。
    completion(Timeline(entries: [entry], policy: .never))
  }
}

struct TodoWidget: Widget {
  static let kind = "com.wtnotes.wtnotes.todo"

  var body: some WidgetConfiguration {
    StaticConfiguration(kind: Self.kind, provider: TodoTimelineProvider()) { entry in
      TodoWidgetView(entry: entry)
    }
    .configurationDisplayName("待办清单")
    .description("查看最近的待办事项与逾期状态，点击即可打开对应事项。")
    .supportedFamilies([.systemSmall, .systemMedium, .systemLarge])
  }
}

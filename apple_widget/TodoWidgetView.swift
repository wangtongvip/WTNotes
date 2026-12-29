import SwiftUI
import WidgetKit

struct TodoWidgetView: View {
  @Environment(\.widgetFamily) private var family
  @Environment(\.colorScheme) private var colorScheme
  let entry: TodoEntry

  private var palette: WidgetPalette { .forScheme(colorScheme) }
  private var metrics: WidgetMetrics { .forFamily(family) }

  var body: some View {
    VStack(alignment: .leading, spacing: metrics.itemSpacing) {
      header
      bodyContent
    }
    .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
    .containerBackground(for: .widget) { palette.background }
  }

  private var header: some View {
    Link(destination: URL(string: "wtnotes://")!) {
      HStack(spacing: metrics.iconTitleSpacing) {
        Image(systemName: "checkmark.circle.fill")
          .font(.system(size: metrics.headerIconSize, weight: .semibold))
          .foregroundStyle(
            LinearGradient(
              colors: [palette.accent, palette.accent.opacity(0.65)],
              startPoint: .topLeading,
              endPoint: .bottomTrailing
            )
          )
        Text("待办")
          .font(.system(size: metrics.headerFontSize, weight: .semibold))
          .foregroundStyle(palette.text)
        Spacer(minLength: 4)
        if case .loaded(let snapshot) = entry.state {
          if snapshot.overdueCount > 0 {
            Text("\(snapshot.overdueCount) 逾期")
              .font(.system(size: metrics.badgeFontSize, weight: .semibold))
              .foregroundStyle(palette.overdue)
              .padding(.horizontal, 5)
              .padding(.vertical, 2)
              .background(palette.overdueSoft, in: Capsule())
          }
          Text("\(snapshot.totalPending)")
            .font(
              .system(size: metrics.headerFontSize, weight: .semibold).monospacedDigit()
            )
            .foregroundStyle(palette.textMuted)
        }
      }
      .contentShape(Rectangle())
    }
    .buttonStyle(.plain)
  }

  @ViewBuilder
  private var bodyContent: some View {
    switch entry.state {
    case .unavailable:
      placeholder(message: "打开 WTNotes 以更新待办")
    case .empty:
      placeholder(message: "暂无待办")
    case .loaded(let snapshot):
      if snapshot.items.isEmpty {
        placeholder(message: "暂无待办")
      } else {
        VStack(alignment: .leading, spacing: metrics.rowSpacing) {
          ForEach(Array(snapshot.items.prefix(metrics.rowLimit))) { item in
            row(for: item)
          }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
      }
    }
  }

  private func placeholder(message: String) -> some View {
    VStack(alignment: .leading, spacing: 0) {
      Spacer(minLength: 0)
      Text(message)
        .font(.system(size: metrics.rowFontSize))
        .foregroundStyle(palette.textMuted)
        .lineLimit(2)
        .fixedSize(horizontal: false, vertical: true)
      Spacer(minLength: 0)
    }
    .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .leading)
  }

  private func row(for item: WidgetSnapshotItem) -> some View {
    Link(destination: todoURL(for: item.id)) {
      HStack(spacing: metrics.iconTitleSpacing) {
        Circle()
          .fill(categoryColor(item.categoryColor) ?? palette.textFaint.opacity(0.5))
          .frame(width: metrics.dotSize, height: metrics.dotSize)
        Text(item.title)
          .font(.system(size: metrics.rowFontSize))
          .foregroundStyle(palette.text)
          .lineLimit(1)
          .truncationMode(.tail)
        Spacer(minLength: 2)
        if item.overdue {
          Text("逾期")
            .font(.system(size: metrics.badgeFontSize, weight: .semibold))
            .foregroundStyle(palette.overdue)
            .padding(.horizontal, 4)
            .padding(.vertical, 1)
            .background(palette.overdueSoft, in: Capsule())
        }
      }
      .contentShape(Rectangle())
    }
    .buttonStyle(.plain)
  }

  private func todoURL(for id: String) -> URL {
    let encoded = id.addingPercentEncoding(withAllowedCharacters: .urlPathAllowed) ?? id
    return URL(string: "wtnotes://todo/\(encoded)") ?? URL(string: "wtnotes://")!
  }

  /// 把快照里的 ARGB 整数（如 `0xFF4F46E5`）拆成 SwiftUI 颜色。
  private func categoryColor(_ argb: Int?) -> Color? {
    guard let argb else { return nil }
    let value = UInt32(truncatingIfNeeded: argb)
    let alpha = Double((value >> 24) & 0xFF) / 255.0
    guard alpha > 0 else { return nil }
    let red = Double((value >> 16) & 0xFF) / 255.0
    let green = Double((value >> 8) & 0xFF) / 255.0
    let blue = Double(value & 0xFF) / 255.0
    return Color(.sRGB, red: red, green: green, blue: blue, opacity: alpha)
  }
}

private struct WidgetMetrics {
  let rowLimit: Int
  let headerIconSize: CGFloat
  let headerFontSize: CGFloat
  let rowFontSize: CGFloat
  let itemSpacing: CGFloat
  let rowSpacing: CGFloat
  let iconTitleSpacing: CGFloat
  let dotSize: CGFloat
  let badgeFontSize: CGFloat

  static func forFamily(_ family: WidgetFamily) -> WidgetMetrics {
    switch family {
    case .systemSmall:
      return WidgetMetrics(
        rowLimit: 3,
        headerIconSize: 15,
        headerFontSize: 13,
        rowFontSize: 12,
        itemSpacing: 8,
        rowSpacing: 6,
        iconTitleSpacing: 5,
        dotSize: 7,
        badgeFontSize: 10
      )
    case .systemLarge:
      return WidgetMetrics(
        rowLimit: 8,
        headerIconSize: 18,
        headerFontSize: 15,
        rowFontSize: 13.5,
        itemSpacing: 12,
        rowSpacing: 10,
        iconTitleSpacing: 6,
        dotSize: 8,
        badgeFontSize: 10.5
      )
    default:
      return WidgetMetrics(
        rowLimit: 5,
        headerIconSize: 16,
        headerFontSize: 13.5,
        rowFontSize: 12,
        itemSpacing: 9,
        rowSpacing: 4,
        iconTitleSpacing: 5,
        dotSize: 7,
        badgeFontSize: 10
      )
    }
  }
}

private struct WidgetPalette {
  let background: LinearGradient
  let text: Color
  let textMuted: Color
  let textFaint: Color
  let accent: Color
  let overdue: Color
  let overdueSoft: Color

  static func forScheme(_ scheme: ColorScheme) -> WidgetPalette {
    if scheme == .dark {
      return WidgetPalette(
        background: LinearGradient(
          colors: [Color(hex: 0x15181E), Color(hex: 0x0B0D11)],
          startPoint: .topLeading,
          endPoint: .bottomTrailing
        ),
        text: Color(hex: 0xF3F4F6),
        textMuted: Color(hex: 0x9CA3AF),
        textFaint: Color(hex: 0x6B7280),
        accent: Color(hex: 0x818CF8),
        overdue: Color(hex: 0xF87171),
        overdueSoft: Color(hex: 0x3A1A1E)
      )
    }
    return WidgetPalette(
      background: LinearGradient(
        colors: [Color(hex: 0xF7F8FA), Color(hex: 0xF0F2F5)],
        startPoint: .topLeading,
        endPoint: .bottomTrailing
      ),
      text: Color(hex: 0x111827),
      textMuted: Color(hex: 0x636B78),
      textFaint: Color(hex: 0x8A93A1),
      accent: Color(hex: 0x4F46E5),
      overdue: Color(hex: 0xB91C1C),
      overdueSoft: Color(hex: 0xFEE2E2)
    )
  }
}

private extension Color {
  init(hex: UInt32) {
    self.init(
      .sRGB,
      red: Double((hex >> 16) & 0xFF) / 255.0,
      green: Double((hex >> 8) & 0xFF) / 255.0,
      blue: Double(hex & 0xFF) / 255.0,
      opacity: 1
    )
  }
}

/// 小组件占位预览数据。
enum TodoWidgetPreview {
  static let snapshot = WidgetSnapshot(
    version: WidgetSnapshot.currentVersion,
    generatedAt: "2026-12-24T09:00:00Z",
    totalPending: 6,
    overdueCount: 1,
    items: [
      WidgetSnapshotItem(
        id: "preview-1",
        title: "提交季度复盘文档",
        categoryName: "工作",
        categoryColor: 0xFF4F46E5,
        dueDate: "2026-12-23",
        overdue: true
      ),
      WidgetSnapshotItem(
        id: "preview-2",
        title: "预约牙医复诊",
        categoryName: "生活",
        categoryColor: 0xFF059669,
        dueDate: "2026-12-25",
        overdue: false
      ),
      WidgetSnapshotItem(
        id: "preview-3",
        title: "整理下周出差清单",
        categoryName: "工作",
        categoryColor: 0xFF4F46E5,
        dueDate: "2026-12-26",
        overdue: false
      ),
      WidgetSnapshotItem(
        id: "preview-4",
        title: "读完《设计中的设计》第三章",
        categoryName: nil,
        categoryColor: nil,
        dueDate: nil,
        overdue: false
      ),
      WidgetSnapshotItem(
        id: "preview-5",
        title: "给家里换滤芯",
        categoryName: "生活",
        categoryColor: 0xFF059669,
        dueDate: "2026-12-28",
        overdue: false
      ),
    ]
  )
}

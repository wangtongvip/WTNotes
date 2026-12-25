# 阶段 3A：桌面小组件设计（Android + macOS）

**日期**：2026-12-24
**上游规格**：`docs/specs/2026-12-23-todo-app-design.md` 第 5.6 / 5.7 节
**状态**：已确认

## 1. 目标与范围

在 macOS 与 Android 上提供系统小组件：显示待办列表前 N 条（带分类色点与逾期标记），点击条目通过 deep link 跳到 App 中对应事项。

**范围内**

- Flutter 侧：快照构建、平台桥接、发布协调、deep link 解析与消费
- Android：AppWidget（Kotlin + RemoteViews + `RemoteViewsService`）
- macOS：WidgetKit（SwiftUI）+ App Group 通道 + Xcode 工程新增 `RunnerWidget` target
- 共享 Swift 源码目录 `apple_widget/`（阶段 4 由 iOS target 复用，避免重复维护）
- 逐平台手动验收清单

**范围外（明确不做）**

| 项 | 原因 | 归属 |
|---|---|---|
| 鸿蒙小组件 | 工作区无 `ohos/` 目录，SDK 是官方 stable 而非 OpenHarmony SIG fork | 阶段 3B |
| iOS target 接入 | 工程无 `DEVELOPMENT_TEAM`，无法签名，源码已在 `apple_widget/` 就位 | 阶段 4 |
| Windows 小组件 | 上游规格定为二期 | 二期 |
| 小组件内交互式勾选 | 上游规格定为二期 | 二期 |

## 2. 架构

平台差异全部收敛在 `lib/platform/widget_bridge/`，业务层只依赖接口：

```
presentation  (TodoShellPage 消费 deep link / 触发发布)
     ↓
application   WidgetPublisher（读仓储 → 构建快照 → publish）
     ↓
domain        WidgetSnapshot / WidgetSnapshotItem / DeepLink（纯 Dart，无 flutter 依赖）
     ↓
platform      WidgetBridge + DeepLinkSource 接口
              MethodChannelWidgetBridge（唯一实现，channel: com.wtnotes.wtnotes/widget）
     ↓
原生          Android: TodoWidgetProvider / TodoWidgetService
              macOS:   WidgetKit RunnerWidget.appex
```

目录：

```
lib/features/widget/
  domain/widget_snapshot.dart          快照模型 + 构建 + 编码（纯函数）
  domain/deep_link.dart                deep link 解析（纯函数）
  application/widget_publisher.dart    发布用例
  presentation/widget_providers.dart   WidgetSyncNotifier（去抖）+ deep link 流
lib/platform/widget_bridge/
  widget_bridge.dart                   WidgetBridge + DeepLinkSource 接口
  method_channel_widget_bridge.dart    MethodChannel / EventChannel 实现
  widget_bridge_provider.dart          Riverpod provider

apple_widget/                          macOS 与 iOS 共用的 Swift 源码
  WidgetSnapshot.swift                 读取 App Group 快照（Codable）
  TodoWidget.swift                     TimelineProvider + TimelineEntry
  TodoWidgetView.swift                 SwiftUI 视图（小 / 中 / 大）
  TodoWidgetBundle.swift               @main WidgetBundle
  Info-macos.plist
  Info-ios.plist                       阶段 4 使用
  RunnerWidget-macos.entitlements
  RunnerWidget-ios.entitlements        阶段 4 使用

android/app/src/main/kotlin/com/wtnotes/wtnotes/widget/
  WidgetSnapshotStore.kt               读取 filesDir 快照（org.json）
  TodoWidgetProvider.kt                AppWidgetProvider
  TodoWidgetService.kt                 RemoteViewsService + RemoteViewsFactory
```

## 3. 快照格式 `widget_snapshot` v1

Flutter 是唯一写入方，原生侧只读。文件名为 `widget_snapshot.json`。

```json
{
  "version": 1,
  "generatedAt": "2026-12-24T03:20:49.000Z",
  "totalPending": 12,
  "overdueCount": 2,
  "items": [
    {
      "id": "019b2f5c-1f3a-7c4d-9a10-2f6b8c1d4e55",
      "title": "提交周报",
      "categoryName": "工作",
      "categoryColor": 4283214216,
      "dueDate": "2026-12-24",
      "overdue": false
    }
  ]
}
```

字段约定：

| 字段 | 类型 | 说明 |
|---|---|---|
| `version` | int | 快照格式版本，当前为 `1`。原生遇到不认识的版本显示占位文案，不尝试解析 |
| `generatedAt` | String | UTC ISO 8601，原生仅用于调试，不参与渲染 |
| `totalPending` | int | 待办总数，可大于 `items.length` |
| `overdueCount` | int | 逾期条数，基于全量待办而非仅 `items` |
| `items[].id` | String | 事项 UUID v7，deep link 用 |
| `items[].title` | String | 标题 |
| `items[].categoryName` | String? | 分类名；无分类时为 `null` |
| `items[].categoryColor` | int? | 分类 ARGB 整数；无分类时为 `null` |
| `items[].dueDate` | String? | `yyyy-MM-dd` 纯日期；**不传时间与时区**，避免原生解析歧义 |
| `items[].overdue` | bool | 由 `AppDate.isOverdue(dueDate, now)` 判定 |

构建规则：

- 数据源为 `TodoRepository.listActive()`（未完成、未删除、按 `position` 升序）与 `CategoryRepository.list()`
- 最多写入 8 条（`limit = 8`）；原生按小组件尺寸截断为小号 3 / 中号 5 / 大号 8
- `categoryId` 为空或指向已删除分类时，`categoryName` 与 `categoryColor` 均为 `null`
- `totalPending` 与 `overdueCount` 基于全量活跃待办，不受 `limit` 影响

## 4. Dart 侧

### 4.1 `WidgetSnapshot`（domain）

```dart
class WidgetSnapshotItem {
  const WidgetSnapshotItem({
    required this.id,
    required this.title,
    required this.categoryName,
    required this.categoryColor,
    required this.dueDate,
    required this.overdue,
  });

  final String id;
  final String title;
  final String? categoryName;
  final int? categoryColor;
  final String? dueDate;   // yyyy-MM-dd
  final bool overdue;

  Map<String, Object?> toJson();
}

class WidgetSnapshot {
  const WidgetSnapshot({
    required this.generatedAt,
    required this.totalPending,
    required this.overdueCount,
    required this.items,
  });

  static const int formatVersion = 1;

  final DateTime generatedAt;
  final int totalPending;
  final int overdueCount;
  final List<WidgetSnapshotItem> items;

  /// 从活跃待办与分类构建快照。纯函数，不读时钟以外的环境。
  static WidgetSnapshot build({
    required List<TodoItem> active,
    required List<Category> categories,
    required DateTime now,
    int limit = 8,
  });

  Map<String, Object?> toJson();

  /// 紧凑 JSON 字符串，直接交给原生落盘。
  String encode();
}
```

### 4.2 桥接接口（platform）

```dart
abstract interface class WidgetBridge {
  /// 把快照 JSON 交给原生落盘并触发小组件刷新。
  Future<Result<void>> publish(String snapshotJson);
}

abstract interface class DeepLinkSource {
  /// 冷启动时携带的链接，没有则为 null。
  Future<String?> initialLink();

  /// 运行期间收到的链接。
  Stream<String> get links;
}
```

`MethodChannelWidgetBridge` 同时实现两者：

- `MethodChannel('com.wtnotes.wtnotes/widget')`：`publish(String json)`
- `EventChannel('com.wtnotes.wtnotes/links')`：链接流

### 4.3 发布用例（application）

```dart
class WidgetPublisher {
  WidgetPublisher({
    required this.todos,
    required this.categories,
    required this.bridge,
    required this.clock,
  });

  Future<Result<int>> publish();   // 返回写入的条数
}
```

读仓储 → `WidgetSnapshot.build` → `bridge.publish(snapshot.encode())`。异常一律包成 `Failure`。

### 4.4 协调（presentation）

`WidgetSyncNotifier` 与现有 `ReminderSyncNotifier` 同构：

- `request({Duration delay = const Duration(milliseconds: 300)})` 去抖后调用 `syncNow()`
- `syncNow()` 立即发布并返回结果
- `ref.onDispose` 取消定时器

接入点（数据变更后必须发布）：

| 位置 | 触发 |
|---|---|
| `TodoActions._refresh()` | 增删改、完成、撤销、拖拽排序、清空已完成 |
| 分类增删改 | 分类名 / 颜色变化影响快照 |
| 备份导入 `_refreshAfterImport()` | 导入后数据整体变化 |
| `TodoShellPage._bootstrap()` | 启动时发布一次，修正上次退出后的陈旧快照 |
| `TodoShellPage.didChangeAppLifecycleState(resumed)` | 回到前台补发 |

## 5. Android 原生实现

- **数据通道**：`context.filesDir/widget_snapshot.json`。小组件与 App 同进程同 UID，直接可读，无需 ContentProvider。
- **写入**：`MethodChannelWidgetBridge.publish` 在主进程内由 `MainActivity` 收到 JSON 后，先写 `widget_snapshot.json.tmp` 再 `renameTo` 目标文件（原子替换，避免小组件读到半截 JSON），随后对所有 widget id 调用 `AppWidgetManager.notifyAppWidgetViewDataChanged(ids, R.id.widget_list)` 与 `updateAppWidget`。
- **渲染**：`TodoWidgetProvider`（`AppWidgetProvider`）+ `TodoWidgetService`（`RemoteViewsService`）提供可滚动列表；`RemoteViewsFactory.getCount()` 返回 `min(items.length, 8)`，按尺寸截断由布局宽度决定（小号布局最多显示 3 行）。
- **空态 / 异常**：文件不存在、JSON 损坏、`version != 1` 时，列表显示单行占位文案「打开 WTNotes 以更新待办」。
- **点击**：`getViewAt` 为每行设置 `PendingIntent`（`Intent.ACTION_VIEW`，`wtnotes://todo/<id>`，目标 `MainActivity`，`FLAG_ACTIVITY_SINGLE_TOP`）；标题栏点击 `wtnotes://`。
- **清单注册**：`TodoWidgetProvider`（receiver，`APPWIDGET_UPDATE`）+ `TodoWidgetService`（service，`android.permission.BIND_REMOTEVIEWS`）+ `res/xml/widget_todo_info.xml`（`minWidth`/`minHeight`/`updatePeriodMillis=0`/`resizeMode=horizontal|vertical`/`widgetCategory=home_screen`）+ `MainActivity` 的 `ACTION_VIEW` + `data android:scheme="wtnotes"` intent-filter。
- **JSON 解析**：`org.json.JSONObject`（Android 内置），不引入新依赖。

## 6. macOS 原生实现

- **App Group**：`group.com.wtnotes.wtnotes`。主 App 与 extension 的 entitlements 均声明 `com.apple.security.application-groups`。
- **数据通道**：主 App 通过 `FileManager.default.containerURL(forSecurityApplicationGroupIdentifier:)` 取得容器目录；`containerURL` 返回 `nil` 时 `publish` 返回失败并静默降级（不崩溃、不影响主流程）。
- **渲染**：WidgetKit `TimelineProvider` 读取快照，生成单条 `TimelineEntry`（`policy: .never`），仅在 App 主动 `WidgetCenter.shared.reloadAllTimelines()` 时刷新——这与上游规格「App 活跃时主动刷新」一致。
- **尺寸**：`supportedFamilies` 为 `.systemSmall`（3 条）/ `.systemMedium`（5 条）/ `.systemLarge`（8 条）。
- **点击**：`Link(destination: URL(string: "wtnotes://todo/\(id)"))`，macOS 14+ 支持。
- **工程改动**：`macos/Runner.xcodeproj/project.pbxproj` 新增 `RunnerWidget` target（`com.apple.product-type.app-extension`），`MACOSX_DEPLOYMENT_TARGET = 14.0`（WidgetKit 在 macOS 要求 14+，主 App 保持 12.0），`PRODUCT_BUNDLE_IDENTIFIER = com.wtnotes.wtnotes.RunnerWidget`，`SKIP_INSTALL = YES`，加入 Runner 的 `Embed Foundation Extensions` 复制阶段（`dstSubfolderSpec = 13`）与 target 依赖。
- **签名**：沿用项目级 `CODE_SIGN_IDENTITY = "-"`（ad-hoc），与现有 Runner 一致。

## 7. Deep link

- Scheme：`wtnotes://`
- `wtnotes://` → 打开 App（停留在当前页）
- `wtnotes://todo/<id>` → 切到待办页并打开该事项的编辑弹窗

原生侧：

| 平台 | 冷启动 | 运行中 |
|---|---|---|
| Android | `MainActivity.onCreate` 读 `intent.data` | `onNewIntent` |
| macOS | `AppDelegate.application(_:open:)` | 同左 |

原生把链接字符串通过 `EventChannel` 推给 Flutter；冷启动时先缓存，Flutter 侧调用 `initialLink()` 取走。

Flutter 侧解析为纯函数（可单测）：

```dart
class DeepLinkTarget {
  const DeepLinkTarget({this.todoId});
  final String? todoId;   // null 表示仅打开 App
}

DeepLinkTarget? parseDeepLink(String raw);   // 非法链接返回 null
```

消费：`TodoShellPage` 监听链接流，`todoId` 非空时 `setState(() => _index = 0)`，从仓储按 id 取事项后打开编辑弹窗；取不到（已完成 / 已删除）时提示「该事项已不存在」。

## 8. 错误处理与降级

| 场景 | 处理 |
|---|---|
| 快照写入失败（磁盘满、容器不可用、channel 异常） | 静默降级：记为 `Failure` 但不上抛、不弹提示，主流程不受影响（上游规格第 6 节） |
| `containerURL` 返回 `nil`（App Group 不可用） | `publish` 返回 `Failure`，App 正常运转，小组件显示占位文案 |
| 快照文件缺失 / JSON 损坏 | 原生显示占位文案「打开 WTNotes 以更新待办」 |
| `version` 不认识 | 同上，不尝试解析 |
| deep link 指向不存在的事项 | 提示「该事项已不存在」，不崩溃 |
| 非法 deep link 字符串 | `parseDeepLink` 返回 `null`，忽略 |

## 9. 测试与验证策略

**单元测试（纯 Dart，`flutter test`）**

- `WidgetSnapshot.build`：只取活跃待办、按 position 升序、`limit` 截断、`totalPending` / `overdueCount` 不受截断影响、分类映射（含分类已删除 / 无分类）、`dueDate` 格式、逾期判定、JSON 字段与 `version`
- `parseDeepLink`：`wtnotes://`、`wtnotes://todo/<id>`、非法输入、`null` 输入
- `WidgetPublisher`：成功发布返回条数；仓储抛错 → `Failure`；bridge 抛错 → `Failure`（静默降级不外抛）
- `MethodChannelWidgetBridge`：用 `TestDefaultBinaryMessenger` 断言 `publish` 走对 channel 与参数

**Android（编译 + 静态核验）**

- `flutter build apk --debug`
- `aapt2 dump xmltree`：确认 receiver / service / `ACTION_VIEW` scheme / widget-info 资源入包
- `unzip -l`：确认 `res/layout/widget_todo*.xml`、`res/xml/widget_todo_info.xml` 入包

**macOS（编译 + 静态核验，不启动应用）**

- `flutter build macos --debug`
- 确认 `WTNotes.app/Contents/PlugIns/RunnerWidget.appex` 存在
- `codesign -d --entitlements -`：主 App 与 appex 均含 `com.apple.security.application-groups`
- `plutil -p`：主 App `CFBundleURLTypes` 含 `wtnotes` scheme

**手动验收清单**：产出 `docs/acceptance/2026-12-24-widgets-acceptance.md`，覆盖加小组件、数据变更后刷新、deep link 跳转、空态与异常态，由用户抽空逐条点验。

## 10. 已知风险

1. **App Group 在 ad-hoc 签名下可能不可用**：macOS 无 provisioning profile 时 `containerURL` 可能返回 `nil`。本阶段只做编译与静态核验，**不启动应用、不把小组件加到桌面**，因此运行期结论未验证；若不可用，需在阶段 4 用开发者签名解决。
2. **Xcode 工程手工编辑**：`project.pbxproj` 无 `xcodeproj` gem 可用，只能精确文本插入。改动前备份为 `project.pbxproj.bak`，改完立即用 `xcodebuild -list` 与 `flutter build macos --debug` 验证；失败即回滚。
3. **主 App 部署目标 12.0 与 extension 14.0 并存**：extension 单独覆盖 `MACOSX_DEPLOYMENT_TARGET = 14.0`，主 App 不动，低版本系统不会安装该 extension。

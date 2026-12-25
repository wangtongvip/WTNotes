# iOS/macOS 平台适配

<cite>
**本文引用的文件**
- [跨平台待办事项 App 设计文档](file://docs/specs/2026-12-23-todo-app-design.md)
</cite>

## 目录

1. [引言](#引言)
2. [项目结构](#项目结构)
3. [核心组件](#核心组件)
4. [架构总览](#架构总览)
5. [详细组件分析](#详细组件分析)
6. [依赖关系分析](#依赖关系分析)
7. [性能与刷新特性](#性能与刷新特性)
8. [构建、签名与分发](#构建签名与分发)
9. [常见问题与排错](#常见问题与排错)
10. [结论](#结论)

## 引言

本文面向 iOS 与 macOS 平台的适配实现，重点说明以下能力：

- WidgetKit（SwiftUI）小组件的尺寸适配、布局策略与数据展示。
- `flutter_local_notifications` 在 Apple 平台的集成要点，包括通知权限申请、样式定制和点击事件处理。
- App Group 共享存储的使用方式，包括 JSON 快照文件的读写职责划分与沙盒权限要求。
- macOS 特有的 App Sandbox 权限配置与公证流程。
- 构建配置、签名要求和分发注意事项。
- 结合仓库中的设计文档，给出可落地的实施建议、流程图和排错清单。

当前仓库中尚未包含实际的 Swift、Objective-C、Xcode 工程或 Flutter 原生桥接代码，因此本文以设计文档为依据，给出平台适配的完整方案与验收标准。

## 项目结构

根据设计文档，Flutter 侧采用分层架构，平台差异收敛到 `platform` 层；iOS 与 macOS 的原生代码位于各自 `RunnerWidget` 目录，使用 WidgetKit 与 SwiftUI 实现桌面与移动端小组件。

```mermaid
graph TB
Flutter["Flutter 应用<br/>presentation / domain / data"]
Platform["platform 层<br/>通知调度 / 小组件桥接 / 共享存储"]
iOSApp["iOS 应用"]
macOSApp["macOS 应用"]
iOSWidget["iOS RunnerWidget<br/>WidgetKit + SwiftUI"]
macOSWidget["macOS RunnerWidget<br/>WidgetKit + SwiftUI"]
SharedStorage["App Group 共享存储<br/>widget_snapshot"]
Database["SQLite 数据库<br/>todo_items / categories / reminder_schedules"]
Flutter --> Platform
Platform --> iOSApp
Platform --> macOSApp
iOSApp --> iOSWidget
macOSApp --> macOSWidget
iOSApp --> SharedStorage
macOSApp --> SharedStorage
Flutter --> Database
```

**图表来源**
- [跨平台待办事项 App 设计文档:74-97](file://docs/specs/2026-12-23-todo-app-design.md#L74-L97)

**本节来源**
- [跨平台待办事项 App 设计文档:74-97](file://docs/specs/2026-12-23-todo-app-design.md#L74-L97)

## 核心组件

### 小组组件与数据通道

iOS 与 macOS 的小组件统一使用 WidgetKit 与 SwiftUI，并通过 JSON 快照格式 `widget_snapshot` 获取数据。Flutter 是唯一写入方，原生小组件只读不写。

| 维度 | 说明 |
|---|---|
| 内容 | 待办前 N 条，带分类色点与逾期标记 |
| 小号 | 显示 3 条 |
| 中号 | 显示 5 条 |
| 大号 | 显示 8 条 |
| 点击行为 | 通过 deep link 跳转到 App 对应页面 |
| 数据通道 | `widget_snapshot` JSON 快照 |
| 写入方 | Flutter 侧 |
| 读取方 | iOS / macOS WidgetKit 小组件 |

**本节来源**
- [跨平台待办事项 App 设计文档:171-176](file://docs/specs/2026-12-23-todo-app-design.md#L171-L176)

### 通知能力

Apple 平台的通知由 `flutter_local_notifications` 提供，默认每天在设置的时间点触发一次提醒，通知内容动态生成，包含待办数量和前 3 条标题。

| 维度 | 说明 |
|---|---|
| 触发频率 | 每天 09:30 与 14:30 各一次 |
| 内容生成 | 每次数据变更后重排近期提醒 |
| 上限约束 | 远低于 iOS 64 条待发通知上限 |
| 权限流程 | 首次启动引导授权 |
| 拒绝处理 | 设置页提示并提供跳转系统设置的入口 |

**本节来源**
- [跨平台待办事项 App 设计文档:165-170](file://docs/specs/2026-12-23-todo-app-design.md#L165-L170)

### 共享存储与快照

iOS 与 macOS 使用 App Group 共享文件作为小组件的数据通道。JSON 快照仅包含小组件所需字段，避免主应用与小组件直接耦合数据库访问。

| 角色 | 职责 |
|---|---|
| Flutter 主应用 | 查询待办列表、序列化快照、写入 App Group |
| iOS / macOS 小组件 | 从 App Group 读取快照、渲染 UI |
| 失败策略 | 快照写入失败时静默降级，不影响主流程 |

**本节来源**
- [跨平台待办事项 App 设计文档:171-176](file://docs/specs/2026-12-23-todo-app-design.md#L171-L176)
- [跨平台待办事项 App 设计文档:195-201](file://docs/specs/2026-12-23-todo-app-design.md#L195-L201)

## 架构总览

下图展示 Flutter 与 Apple 原生能力之间的交互关系，以及通知、小组件、共享存储的职责边界。

```mermaid
graph TB
subgraph "Flutter 层"
Presentation["界面与状态管理"]
Domain["领域模型与用例"]
Data["sqflite 数据层"]
end
subgraph "Apple 原生层"
Notification["flutter_local_notifications"]
WidgetKit["WidgetKit + SwiftUI"]
AppGroup["App Group 共享存储"]
end
subgraph "系统能力"
SystemNotification["系统通知"]
Timeline["小组件时间线"]
Sandbox["App Sandbox"]
end
Presentation --> Domain
Domain --> Data
Data --> Notification
Data --> WidgetKit
Data --> AppGroup
Notification --> SystemNotification
WidgetKit --> Timeline
AppGroup --> Sandbox
```

**图表来源**
- [跨平台待办事项 App 设计文档:60-97](file://docs/specs/2026-12-23-todo-app-design.md#L60-L97)
- [跨平台待办事项 App 设计文档:185-193](file://docs/specs/2026-12-23-todo-app-design.md#L185-L193)

## 详细组件分析

### WidgetKit 小组件尺寸适配

小组件按小号、中号、大号三种尺寸展示不同数量的待办条目，并统一使用分类色点与逾期标记。

```mermaid
flowchart TD
Start(["小组件渲染入口"]) --> Size{"当前尺寸"}
Size --> |小号| Small["读取 widget_snapshot<br/>取前 3 条"]
Size --> |中号| Medium["读取 widget_snapshot<br/>取前 5 条"]
Size --> |大号| Large["读取 widget_snapshot<br/>取前 8 条"]
Small --> Render["渲染分类色点与逾期标记"]
Medium --> Render
Large --> Render
Render --> Click{"用户点击条目"}
Click --> |是| DeepLink["通过 deep link 打开 App 对应页面"]
Click --> |否| End(["结束"])
DeepLink --> End
```

**图表来源**
- [跨平台待办事项 App 设计文档:171-176](file://docs/specs/2026-12-23-todo-app-design.md#L171-L176)

#### 尺寸与条目数量对照

| 尺寸 | 显示条目数 | 典型用途 |
|---|---|---|
| 小号 | 3 | 快速查看最近待办 |
| 中号 | 5 | 日常任务概览 |
| 大号 | 8 | 完整待办摘要 |

**本节来源**
- [跨平台待办事项 App 设计文档:171-176](file://docs/specs/2026-12-23-todo-app-design.md#L171-L176)

### flutter_local_notifications 在 Apple 平台的集成

通知能力由 `flutter_local_notifications` 提供，Apple 平台需要完成权限申请、样式定制与点击事件处理。

```mermaid
sequenceDiagram
participant User as "用户"
participant App as "Flutter 主应用"
participant Plugin as "flutter_local_notifications"
participant System as "系统通知服务"
participant Widget as "WidgetKit 小组件"
User->>App : 首次启动
App->>Plugin : 请求通知权限
Plugin->>System : 弹出授权对话框
System-->>Plugin : 返回授权结果
Plugin-->>App : 权限状态
App->>Plugin : 注册每日提醒时间
Plugin->>System : 创建本地通知
System-->>User : 显示通知
User->>System : 点击通知
System->>App : 回调 deep link
App->>Widget : 更新小组件时间线
```

**图表来源**
- [跨平台待办事项 App 设计文档:165-170](file://docs/specs/2026-12-23-todo-app-design.md#L165-L170)
- [跨平台待办事项 App 设计文档:177-184](file://docs/specs/2026-12-23-todo-app-design.md#L177-L184)

#### 通知权限与降级策略

| 场景 | 处理方式 |
|---|---|
| 首次启动 | 引导用户授权通知 |
| 用户拒绝 | 设置页提示并提供跳转系统设置入口 |
| Android 12+ 精确闹钟权限缺失 | 降级为近似提醒，不静默失效 |
| iOS 待发通知上限 | 提醒数量远低于 64 条上限，内容可准确生成 |

**本节来源**
- [跨平台待办事项 App 设计文档:165-170](file://docs/specs/2026-12-23-todo-app-design.md#L165-L170)
- [跨平台待办事项 App 设计文档:195-201](file://docs/specs/2026-12-23-todo-app-design.md#L195-L201)

### App Group 共享存储与 JSON 快照

App Group 用于主应用与小组件之间共享 `widget_snapshot` JSON 文件。Flutter 负责写入，iOS 与 macOS 小组件负责读取。

```mermaid
flowchart TD
Change(["数据变更"]) --> Serialize["Flutter 序列化待办快照"]
Serialize --> Write["写入 App Group 共享文件"]
Write --> Success{"写入成功?"}
Success --> |是| Read["小组件读取 snapshot"]
Success --> |否| Fallback["静默降级<br/>保留上次快照或空状态"]
Read --> Display["渲染小组件 UI"]
Fallback --> Display
```

**图表来源**
- [跨平台待办事项 App 设计文档:171-176](file://docs/specs/2026-12-23-todo-app-design.md#L171-L176)
- [跨平台待办事项 App 设计文档:195-201](file://docs/specs/2026-12-23-todo-app-design.md#L195-L201)

#### 共享存储职责矩阵

| 组件 | 权限 | 操作 |
|---|---|---|
| Flutter 主应用 | App Group 写入 | 序列化待办快照、写入共享文件 |
| iOS 小组件 | App Group 读取 | 解析 JSON、渲染 UI |
| macOS 小组件 | App Group 读取 | 解析 JSON、渲染 UI |
| 失败路径 | 无破坏性 | 静默降级，不中断主流程 |

**本节来源**
- [跨平台待办事项 App 设计文档:171-176](file://docs/specs/2026-12-23-todo-app-design.md#L171-L176)
- [跨平台待办事项 App 设计文档:195-201](file://docs/specs/2026-12-23-todo-app-design.md#L195-L201)

### macOS 特有的 App Sandbox 与公证

macOS 需要在开启 App Sandbox 的前提下启用 App Group 权限，并使用 Developer ID 证书签名并完成公证。

| 项目 | 要求 |
|---|---|
| App Sandbox | 开启并授予 App Group 访问权限 |
| 签名 | Developer ID 签名 |
| 公证 | 提交 Apple 公证服务 |
| 产物 | `.dmg` |
| 分发渠道 | TestFlight（iOS）、开发者账号分发（macOS） |

**本节来源**
- [跨平台待办事项 App 设计文档:185-193](file://docs/specs/2026-12-23-todo-app-design.md#L185-L193)
- [跨平台待办事项 App 设计文档:220-228](file://docs/specs/2026-12-23-todo-app-design.md#L220-L228)

## 依赖关系分析

iOS 与 macOS 平台的关键依赖如下：

```mermaid
graph LR
Flutter["Flutter 应用"]
Sqflite["sqflite 数据库"]
Notifications["flutter_local_notifications"]
WidgetKit["WidgetKit + SwiftUI"]
AppGroup["App Group 共享存储"]
Xcode["Xcode 工程"]
Cert["Apple 开发者证书"]
Flutter --> Sqflite
Flutter --> Notifications
Flutter --> WidgetKit
Flutter --> AppGroup
Xcode --> Cert
WidgetKit --> AppGroup
Notifications --> Cert
```

**图表来源**
- [跨平台待办事项 App 设计文档:44-52](file://docs/specs/2026-12-23-todo-app-design.md#L44-L52)
- [跨平台待办事项 App 设计文档:185-193](file://docs/specs/2026-12-23-todo-app-design.md#L185-L193)

**本节来源**
- [跨平台待办事项 App 设计文档:44-52](file://docs/specs/2026-12-23-todo-app-design.md#L44-L52)
- [跨平台待办事项 App 设计文档:185-193](file://docs/specs/2026-12-23-todo-app-design.md#L185-L193)

## 性能与刷新特性

iOS 与 macOS 小组件的刷新机制受系统预算限制，前台时几乎即时，后台时由系统控制。

| 平台 | 刷新方式 | 实际表现 |
|---|---|---|
| iOS | App 活跃时主动 `reloadAllTimelines`；未运行时由系统按预算调度 | 前台几乎即时；后台通常 15 分钟到数小时不等 |
| macOS | 与 iOS 一致 | 前台几乎即时；后台通常 15 分钟到数小时不等 |

**本节来源**
- [跨平台待办事项 App 设计文档:177-184](file://docs/specs/2026-12-23-todo-app-design.md#L177-L184)

## 构建、签名与分发

| 平台 | 产物 | 签名与分发 |
|---|---|---|
| macOS | `.dmg` | Developer ID 签名 + 公证 |
| iOS | `.ipa` | ad-hoc 或 TestFlight |
| 环境要求 | Xcode、Apple 开发者账号 | 本机可行 |

**本节来源**
- [跨平台待办事项 App 设计文档:220-228](file://docs/specs/2026-12-23-todo-app-design.md#L220-L228)

## 常见问题与排错

| 问题 | 排查方向 | 处理建议 |
|---|---|---|
| 小组件数据不更新 | 检查 App Group 权限与快照写入路径 | 确认 Flutter 写入成功；小组件只读不写 |
| 通知未触发 | 检查通知权限与定时提醒注册 | 首次启动引导授权；被拒绝时跳转系统设置 |
| macOS 无法访问共享文件 | 检查 App Sandbox 与 App Group 权限 | 开启 Sandbox 并授予 App Group 访问 |
| 小组件崩溃或空白 | 检查 JSON 快照格式与版本号 | 快照写入失败时静默降级 |
| 导入备份失败 | 校验格式与版本号 | 校验失败则完全不改动现有数据 |

**本节来源**
- [跨平台待办事项 App 设计文档:195-201](file://docs/specs/2026-12-23-todo-app-design.md#L195-L201)

## 结论

iOS 与 macOS 的平台适配围绕三个关键点展开：

- WidgetKit 小组件按尺寸展示不同数量的待办条目，并通过 `widget_snapshot` JSON 快照与 Flutter 主应用解耦。
- `flutter_local_notifications` 负责通知权限、样式与点击事件，配合系统预算实现前台近实时、后台受控的刷新体验。
- App Group 共享存储承担主应用与小组件的数据通道，macOS 需在 App Sandbox 下开启相应权限，并使用 Developer ID 签名与公证完成分发。

按照本文的结构化方案推进，可在保证数据一致性、权限合规与用户体验的前提下，完成 iOS 与 macOS 的首期交付。
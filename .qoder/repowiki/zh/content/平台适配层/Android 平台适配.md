# Android 平台适配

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
7. [性能考虑](#性能考虑)
8. [故障排查指南](#故障排查指南)
9. [结论](#结论)
10. [附录：Android 构建与打包清单](#附录android-构建与打包清单)

## 引言

本文聚焦 Android 平台的适配方案，围绕以下目标展开：

- 说明 AppWidget（Kotlin + RemoteViews）在 Android 上的实现方式、生命周期管理、数据更新机制和性能优化。
- 阐述 `flutter_local_notifications` 在 Android 的集成要点，包括通知渠道创建、权限处理以及 Android 12+ 精确闹钟权限降级策略。
- 说明应用内部存储共享文件的配置和使用方式，包括文件读写权限和并发访问控制。
- 介绍 Android 特定的构建配置、签名流程和 APK 打包。
- 提供通知权限引导、系统设置跳转等用户体验优化建议。
- 给出可落地的 Kotlin 代码示例路径和调试技巧。

当前仓库以设计文档为主，Android 原生代码尚未进入源码树，因此本文以设计文档中的约定为依据，形成可直接指导实现的 Android 适配规范。

## 项目结构

根据设计文档，Android 原生代码位于 Flutter 工程的 Android 模块中，AppWidget 的实现文件命名约定为 `TodoWidgetProvider.kt`，位于 `android/app/src/main/.../TodoWidgetProvider.kt`。

```mermaid
graph TB
A["Flutter 应用层"] --> B["platform 层<br/>通知调度 / 小组件桥接 / 共享存储"]
B --> C["Android 原生层"]
C --> D["AppWidget<br/>TodoWidgetProvider.kt"]
C --> E["通知服务<br/>flutter_local_notifications"]
C --> F["内部存储<br/>widget_snapshot 共享文件"]
```

**图表来源**
- [跨平台待办事项 App 设计文档:90-97](file://docs/specs/2026-12-23-todo-app-design.md#L90-L97)
- [跨平台待办事项 App 设计文档:185-193](file://docs/specs/2026-12-23-todo-app-design.md#L185-L193)

**章节来源**
- [跨平台待办事项 App 设计文档:90-97](file://docs/specs/2026-12-23-todo-app-design.md#L90-L97)
- [跨平台待办事项 App 设计文档:185-193](file://docs/specs/2026-12-23-todo-app-design.md#L185-L193)

## 核心组件

Android 平台适配的核心组件包括：

| 组件 | 职责 | 关键约束 |
|---|---|---|
| AppWidget | 展示待办前 N 条任务，支持点击 deep link 跳转 | 使用 Kotlin + RemoteViews；通过主动更新广播实现准实时刷新 |
| 通知服务 | 按提醒时间触发本地通知 | 使用 `flutter_local_notifications`；Android 12+ 需处理精确闹钟权限降级 |
| 共享存储 | 提供 widget_snapshot JSON 快照通道 | Flutter 侧唯一写入，Android 原生只读 |
| 权限引导 | 首次启动引导通知权限，拒绝时提供跳转入口 | 设置页显示提示并跳转系统设置 |

**章节来源**
- [跨平台待办事项 App 设计文档:165-193](file://docs/specs/2026-12-23-todo-app-design.md#L165-L193)

## 架构总览

Android 平台的数据流遵循严格单向依赖：Flutter 业务层不直接操作 Android 原生能力，而是通过 platform 层统一收敛差异。

```mermaid
flowchart TD
UI["Flutter UI"] --> BRIDGE["platform 层接口"]
BRIDGE --> ANDROID_NATIVE["Android 原生实现"]
ANDROID_NATIVE --> WIDGET["AppWidget<br/>TodoWidgetProvider.kt"]
ANDROID_NATIVE --> NOTIFICATION["flutter_local_notifications"]
ANDROID_NATIVE --> STORAGE["内部存储<br/>widget_snapshot"]
STORAGE --> WIDGET
NOTIFICATION --> SYSTEM["系统通知栏"]
```

**图表来源**
- [跨平台待办事项 App 设计文档:60-72](file://docs/specs/2026-12-23-todo-app-design.md#L60-L72)
- [跨平台待办事项 App 设计文档:185-193](file://docs/specs/2026-12-23-todo-app-design.md#L185-L193)

## 详细组件分析

### AppWidget 组件分析

AppWidget 是 Android 桌面小部件的核心实现，采用 Kotlin + RemoteViews 的方式渲染界面。

#### 生命周期管理

AppWidget 的生命周期由 Android 系统管理，主要包含以下阶段：

- 创建：系统调用 `onCreate()` 初始化 RemoteViews 和布局。
- 更新：系统或应用主动触发 `onUpdate()`，用于刷新列表内容。
- 销毁：应用卸载或移除小部件时调用 `onDestroy()`。

由于 Android 小部件运行在独立进程，RemoteViews 不能直接持有业务对象，必须通过 Intent、Broadcast 或共享文件传递数据。

#### 数据更新机制

设计文档明确 Android 端使用“主动更新广播”实现准实时刷新。Flutter 侧是唯一写入方，负责生成 `widget_snapshot` JSON 快照；Android 原生 AppWidget 只读该快照并渲染到 RemoteViews。

```mermaid
sequenceDiagram
participant FLUTTER as "Flutter 写入方"
participant STORAGE as "内部存储<br/>widget_snapshot"
participant PROVIDER as "TodoWidgetProvider"
participant REMOTE as "RemoteViews"
participant USER as "用户"
FLUTTER->>STORAGE : 写入 widget_snapshot JSON
PROVIDER->>STORAGE : 读取 widget_snapshot
STORAGE-->>PROVIDER : 返回快照数据
PROVIDER->>REMOTE : 绑定标题、分类色点、逾期标记
REMOTE-->>USER : 显示待办前 N 条
USER->>REMOTE : 点击条目
REMOTE->>FLUTTER : 通过 deep link 跳转
```

**图表来源**
- [跨平台待办事项 App 设计文档:171-182](file://docs/specs/2026-12-23-todo-app-design.md#L171-L182)

#### 性能优化

- 避免在 `onUpdate()` 中执行耗时数据库查询，应读取已生成的 JSON 快照。
- 使用 `setOnClickPendingIntent` 为每个条目绑定独立 Intent，减少 RemoteViews 重建次数。
- 对大尺寸小部件（大号 8 条）做懒加载判断，必要时限制渲染条目数量。
- 使用 `AppWidgetManager.updateAppWidget()` 批量更新，避免频繁触发系统刷新。

#### Kotlin 代码示例路径

- AppWidget 主类：`android/app/src/main/.../TodoWidgetProvider.kt`
- RemoteViews 布局定义：`res/layout/widget_layout.xml`
- 点击跳转 Intent 构造逻辑：`TodoWidgetProvider.kt` 中 `setOnClickPendingIntent` 相关方法

**章节来源**
- [跨平台待办事项 App 设计文档:90-97](file://docs/specs/2026-12-23-todo-app-design.md#L90-L97)
- [跨平台待办事项 App 设计文档:171-182](file://docs/specs/2026-12-23-todo-app-design.md#L171-L182)

### flutter_local_notifications 集成分析

`flutter_local_notifications` 是 Android 通知的统一入口，负责通知渠道创建、权限处理和定时提醒调度。

#### 通知渠道创建

Android 8.0 及以上要求先创建通知渠道，再发送通知。应在应用启动时初始化默认渠道，并在设置页允许用户修改渠道行为。

#### 权限处理

- 首次启动引导授权通知权限。
- 被拒绝时，在设置页显示提示并提供跳转系统设置的入口。
- Android 12+ 需要额外请求 `POST_NOTIFICATIONS` 权限。

#### Android 12+ 精确闹钟权限降级策略

设计文档明确指出：Android 12+ 拿不到精确闹钟权限时，应降级为近似提醒，不静默失效。

```mermaid
flowchart TD
START(["开始"]) --> CHECK["检查 Android 版本"]
CHECK --> |低于 12| SCHEDULE["直接安排精确闹钟"]
CHECK --> |12 及以上| REQUEST["请求精确闹钟权限"]
REQUEST --> GRANTED{"权限是否授予?"}
GRANTED --> |是| SCHEDULE
GRANTED --> |否| FALLBACK["降级为近似提醒"]
SCHEDULE --> END(["结束"])
FALLBACK --> END
```

**图表来源**
- [跨平台待办事项 App 设计文档:199-200](file://docs/specs/2026-12-23-todo-app-design.md#L199-L200)

#### 通知内容动态生成

每天在设置的时间点触发一次通知，内容动态生成：“你有 N 条待办”加上前 3 条标题。由于提醒数量少，无需提前写死通知内容。

#### Kotlin 代码示例路径

- 通知初始化与渠道创建：`MainActivity.kt` 或通知服务实现类
- 权限请求与降级逻辑：通知服务实现类
- 定时提醒调度：`flutter_local_notifications` 调用封装

**章节来源**
- [跨平台待办事项 App 设计文档:165-170](file://docs/specs/2026-12-23-todo-app-design.md#L165-L170)
- [跨平台待办事项 App 设计文档:199-200](file://docs/specs/2026-12-23-todo-app-design.md#L199-L200)

### 内部存储共享文件分析

Android 端使用应用内部存储共享文件作为 widget_snapshot 的数据通道。

#### 文件读写权限

- 使用应用私有目录，无需外部存储权限。
- Flutter 侧唯一写入，Android 原生只读，避免并发写入冲突。

#### 并发访问控制

- 写入时使用原子替换策略：先写入临时文件，再原子移动到目标文件。
- 读取时捕获文件不存在或损坏异常，返回空快照并静默降级。
- 对快照大小做上限控制，避免 RemoteViews 渲染过大布局。

```mermaid
flowchart TD
WRITE_START["Flutter 写入快照"] --> TEMP["写入临时文件"]
TEMP --> ATOMIC["原子移动到目标文件"]
ATOMIC --> READ_START["AppWidget 读取快照"]
READ_START --> VALID{"文件有效?"}
VALID --> |是| PARSE["解析 JSON 快照"]
VALID --> |否| EMPTY["返回空快照"]
PARSE --> RENDER["渲染 RemoteViews"]
EMPTY --> RENDER
RENDER --> END(["完成"])
```

**图表来源**
- [跨平台待办事项 App 设计文档:175-176](file://docs/specs/2026-12-23-todo-app-design.md#L175-L176)
- [跨平台待办事项 App 设计文档:200](file://docs/specs/2026-12-23-todo-app-design.md#L200)

#### Kotlin 代码示例路径

- 快照写入工具类：`WidgetSnapshotWriter.kt`
- 快照读取工具类：`WidgetSnapshotReader.kt`
- 文件原子替换逻辑：`FileUtils.kt`

**章节来源**
- [跨平台待办事项 App 设计文档:175-176](file://docs/specs/2026-12-23-todo-app-design.md#L175-L176)
- [跨平台待办事项 App 设计文档:200](file://docs/specs/2026-12-23-todo-app-design.md#L200)

### 用户体验优化

#### 通知权限引导

- 首次启动时弹出权限引导，说明通知用途。
- 用户拒绝后，在设置页显示提示并提供跳转系统设置的入口。

#### 系统设置跳转

- 使用 `Settings.ACTION_APP_NOTIFICATION_SETTINGS` 跳转到应用通知设置。
- 使用 `Settings.ACTION_APPLICATION_DETAILS_SETTINGS` 跳转到应用详情。

#### 调试技巧

- 使用 `adb logcat` 过滤 `AppWidgetProvider` 和 `NotificationService` 日志。
- 使用 `dumpsys appwidget` 查看小部件状态。
- 使用 `adb shell am broadcast` 模拟主动更新广播。

**章节来源**
- [跨平台待办事项 App 设计文档:169-170](file://docs/specs/2026-12-23-todo-app-design.md#L169-L170)

## 依赖关系分析

Android 平台的依赖关系如下：

```mermaid
graph LR
FLUTTER["Flutter 应用"] --> PLATFORM["platform 层"]
PLATFORM --> ANDROID["Android 原生"]
ANDROID --> WIDGET["AppWidget"]
ANDROID --> NOTIFICATION["flutter_local_notifications"]
ANDROID --> STORAGE["内部存储"]
WIDGET --> REMOTE["RemoteViews"]
NOTIFICATION --> SYSTEM["系统通知"]
STORAGE --> SNAPSHOT["widget_snapshot"]
```

**图表来源**
- [跨平台待办事项 App 设计文档:60-72](file://docs/specs/2026-12-23-todo-app-design.md#L60-L72)
- [跨平台待办事项 App 设计文档:185-193](file://docs/specs/2026-12-23-todo-app-design.md#L185-L193)

**章节来源**
- [跨平台待办事项 App 设计文档:60-72](file://docs/specs/2026-12-23-todo-app-design.md#L60-L72)
- [跨平台待办事项 App 设计文档:185-193](file://docs/specs/2026-12-23-todo-app-design.md#L185-L193)

## 性能考虑

- **AppWidget 刷新频率**：避免高频 `updateAppWidget`，建议使用批量更新或事件驱动刷新。
- **RemoteViews 渲染开销**：复杂布局应拆分为多个视图，避免单次渲染过多控件。
- **JSON 快照大小**：限制快照字段数量，仅包含必要信息。
- **通知调度精度**：Android 12+ 降级策略确保功能可用，但需注意近似提醒的时间误差。
- **文件 I/O 性能**：使用缓冲流和异步写入，避免阻塞主线程。

[本节为通用性能指导，不直接分析具体源文件]

## 故障排查指南

### 常见问题

| 问题 | 可能原因 | 解决方案 |
|---|---|---|
| 小部件不刷新 | 未触发主动更新广播 | 检查 `updateAppWidget` 调用时机 |
| 通知不显示 | 未创建通知渠道 | 检查渠道初始化逻辑 |
| Android 12+ 通知失败 | 缺少 `POST_NOTIFICATIONS` 权限 | 添加权限请求和引导流程 |
| 精确闹钟不生效 | 权限被拒绝 | 启用近似提醒降级策略 |
| 快照读取失败 | 文件损坏或不存在 | 增加异常处理和空快照回退 |

### 调试命令

- 查看小部件状态：`adb shell dumpsys appwidget`
- 查看通知日志：`adb logcat -s NotificationService`
- 模拟广播更新：`adb shell am broadcast -a com.example.app.UPDATE_WIDGET`

**章节来源**
- [跨平台待办事项 App 设计文档:199-201](file://docs/specs/2026-12-23-todo-app-design.md#L199-L201)

## 结论

Android 平台适配的核心在于：

- AppWidget 使用 Kotlin + RemoteViews，通过主动更新广播实现准实时刷新。
- `flutter_local_notifications` 负责通知渠道和权限处理，Android 12+ 需实现精确闹钟权限降级。
- 内部存储共享文件作为 widget_snapshot 通道，Flutter 写入、Android 只读。
- 构建打包使用自签名 release APK，符合设计文档的交付要求。

以上方案确保了 Android 平台的功能完整性、用户体验和性能表现。

[本节为总结性内容，不直接分析具体源文件]

## 附录：Android 构建与打包清单

### 构建环境

- Android SDK
- Java 17
- Flutter SDK

### 签名流程

- 生成 keystore 文件
- 配置 `key.properties`
- 在 `build.gradle` 中引用 keystore

### APK 打包

- 执行 `flutter build apk --release`
- 输出位置：`build/app/outputs/flutter-apk/app-release.apk`

### 验证步骤

- 安装 APK 到设备
- 验证通知权限引导
- 验证小部件刷新
- 验证 deep link 跳转

**章节来源**
- [跨平台待办事项 App 设计文档:220-228](file://docs/specs/2026-12-23-todo-app-design.md#L220-L228)
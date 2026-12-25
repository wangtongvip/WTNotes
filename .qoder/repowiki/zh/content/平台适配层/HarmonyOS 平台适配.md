# HarmonyOS 平台适配

<cite>
**本文档引用的文件**
- [跨平台待办事项 App 设计文档](file://docs/specs/2026-12-23-todo-app-design.md)
- [阶段 1A：领域层与数据层 实施计划](file://docs/plans/2026-12-23-stage1a-data-layer.md)
</cite>

## 目录
1. [简介](#简介)
2. [项目结构](#项目结构)
3. [核心组件](#核心组件)
4. [架构总览](#架构总览)
5. [详细组件分析](#详细组件分析)
6. [依赖关系分析](#依赖关系分析)
7. [性能考量](#性能考量)
8. [故障排查指南](#故障排查指南)
9. [结论](#结论)
10. [附录](#附录)

## 简介
本文件聚焦 HarmonyOS 平台适配，围绕 ArkTS 服务卡片、自写桥接通知服务、formManager.updateForm 刷新策略、OpenHarmony SIG Flutter Fork 配置、应用内共享文件、DevEco Studio 环境、HAP 签名与部署等主题进行系统化说明。内容基于仓库中的设计文档与实施计划，结合鸿蒙端特有实现路径给出可操作的指导。

## 项目结构
当前仓库以文档为主，包含跨平台设计与阶段实施计划。Flutter 工程骨架、原生代码（含 ohos）与 ArkTS 服务卡片尚未在仓库中落地，但设计文档已明确其位置与职责边界。

```mermaid
graph TB
A["Flutter 工程<br/>lib / test"] --> B["domain 层<br/>实体、用例、Repository 接口"]
B --> C["data 层<br/>sqflite DAO、Mapper"]
C --> D["platform 层<br/>通知调度 / 小组件桥接 / 共享存储"]
D --> E["ohos 原生<br/>ArkTS 服务卡片"]
D --> F["Android / iOS / macOS / Windows 原生"]
```

图表来源
- [跨平台待办事项 App 设计文档:60-98](file://docs/specs/2026-12-23-todo-app-design.md#L60-L98)

章节来源
- [跨平台待办事项 App 设计文档:60-98](file://docs/specs/2026-12-23-todo-app-design.md#L60-L98)

## 核心组件
- ArkTS 服务卡片
  - 负责桌面小组件展示待办前 N 条，带分类色点与逾期标记；点击通过 deep link 跳转至 App 对应页面。
  - 数据通道为统一 JSON 快照 widget_snapshot，Flutter 侧唯一写入，各端原生只读。
  - 刷新机制使用 formManager.updateForm 配合系统定时刷新，达到准实时效果。
- 自写桥接通知服务
  - 针对鸿蒙端，flutter_local_notifications 无官方支持，需自写桥接对接系统通知 API。
  - 首次启动引导授权；被拒绝时在设置页提示并提供跳转系统设置的入口。
- formManager.updateForm 与定时刷新
  - 鸿蒙端采用主动更新 + 系统定时刷新组合，保证前台近实时、后台受系统预算控制。
- OpenHarmony SIG Flutter Fork
  - 使用 openharmony-sig/flutter_flutter（3.22.0-ohos），与官方上游不共存时需统一 fork。
- 应用内共享文件
  - 鸿蒙端使用应用内共享文件作为 widget_snapshot 通道，Flutter 写入、ArkTS 读取。
- DevEco Studio 与 HAP 包
  - 本机具备 DevEco Studio，构建产物为 .hap，使用开发者证书签名后安装验证。

章节来源
- [跨平台待办事项 App 设计文档:171-194](file://docs/specs/2026-12-23-todo-app-design.md#L171-L194)
- [跨平台待办事项 App 设计文档:220-231](file://docs/specs/2026-12-23-todo-app-design.md#L220-L231)

## 架构总览
严格单向依赖：presentation → domain → data → platform。平台差异收敛于 platform 层，鸿蒙端在 platform 层提供通知调度、小组件桥接与共享存储的具体实现。

```mermaid
graph TB
subgraph "Flutter 应用"
P["presentation<br/>UI + Riverpod"]
D["domain<br/>实体、用例、Repository 接口"]
L["data<br/>sqflite DAO、Mapper"]
PL["platform<br/>通知 / 小组件 / 共享存储"]
end
subgraph "鸿蒙原生"
OHOS_NOTIFY["通知桥接<br/>系统通知 API"]
OHOS_WIDGET["ArkTS 服务卡片<br/>formManager.updateForm"]
OHOS_SHARE["应用内共享文件<br/>widget_snapshot"]
end
P --> D --> L --> PL
PL --> OHOS_NOTIFY
PL --> OHOS_WIDGET
PL --> OHOS_SHARE
```

图表来源
- [跨平台待办事项 App 设计文档:60-98](file://docs/specs/2026-12-23-todo-app-design.md#L60-L98)
- [跨平台待办事项 App 设计文档:171-194](file://docs/specs/2026-12-23-todo-app-design.md#L171-L194)

## 详细组件分析

### ArkTS 服务卡片
- 生命周期管理
  - 卡片创建时读取 widget_snapshot 并渲染；数据变更由 Flutter 写入共享文件，调用 formManager.updateForm 触发刷新。
  - 卡片销毁时释放资源，避免后台常驻导致耗电。
- 数据绑定与刷新
  - widget_snapshot 仅包含前 N 条待办所需字段，Flutter 是唯一写入方，ArkTS 只读。
  - 刷新策略：前台主动 updateForm，后台由系统定时刷新，整体表现为准实时。
- 交互
  - 点击条目通过 deep link 跳转到 App 对应页面。

```mermaid
sequenceDiagram
participant App as "Flutter 应用"
participant Share as "应用内共享文件"
participant Widget as "ArkTS 服务卡片"
participant FM as "formManager"
App->>Share : "写入 widget_snapshot"
App->>FM : "updateForm(卡片ID)"
FM-->>Widget : "触发刷新"
Widget->>Share : "读取 widget_snapshot"
Widget-->>App : "deep link 跳转"
```

图表来源
- [跨平台待办事项 App 设计文档:171-194](file://docs/specs/2026-12-23-todo-app-design.md#L171-L194)

章节来源
- [跨平台待办事项 App 设计文档:171-194](file://docs/specs/2026-12-23-todo-app-design.md#L171-L194)

### 自写桥接的通知服务
- 目标
  - 在鸿蒙端对接系统通知 API，弥补 flutter_local_notifications 未覆盖的缺口。
- 权限处理
  - 首次启动引导授权；若用户拒绝，在设置页显示提示并提供跳转系统设置的入口。
- 提醒调度
  - 每天在设置的时间点触发一次，通知内容动态生成“你有 N 条待办”+ 前 3 条标题。
  - 数据变更后重排近期所有待触发的提醒（今天与次日），数量少且远低于系统上限。

```mermaid
flowchart TD
Start(["启动或数据变更"]) --> CheckPerm{"是否已授权?"}
CheckPerm --> |否| Guide["引导授权"]
Guide --> PermOK{"授权成功?"}
PermOK --> |否| SettingsHint["设置页提示并跳转系统设置"]
PermOK --> |是| Schedule["计算今日与明日待触发提醒"]
CheckPerm --> |是| Schedule
Schedule --> BuildMsg["动态生成通知内容"]
BuildMsg --> PostNotify["调用系统通知 API"]
PostNotify --> End(["完成"])
SettingsHint --> End
```

图表来源
- [跨平台待办事项 App 设计文档:165-170](file://docs/specs/2026-12-23-todo-app-design.md#L165-L170)

章节来源
- [跨平台待办事项 App 设计文档:165-170](file://docs/specs/2026-12-23-todo-app-design.md#L165-L170)

### formManager.updateForm 的使用方式与定时刷新策略
- 使用方式
  - Flutter 侧写入 widget_snapshot 后调用 formManager.updateForm 指定卡片 ID，触发 ArkTS 侧刷新。
- 定时刷新策略
  - 鸿蒙端采用“主动更新 + 系统定时刷新”，前台几乎即时，后台由系统按预算调度，整体为准实时。
- 与其他平台对比
  - Android 主动更新广播；iOS/macOS 在前台 reloadAllTimelines，后台由系统控制；Windows 二期实现。

```mermaid
flowchart TD
A["Flutter 写入 widget_snapshot"] --> B["调用 formManager.updateForm"]
B --> C{"前台还是后台?"}
C --> |前台| D["立即刷新卡片"]
C --> |后台| E["系统定时刷新"]
D --> F["ArkTS 读取快照并渲染"]
E --> F
```

图表来源
- [跨平台待办事项 App 设计文档:177-184](file://docs/specs/2026-12-23-todo-app-design.md#L177-L184)

章节来源
- [跨平台待办事项 App 设计文档:177-184](file://docs/specs/2026-12-23-todo-app-design.md#L177-L184)

### OpenHarmony SIG Flutter Fork 的特殊配置与依赖管理
- SDK 选择
  - 使用 openharmony-sig/flutter_flutter（3.22.0-ohos），因为官方上游未提供鸿蒙支持。
- 共存问题
  - 官方 Flutter 与 SIG fork 可能无法共存，搭建时验证；无法共存则统一使用 SIG fork。
- 依赖影响
  - 插件覆盖不全时，平台能力一律走接口隔离，鸿蒙端单独实现，缺口可控。

章节来源
- [跨平台待办事项 App 设计文档:44-58](file://docs/specs/2026-12-23-todo-app-design.md#L44-L58)

### 应用内共享文件的配置和使用
- 通道格式
  - widget_snapshot 为统一 JSON 快照，仅包含前 N 条待办所需字段。
- 读写约定
  - Flutter 侧是唯一写入方；各端原生小组件只读不写。
- 鸿蒙端
  - 使用应用内共享文件作为 widget_snapshot 通道，确保卡片与主进程数据一致。

章节来源
- [跨平台待办事项 App 设计文档:171-194](file://docs/specs/2026-12-23-todo-app-design.md#L171-L194)

### DevEco Studio 环境配置、HAP 包签名和部署流程
- 环境现状
  - 本机已具备 DevEco Studio；缺失 Flutter SDK 与鸿蒙版 Flutter fork。
- 构建产物
  - 鸿蒙端产物为 .hap，使用开发者证书签名后安装验证。
- 部署流程
  - 在 DevEco Studio 中配置签名信息，构建 HAP，连接设备或模拟器进行安装与手动验收。

章节来源
- [跨平台待办事项 App 设计文档:220-231](file://docs/specs/2026-12-23-todo-app-design.md#L220-L231)
- [跨平台待办事项 App 设计文档:243-248](file://docs/specs/2026-12-23-todo-app-design.md#L243-L248)

### ArkTS 代码示例与鸿蒙特有的问题解决方案
- 代码示例
  - 当前仓库未包含 ArkTS 源码，示例将在后续阶段落地到 ohos/entry/src/main/ets/widget。
- 常见问题与解决
  - 插件覆盖不全：通过 platform 层接口隔离，鸿蒙端单独实现。
  - 数据库适配：优先 sqflite；若 ohos 版本不可用，替换为 SIG 适配的 SQLite 插件，业务层不受影响。
  - 小组件快照写入失败：静默降级，不影响主流程。

章节来源
- [跨平台待办事项 App 设计文档:54-59](file://docs/specs/2026-12-23-todo-app-design.md#L54-L59)
- [跨平台待办事项 App 设计文档:195-201](file://docs/specs/2026-12-23-todo-app-design.md#L195-L201)

## 依赖关系分析
- 平台差异收敛于 platform 层，鸿蒙端在 platform 层提供通知、小组件与共享存储的实现。
- 通知与小组件均依赖系统能力，需处理权限与刷新预算限制。
- 数据层通过 DAO 访问 SQLite，测试使用内存数据库，不依赖平台通道。

```mermaid
graph LR
UI["Flutter UI"] --> Repo["Repository 接口"]
Repo --> DAO["sqflite DAO"]
Repo --> Plat["platform 层"]
Plat --> Notify["通知桥接"]
Plat --> Widget["小组件桥接"]
Plat --> Share["共享文件"]
```

图表来源
- [跨平台待办事项 App 设计文档:60-98](file://docs/specs/2026-12-23-todo-app-design.md#L60-L98)

章节来源
- [跨平台待办事项 App 设计文档:60-98](file://docs/specs/2026-12-23-todo-app-design.md#L60-L98)

## 性能考量
- 提醒调度
  - 数据变更后重排近期提醒，数量少，远低于系统待发通知上限，内容准确而不必提前写死。
- 小组件刷新
  - 前台主动 updateForm，后台系统定时刷新，平衡实时性与系统预算。
- 数据库事务
  - 每次写入在同一事务内写业务表与 change_log，保证一致性。
- 排序算法
  - position 稀疏步长，相邻间隔小于 1 时整体重排，避免频繁重写全表。

章节来源
- [跨平台待办事项 App 设计文档:127-132](file://docs/specs/2026-12-23-todo-app-design.md#L127-L132)
- [跨平台待办事项 App 设计文档:165-170](file://docs/specs/2026-12-23-todo-app-design.md#L165-L170)
- [跨平台待办事项 App 设计文档:177-184](file://docs/specs/2026-12-23-todo-app-design.md#L177-L184)

## 故障排查指南
- 通知权限被拒
  - 设置页显示提示并提供跳转系统设置的入口，引导用户重新授权。
- 小组件快照写入失败
  - 静默降级，不影响主流程；检查共享文件路径与权限。
- 数据库迁移失败
  - schemaVersion 与迁移脚本保障升级不丢数据；回滚到上一版本并检查迁移脚本。
- 导入备份校验失败
  - 先校验格式与版本号，失败则完全不改动现有数据。

章节来源
- [跨平台待办事项 App 设计文档:195-201](file://docs/specs/2026-12-23-todo-app-design.md#L195-L201)

## 结论
HarmonyOS 平台适配的关键在于：通过 platform 层隔离平台差异，ArkTS 服务卡片与自写桥接通知服务补齐鸿蒙端能力缺口，formManager.updateForm 与系统定时刷新达成准实时体验，应用内共享文件确保小组件数据一致性。配合 DevEco Studio 与 HAP 签名流程，可在本机完成构建与安装验证。

## 附录
- 环境准备
  - 已具备：Xcode、Android SDK、Java 17、CocoaPods、DevEco Studio、Node、Homebrew、Python。
  - 缺失：Flutter SDK、鸿蒙版 Flutter fork。
- 构建与交付
  - 鸿蒙端产物为 .hap，使用开发者证书签名；本机可行。

章节来源
- [跨平台待办事项 App 设计文档:220-231](file://docs/specs/2026-12-23-todo-app-design.md#L220-L231)
- [跨平台待办事项 App 设计文档:243-248](file://docs/specs/2026-12-23-todo-app-design.md#L243-L248)
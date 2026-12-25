# Windows 平台适配

<cite>
**本文档引用的文件**
- [跨平台待办事项 App 设计文档](file://docs/specs/2026-12-23-todo-app-design.md)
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
本章节面向 Windows 桌面端，围绕 flutter_local_notifications 的集成与限制、Windows 桌面应用配置、GitHub Actions CI/CD 流水线、打包分发（.exe 与 .msix）、交叉编译限制与替代方案，以及调试技巧与常见问题进行系统化说明。该文档基于仓库中的跨平台设计文档中关于通知、构建交付与环境现状的描述，聚焦 Windows 端的实现要点与约束。

## 项目结构
当前仓库以设计文档为主，尚未包含 Flutter 工程源码或 Windows 原生代码。Windows 相关能力在“platform”层通过接口隔离收敛，具体实现由各平台补齐；Windows 的通知能力使用 flutter_local_notifications，小组件在 Windows 端延后到二期。

```mermaid
graph TB
subgraph "业务层"
PRE["presentation<br/>Flutter UI + Riverpod"]
DOM["domain<br/>实体、用例、Repository 接口"]
DAT["data<br/>sqflite 实现、DAO、Mapper"]
end
subgraph "平台层"
PLAT["platform<br/>通知调度 / 小组件桥接 / 共享存储"]
WIN["Windows 实现<br/>flutter_local_notifications"]
end
PRE --> DOM
DOM --> DAT
DAT --> PLAT
PLAT --> WIN
```

[此图为概念性结构示意，不直接映射具体源文件]

## 核心组件
- 通知能力：Windows 端使用 flutter_local_notifications 提供系统通知能力，用于提醒调度触发后的用户提示。
- 平台隔离：通知调度逻辑在 platform 层抽象，Windows 端仅负责本地实现，避免业务层耦合平台差异。
- 小组件：Windows 桌面小组件不在首期范围内，后续再行接入。

本节内容对应设计文档中对通知选型、平台层职责与 Windows 端能力的描述。

**章节来源**
- [跨平台待办事项 App 设计文档:32-58](file://docs/specs/2026-12-23-todo-app-design.md#L32-L58)
- [跨平台待办事项 App 设计文档:60-98](file://docs/specs/2026-12-23-todo-app-design.md#L60-L98)
- [跨平台待办事项 App 设计文档:185-194](file://docs/specs/2026-12-23-todo-app-design.md#L185-L194)

## 架构总览
Windows 端在整体架构中承担“平台实现”的角色，通知能力通过 flutter_local_notifications 与系统通知系统集成；提醒调度由上层统一驱动，Windows 端只负责本地呈现。

```mermaid
sequenceDiagram
participant APP as "Flutter 应用"
participant PLAT as "platform 通知调度"
participant WIN as "Windows 实现"
participant FLUT as "flutter_local_notifications"
participant SYS as "Windows 系统通知"
APP->>PLAT : 请求触发提醒
PLAT->>WIN : 调用平台通知接口
WIN->>FLUT : 注册/发送通知
FLUT->>SYS : 提交系统通知
SYS-->>APP : 用户可见通知
```

[此图为概念性流程示意，不直接映射具体源文件]

## 详细组件分析

### Windows 通知集成与限制
- 集成方式：Windows 端通过 flutter_local_notifications 对接系统通知，用于每日定时提醒等场景。
- 能力边界：Windows 桌面小组件不在首期范围，通知能力优先保障提醒触达。
- 权限与体验：首次启动需引导授权；被拒绝时应在设置页给出提示并提供跳转系统设置的入口。

```mermaid
flowchart TD
Start(["应用启动"]) --> CheckPerm{"是否已授权通知?"}
CheckPerm --> |否| Guide["引导用户授权"]
CheckPerm --> |是| Ready["通知可用"]
Guide --> UserChoice{"用户选择"}
UserChoice --> |同意| Ready
UserChoice --> |拒绝| SettingsHint["设置页提示并引导跳转系统设置"]
Ready --> Schedule["按设置时间触发提醒"]
Schedule --> Notify["通过 flutter_local_notifications 发送通知"]
Notify --> End(["完成"])
SettingsHint --> End
```

[此图为概念性流程图，不直接映射具体源文件]

**章节来源**
- [跨平台待办事项 App 设计文档:44-58](file://docs/specs/2026-12-23-todo-app-design.md#L44-L58)
- [跨平台待办事项 App 设计文档:165-170](file://docs/specs/2026-12-23-todo-app-design.md#L165-L170)
- [跨平台待办事项 App 设计文档:185-194](file://docs/specs/2026-12-23-todo-app-design.md#L185-L194)

### Windows 桌面应用特殊配置要求
- 窗口管理与系统集成：Windows 桌面端需确保通知与系统托盘/任务栏等系统集成正常，保证提醒可被用户感知。
- 权限处理：若通知权限被拒，需在设置页提供明确提示与跳转系统设置的入口，避免静默失效。
- 与 macOS/iOS 的差异：Windows 无桌面小组件（首期），因此提醒触达主要依赖系统通知。

本节为通用指导，不直接引用具体源文件。

### GitHub Actions CI/CD 流水线配置
- Runner 设置：使用 Windows runner 执行构建与打包，确保与目标平台一致。
- 自动化流程：推送代码后触发 workflow，完成依赖安装、构建、签名（如需要）与产物上传。
- 本机不可行：macOS 无法交叉编译 Windows 产物，必须借助 CI 或 Windows 虚拟机。

本节为通用指导，不直接引用具体源文件。

### 打包与分发：.exe 与 .msix
- 产物类型：Windows 端支持 .exe 与 .msix 两种格式。
- 分发策略：根据发布渠道选择合适格式，MSIX 更适合 Microsoft Store 或企业内部分发；EXE 适合直接下载安装。
- 构建环境：由于本机不可交叉编译，实际出包需推送到 GitHub Actions 或使用 Windows 虚拟机执行。

本节为通用指导，不直接引用具体源文件。

### 交叉编译的限制与替代方案
- 限制：macOS 无法交叉编译 Windows 产物。
- 替代方案：
  - 使用 GitHub Actions 的 Windows runner 执行构建与打包。
  - 使用 Windows 虚拟机在本机模拟真实构建环境。
- 影响：开发阶段可在 macOS 验证其他平台，Windows 产物通过 CI 产出，不阻塞开发进度。

本节为通用指导，不直接引用具体源文件。

### Windows 特定调试技巧与常见问题
- 通知未显示：检查通知权限是否授予；若被拒绝，引导用户至系统设置重新授权。
- 提醒未触发：确认提醒调度逻辑与系统时间同步；核对 flutter_local_notifications 的注册与发送流程。
- 打包失败：确保在 Windows runner 或 Windows 虚拟机中执行构建，避免交叉编译问题。
- 日志定位：在 platform 层增加关键日志，区分调度层与 Windows 实现层的错误来源。

本节为通用指导，不直接引用具体源文件。

## 依赖关系分析
Windows 端依赖 flutter_local_notifications 提供通知能力，并通过 platform 层与上层业务解耦。

```mermaid
graph LR
APP["Flutter 应用"] --> PLAT["platform 通知调度"]
PLAT --> WIN["Windows 实现"]
WIN --> FLUT["flutter_local_notifications"]
FLUT --> SYS["Windows 系统通知"]
```

[此图为概念性依赖图，不直接映射具体源文件]

**章节来源**
- [跨平台待办事项 App 设计文档:44-58](file://docs/specs/2026-12-23-todo-app-design.md#L44-L58)
- [跨平台待办事项 App 设计文档:60-98](file://docs/specs/2026-12-23-todo-app-design.md#L60-L98)
- [跨平台待办事项 App 设计文档:185-194](file://docs/specs/2026-12-23-todo-app-design.md#L185-L194)

## 性能考量
- 通知频率：提醒次数较少（每天 2～5 次），远低于 iOS 待发通知上限，因此可按需生成通知内容，无需提前写死。
- 资源占用：Windows 端仅需维护通知注册与发送，避免频繁重排或复杂计算。
- 降级策略：若通知权限被拒，应提供设置页提示与跳转入口，避免静默失效影响用户体验。

本节为通用指导，不直接引用具体源文件。

## 故障排查指南
- 通知权限问题：首次启动引导授权；被拒绝时在设置页显示提示并提供跳转系统设置的入口。
- 提醒调度异常：核对数据变更后是否重排近期提醒；确认系统时间与设备时区设置正确。
- 构建与打包失败：确保在 Windows runner 或 Windows 虚拟机中执行，避免交叉编译限制。
- 日志与断点：在 platform 层与 Windows 实现层增加关键日志，快速定位问题所在。

本节为通用指导，不直接引用具体源文件。

## 结论
Windows 端在首期聚焦通知能力，通过 flutter_local_notifications 与系统通知系统集成，确保提醒触达。由于 macOS 无法交叉编译 Windows 产物，构建与打包需借助 GitHub Actions 的 Windows runner 或 Windows 虚拟机。小组件能力延后至二期。整体架构通过 platform 层隔离平台差异，便于后续扩展与维护。

## 附录
- 参考设计文档中的技术选型、架构分层、通知与小组件能力矩阵、构建交付与环境现状，以理解 Windows 端在整个五端生态中的位置与约束。

**章节来源**
- [跨平台待办事项 App 设计文档:32-58](file://docs/specs/2026-12-23-todo-app-design.md#L32-L58)
- [跨平台待办事项 App 设计文档:60-98](file://docs/specs/2026-12-23-todo-app-design.md#L60-L98)
- [跨平台待办事项 App 设计文档:165-170](file://docs/specs/2026-12-23-todo-app-design.md#L165-L170)
- [跨平台待办事项 App 设计文档:185-194](file://docs/specs/2026-12-23-todo-app-design.md#L185-L194)
- [跨平台待办事项 App 设计文档:220-231](file://docs/specs/2026-12-23-todo-app-design.md#L220-L231)
- [跨平台待办事项 App 设计文档:243-248](file://docs/specs/2026-12-23-todo-app-design.md#L243-L248)
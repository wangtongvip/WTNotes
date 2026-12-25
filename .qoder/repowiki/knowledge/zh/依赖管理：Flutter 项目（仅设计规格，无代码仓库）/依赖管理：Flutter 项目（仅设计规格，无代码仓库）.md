---
kind: dependency_management
name: 依赖管理：Flutter 项目（仅设计规格，无代码仓库）
category: dependency_management
scope:
    - '**'
source_files:
    - docs/specs/2026-12-23-todo-app-design.md
---

## 适用范围

本仓库当前仅包含一份设计规格文档 `docs/specs/2026-12-23-todo-app-design.md`，**不存在任何 Flutter/Dart 工程文件、`pubspec.yaml`、锁文件或私有注册表配置**。因此本卡片描述的是“该设计规格中约定的依赖管理策略”，而非已落地的实现。

## 1. 使用的系统 / 工具

- **包管理器**：Flutter 官方 `pub`（Dart 生态标准），由 Flutter SDK 提供。
- **平台原生依赖**：通过 CocoaPods（iOS/macOS）、Android Gradle（Android）、DevEco Studio（鸿蒙）管理原生侧依赖；Node 23 与 Python 3.13 在环境现状中被列出，但文档未将其作为应用运行时依赖使用。
- **私有 / 非官方源**：鸿蒙端使用 `openharmony-sig/flutter_flutter`（版本 `3.22.0-ohos`），这是一个基于上游 Flutter 的 SIG fork，而非 pub.dev 上的稳定版。

## 2. 关键约定（来自规格文档第 2 节 “技术选型” 与 “关键依赖” 表格）

| 关注点 | 选择 | 约束说明 |
|---|---|---|
| 状态管理 | Riverpod | 理由：编译期安全、不依赖 BuildContext，样板代码少于 Bloc |
| 数据库 | sqflite | 明确排除 Drift（依赖 `sqlite3_flutter_libs`）与 Isar（自研存储），原因是二者在鸿蒙端均无官方适配；sqflite 是“唯一五端都有适配的选择” |
| 通知 | flutter_local_notifications | Android / iOS / macOS / Windows 官方支持；鸿蒙端需自写桥接 |
| 拖拽 | 内置 `ReorderableListView` | 不引入第三方库 |
| 鸿蒙 SDK | `openharmony-sig/flutter_flutter`（`3.22.0-ohos`） | 上游 Flutter 未提供鸿蒙支持，必须使用该 fork |

## 3. 架构与依赖边界约定

- **严格单向依赖**（第 3 节）：`presentation → domain → data → platform`，domain 层“不依赖任何平台或数据库”。这意味着第三方库只能出现在 data 层（如 sqflite）和 platform 层（如 flutter_local_notifications），domain 层保持零外部依赖，从而保证未来替换数据源或平台能力时 UI 层不受影响。
- **平台差异收敛到 platform 层**：所有平台相关依赖（通知、小组件桥接、共享存储）统一放在 `lib/platform/`，业务层只依赖接口。
- **接口隔离 + 可替换性**：鸿蒙端插件覆盖不全时，“平台能力一律走接口隔离，鸿蒙端单独实现”；若 sqflite 的 ohos 版本不可用，则“替换为 SIG 适配的 SQLite 插件，业务层不受影响”。这构成了一条明确的依赖替换规则。

## 4. 已知风险与应对（直接影响依赖决策）

1. **鸿蒙端插件覆盖不全** → 通过接口隔离 + 平台专属实现兜底。
2. **官方 Flutter 与 SIG fork 可能无法共存** → 搭建时验证；无法共存则“统一使用 SIG fork”。这是版本冲突时的强制回退策略。
3. **鸿蒙数据库适配需实测** → 以 DAO 接口屏蔽底层实现，必要时替换 SQLite 插件。

## 5. 构建与交付中的依赖相关约束

- 本机具备 Xcode 27.2、Android SDK、Java 17、CocoaPods、DevEco Studio、Node 23、Homebrew、Python 3.13。
- 缺失：Flutter SDK、鸿蒙版 Flutter fork（需在实施阶段 1 补齐）。
- Windows 端 `.exe` / `.msix` 无法在 macOS 上交叉编译，需通过 GitHub Actions（Windows runner）或 Windows 虚拟机完成打包。

## 6. 结论

本仓库尚未进入编码阶段，依赖管理仍处于“设计规格”层面。已确认的规则包括：使用 Flutter + Riverpod + sqflite + flutter_local_notifications 的技术栈；鸿蒙端强制使用 `openharmony-sig/flutter_flutter` fork；domain 层不得引入任何第三方依赖；当鸿蒙端插件不可用时允许按接口替换底层实现；官方 Flutter 与 SIG fork 冲突时统一采用 SIG fork。这些规则将在工程初始化（`pubspec.yaml`、`ios/Podfile`、`android/build.gradle`、`ohos` 配置）落地时被强制执行。
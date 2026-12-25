---
kind: external_dependency
name: Flutter 跨平台 UI 框架（含鸿蒙 SIG fork）
slug: flutter
category: external_dependency
category_hints:
    - framework_behavior
scope:
    - '**'
---

### Flutter
- 角色：五端（macOS / Windows / Android / iOS / HarmonyOS）统一业务代码与 UI 层，状态管理使用 Riverpod。
- 集成点：`lib/` 目录（presentation/domain/data/platform 四层），原生桥接位于 `ios/RunnerWidget/`、`macos/RunnerWidget/`、`android/app/src/main/.../TodoWidgetProvider.kt`、`ohos/entry/src/main/ets/widget/`。
- 稳定用法要点：
  - 通知走 `flutter_local_notifications`（Android/iOS/macOS/Windows 官方支持），鸿蒙端需自写桥接。
  - 数据库选择 `sqflite`（而非 Drift/Isar），因为后两者在鸿蒙端无官方适配；失去编译期类型安全，用手写 DAO 层补回。
  - 小组件全部为原生实现（iOS/macOS WidgetKit SwiftUI、Android AppWidget Kotlin + RemoteViews、鸿蒙 ArkTS 服务卡片、Windows 二期），Flutter 侧只负责把数据写入共享存储并触发刷新。
- 方向：后续加同步只需新增远端数据源 + 同步引擎，UI 层无需改动（Repository 接口已预留）。
- 注意：工作区当前不是 git 仓库，且本机未安装 Flutter SDK，需在实施阶段先补齐环境。
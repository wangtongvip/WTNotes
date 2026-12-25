---
kind: external_dependency
name: OpenHarmony SIG Flutter fork（鸿蒙端专用）
slug: openharmony-sig-flutter-fork
category: external_dependency
category_hints:
    - client_constraint
scope:
    - '**'
---

### OpenHarmony SIG Flutter fork
- 角色：为 HarmonyOS NEXT 提供 Flutter 运行时，使同一份 Dart 代码可在鸿蒙端运行。
- 集成点：`ohos/entry/src/main/ets/widget/`（ArkTS 服务卡片）及鸿蒙端构建流程，由 DevEco Studio 打包 `.hap`。
- 稳定用法要点：
  - 官方 Flutter SDK 与 SIG fork **可能无法在同一台机器上共存**，搭建时需验证；不能共存则统一使用 SIG fork。
  - 鸿蒙端插件生态不全（本地通知、SQLite、文件路径等），平台能力一律走接口隔离，缺口在 platform 层单独实现。
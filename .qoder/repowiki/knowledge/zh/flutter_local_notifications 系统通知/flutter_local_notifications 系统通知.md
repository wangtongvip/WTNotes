---
kind: external_dependency
name: flutter_local_notifications 系统通知
slug: flutter-local-notifications
category: external_dependency
category_hints:
    - framework_behavior
scope:
    - '**'
---

### flutter_local_notifications
- 角色：Android / iOS / macOS / Windows 的系统通知调度，用于待办列表检查提醒（默认每天 09:30 和 14:30）。
- 集成点：`lib/platform/notifications` 下的 `NotifierService` 接口及各端实现。
- 稳定用法要点：
  - 内容动态生成：数据每次变更后重排当天与次日所有剩余提醒，提醒条数少（每天 2～5 次），远低于 iOS 64 条待发通知上限，因此不必提前写死。
  - Android 12+ 拿不到精确闹钟权限时自动降级为近似提醒，不静默失效。
  - 首次启动引导授权，被拒绝时在设置页显示提示并提供跳转系统设置的入口。
  - 鸿蒙端无官方适配，需自写桥接。
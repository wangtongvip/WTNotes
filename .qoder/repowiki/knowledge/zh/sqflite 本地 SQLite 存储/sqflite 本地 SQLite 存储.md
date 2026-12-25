---
kind: external_dependency
name: sqflite 本地 SQLite 存储
slug: sqflite
category: external_dependency
category_hints:
    - framework_behavior
scope:
    - '**'
---

### sqflite
- 角色：五端统一的本地持久化方案，承载 todo_items / categories / reminder_schedules / change_log 四张表。
- 集成点：`lib/data` 层（DAO + Mapper），通过 Repository 接口被 domain 层消费。
- 稳定用法要点：
  - 放弃 Drift/Isar 是**为了鸿蒙端可用**——Drift 依赖 `sqlite3_flutter_libs`、Isar 是自研存储，二者在鸿蒙均无官方适配；sqflite 是唯一五端都有适配的选择。
  - 数据库带 `schemaVersion` + 迁移脚本，升级不丢数据。
  - 位置字段 `position` 采用稀疏步长（初始间隔 1024），相邻间隔小于 1 时触发整体重排，避免频繁重写全表。
  - 若 sqflite 的 ohos 版本不可用，可替换为 SIG 适配的 SQLite 插件，业务层不受影响。
# 数据库 Schema 设计

<cite>
**本文档引用的文件**   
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
10. [附录](#附录)

## 引言

本文档聚焦 WTNotes 的 SQLite 数据库 Schema 设计，围绕四张核心表展开：`todo_items`、`categories`、`reminder_schedules`、`change_log`。文档从字段定义、数据类型与约束、业务语义、外键与索引、软删除机制、数据完整性与性能优化等维度进行系统化说明，帮助开发者在实现 DAO 层、迁移脚本和数据校验逻辑时保持一致性。

WTNotes 采用 Flutter + sqflite 的技术路线，所有实体统一携带 `id`（UUID v7）、`created_at`、`updated_at`、`deleted_at`，以支持跨端一致的数据模型和未来的增量同步能力。

**章节来源**
- [跨平台待办事项 App 设计文档:99-125](file://docs/specs/2026-12-23-todo-app-design.md#L99-L125)

## 项目结构

WTNotes 的数据层位于 data 层，通过 DAO 访问 SQLite；domain 层不依赖具体数据库实现，从而保证未来可替换数据源或接入同步引擎。Schema 的设计需要同时满足当前待办、分类、提醒与变更日志的业务需求，并为后续同步预留扩展点。

```mermaid
graph TB
subgraph "应用层"
UI["Flutter UI"]
Domain["领域层<br/>实体、用例、Repository 接口"]
end
subgraph "数据层"
Data["数据层<br/>sqflite、DAO、Mapper"]
DB[("SQLite 数据库")]
end
subgraph "平台层"
Platform["平台差异<br/>通知、小组件桥接"]
end
UI --> Domain
Domain --> Data
Data --> DB
UI --> Platform
```

**图表来源**
- [跨平台待办事项 App 设计文档:60-72](file://docs/specs/2026-12-23-todo-app-design.md#L60-L72)

**章节来源**
- [跨平台待办事项 App 设计文档:60-72](file://docs/specs/2026-12-23-todo-app-design.md#L60-L72)

## 核心组件

WTNotes 的四张核心表承担不同的职责：

| 表名 | 主要职责 | 关键字段 | 排序与状态语义 |
|---|---|---|---|
| `todo_items` | 待办事项主数据 | `status`、`due_date`、`position`、`completed_at` | `status=0` 为待办，`status=1` 为已完成；`position` 用于待办列表升序；`completed_at` 用于完成列表降序 |
| `categories` | 分类标签 | `name`、`color`、`position` | 分类展示顺序由 `position` 决定 |
| `reminder_schedules` | 系统提醒计划 | `time_of_day`、`enabled` | 每天在设置的时间点触发提醒 |
| `change_log` | 实体变更审计与同步游标 | `entity_type`、`entity_id`、`op`、`updated_at` | 记录实体变更，供未来增量同步使用 |

所有实体均包含 `id`（UUID v7）、`created_at`、`updated_at`、`deleted_at`，其中 `deleted_at` 用于软删除。

**章节来源**
- [跨平台待办事项 App 设计文档:99-125](file://docs/specs/2026-12-23-todo-app-design.md#L99-L125)

## 架构总览

下图展示了四张核心表之间的关系以及它们在整个应用中的位置。`todo_items.category_id` 与 `categories.id` 形成一对多关联；`change_log` 作为审计与同步游标，独立于业务表但指向实体标识。

```mermaid
erDiagram
TODO_ITEMS {
text id PK
text title
text note
integer status
integer due_date
text category_id FK
integer position
integer completed_at
integer created_at
integer updated_at
integer deleted_at
}
CATEGORIES {
text id PK
text name
text color
integer position
integer created_at
integer updated_at
integer deleted_at
}
REMINDER_SCHEDULES {
text id PK
text time_of_day
boolean enabled
integer created_at
integer updated_at
integer deleted_at
}
CHANGE_LOG {
text entity_type
text entity_id
text op
integer updated_at
}
CATEGORIES ||--o{ TODO_ITEMS : "category_id 引用 id"
CHANGE_LOG }o--|| TODO_ITEMS : "entity_id 指向 todo_items.id"
CHANGE_LOG }o--|| CATEGORIES : "entity_id 指向 categories.id"
```

**图表来源**
- [跨平台待办事项 App 设计文档:99-125](file://docs/specs/2026-12-23-todo-app-design.md#L99-L125)

## 详细组件分析

### `todo_items` 表

`todo_items` 是待办事项的核心表，承载标题、备注、状态、截止日期、分类、排序、完成时间与审计时间戳。

| 字段 | 类型 | 约束 | 业务含义 |
|---|---|---|---|
| `id` | TEXT | PRIMARY KEY | UUID v7，时间有序主键 |
| `title` | TEXT | NOT NULL | 事项标题 |
| `note` | TEXT | NULL | 备注内容 |
| `status` | INTEGER | NOT NULL | 枚举值：`0`=待办，`1`=已完成 |
| `due_date` | INTEGER | NULL | 本地日期；`NULL` 表示未设置截止日期 |
| `category_id` | TEXT | NULL | 外键引用 `categories.id`，可为空 |
| `position` | INTEGER | NOT NULL | 待办列表排序位置，稀疏步长初始间隔 1024 |
| `completed_at` | INTEGER | NULL | 完成时间，用于完成列表倒序 |
| `created_at` | INTEGER | NOT NULL | 创建时间 |
| `updated_at` | INTEGER | NOT NULL | 更新时间 |
| `deleted_at` | INTEGER | NULL | 软删除标记，非空表示已删除 |

#### 字段语义与规则

- `status` 的枚举值用于区分待办与已完成。待办列表按 `position` 升序，完成列表按 `completed_at` 降序。
- `due_date` 为 `NULL` 时表示“无截止日期”，UI 上不应显示逾期标记。
- `position` 采用稀疏步长策略，初始间隔 1024；拖动后取前后两项中点；当相邻间隔小于 1 时触发一次整体重排，避免频繁重写全表。
- `completed_at` 仅在事项完成时写入，用于完成列表的倒序展示。
- `deleted_at` 非空表示软删除，查询时需排除软删除项。

#### 排序与事务

- 待办列表按 `position` 升序；完成列表按 `completed_at` 降序。
- 排序更新应在单个事务内完成，以保证一致性。

```mermaid
flowchart TD
Start(["开始"]) --> CheckPosition["检查相邻 position 间隔"]
CheckPosition --> IntervalValid{"间隔是否小于 1？"}
IntervalValid --> |否| UseMidpoint["取前后两项中点"]
IntervalValid --> |是| TriggerReorder["触发整体重排"]
UseMidpoint --> UpdateSingle["更新单条 position"]
TriggerReorder --> ReorderAll["批量重新计算 position"]
UpdateSingle --> Commit["提交事务"]
ReorderAll --> Commit
Commit --> End(["结束"])
```

**图表来源**
- [跨平台待办事项 App 设计文档:127-131](file://docs/specs/2026-12-23-todo-app-design.md#L127-L131)

**章节来源**
- [跨平台待办事项 App 设计文档:99-131](file://docs/specs/2026-12-23-todo-app-design.md#L99-L131)

### `categories` 表

`categories` 表管理分类标签，包括名称、颜色与排序位置。

| 字段 | 类型 | 约束 | 业务含义 |
|---|---|---|---|
| `id` | TEXT | PRIMARY KEY | UUID v7，时间有序主键 |
| `name` | TEXT | NOT NULL | 分类名称 |
| `color` | TEXT | NULL | 分类色点颜色 |
| `position` | INTEGER | NOT NULL | 分类展示顺序 |
| `created_at` | INTEGER | NOT NULL | 创建时间 |
| `updated_at` | INTEGER | NOT NULL | 更新时间 |
| `deleted_at` | INTEGER | NULL | 软删除标记 |

#### 业务规则

- 分类可通过设置页增删改，预设“工作 / 生活 / 学习”。
- `position` 决定分类在筛选 chips 中的展示顺序。
- 分类与 `todo_items.category_id` 形成一对多关联。

**章节来源**
- [跨平台待办事项 App 设计文档:99-125](file://docs/specs/2026-12-23-todo-app-design.md#L99-L125)

### `reminder_schedules` 表

`reminder_schedules` 表管理每日提醒计划，包括时间点、启用状态与审计时间戳。

| 字段 | 类型 | 约束 | 业务含义 |
|---|---|---|---|
| `id` | TEXT | PRIMARY KEY | UUID v7，时间有序主键 |
| `time_of_day` | TEXT | NOT NULL | 提醒时间，格式 HH:mm |
| `enabled` | BOOLEAN | NOT NULL | 是否启用该提醒计划 |
| `created_at` | INTEGER | NOT NULL | 创建时间 |
| `updated_at` | INTEGER | NOT NULL | 更新时间 |
| `deleted_at` | INTEGER | NULL | 软删除标记 |

#### 业务规则

- 默认每天 09:30 和 14:30 各提醒一次，可在设置中新增、编辑、删除提醒时间。
- 提醒数量较少（每天 2～5 次），远低于 iOS 64 条待发通知上限，因此内容可以准确而不必提前写死。
- 首次启动需引导授权通知权限；被拒绝时在设置页提示并提供跳转入口。

**章节来源**
- [跨平台待办事项 App 设计文档:99-125](file://docs/specs/2026-12-23-todo-app-design.md#L99-L125)
- [跨平台待办事项 App 设计文档:165-170](file://docs/specs/2026-12-23-todo-app-design.md#L165-L170)

### `change_log` 表

`change_log` 表记录实体变更，用于未来增量同步的游标。

| 字段 | 类型 | 约束 | 业务含义 |
|---|---|---|---|
| `entity_type` | TEXT | NOT NULL | 实体类型，如 `todo_items`、`categories` |
| `entity_id` | TEXT | NOT NULL | 实体 ID，指向对应表的主键 |
| `op` | TEXT | NOT NULL | 操作类型，如 `insert`、`update`、`delete` |
| `updated_at` | INTEGER | NOT NULL | 变更时间 |

#### 业务规则

- 所有实体变更均需写入 `change_log`。
- 未来增量同步以 `change_log` 作为游标，冲突策略定为按 `updated_at` 后写入者胜（LWW）。
- 删除一律软删除，以便将“已删除”传播到其他终端。

**章节来源**
- [跨平台待办事项 App 设计文档:99-125](file://docs/specs/2026-12-23-todo-app-design.md#L99-L125)
- [跨平台待办事项 App 设计文档:203-211](file://docs/specs/2026-12-23-todo-app-design.md#L203-L211)

## 依赖关系分析

`todo_items.category_id` 与 `categories.id` 形成一对多关联。虽然 SQLite 不强制外键约束，但应用层应保证数据一致性，并在删除分类时处理关联事项。

```mermaid
graph LR
Categories["categories.id"] --> TodoItems["todo_items.category_id"]
ChangeLogEntity["change_log.entity_id"] --> TodoItemsId["todo_items.id"]
ChangeLogEntity --> CategoriesId["categories.id"]
```

**图表来源**
- [跨平台待办事项 App 设计文档:99-125](file://docs/specs/2026-12-23-todo-app-design.md#L99-L125)

**章节来源**
- [跨平台待办事项 App 设计文档:99-125](file://docs/specs/2026-12-23-todo-app-design.md#L99-L125)

## 性能考虑

- **索引建议**：为 `todo_items.status`、`todo_items.position`、`todo_items.completed_at`、`todo_items.category_id`、`categories.position`、`reminder_schedules.time_of_day`、`change_log.updated_at` 建立索引，以提升查询与排序性能。
- **排序优化**：`position` 采用稀疏步长，减少频繁重写全表的开销；当相邻间隔小于 1 时才触发整体重排。
- **事务封装**：排序更新、批量插入、导入合并等操作应在单个事务内完成，保证一致性并减少 I/O。
- **提醒性能**：提醒数量少，数据变更后重排近期待触发提醒即可，无需提前写死通知内容。

**章节来源**
- [跨平台待办事项 App 设计文档:127-131](file://docs/specs/2026-12-23-todo-app-design.md#L127-L131)
- [跨平台待办事项 App 设计文档:165-170](file://docs/specs/2026-12-23-todo-app-design.md#L165-L170)

## 故障排查指南

- **数据库版本与迁移**：数据库带 `schemaVersion` 与迁移脚本，升级不丢数据。若出现表缺失或字段类型错误，应检查迁移脚本执行顺序。
- **软删除查询异常**：确保查询时排除 `deleted_at` 非空的记录，避免已删除项出现在列表中。
- **提醒权限问题**：Android 12+ 拿不到精确闹钟权限时降级为近似提醒，不静默失效；iOS/macOS 在应用未运行时由系统控制刷新频率。
- **小组件快照失败**：小组件快照写入失败时静默降级，不影响主流程。
- **导入备份校验**：导入备份先校验格式与版本号，校验失败则完全不改动现有数据。

**章节来源**
- [跨平台待办事项 App 设计文档:195-202](file://docs/specs/2026-12-23-todo-app-design.md#L195-L202)

## 结论

WTNotes 的 SQLite Schema 以四张核心表为基础，兼顾当前功能与未来同步扩展。`todo_items` 通过 `status`、`due_date`、`position`、`completed_at` 表达待办与完成的完整生命周期；`categories` 提供分类标签与排序；`reminder_schedules` 管理每日提醒计划；`change_log` 为增量同步提供游标。软删除机制通过 `deleted_at` 实现，确保数据可追溯与跨端一致。配合合理的索引、事务与排序策略，Schema 能在保证数据完整性的同时具备良好的性能表现。

## 附录

### 建表语句示例

以下为四张核心表的 SQLite 建表语句示例，涵盖字段定义、数据类型与约束条件。

```sql
CREATE TABLE IF NOT EXISTS todo_items (
    id           TEXT PRIMARY KEY,
    title        TEXT NOT NULL,
    note         TEXT NULL,
    status       INTEGER NOT NULL DEFAULT 0,
    due_date     INTEGER NULL,
    category_id  TEXT NULL,
    position     INTEGER NOT NULL,
    completed_at INTEGER NULL,
    created_at   INTEGER NOT NULL,
    updated_at   INTEGER NOT NULL,
    deleted_at   INTEGER NULL
);

CREATE TABLE IF NOT EXISTS categories (
    id           TEXT PRIMARY KEY,
    name         TEXT NOT NULL,
    color        TEXT NULL,
    position     INTEGER NOT NULL,
    created_at   INTEGER NOT NULL,
    updated_at   INTEGER NOT NULL,
    deleted_at   INTEGER NULL
);

CREATE TABLE IF NOT EXISTS reminder_schedules (
    id           TEXT PRIMARY KEY,
    time_of_day  TEXT NOT NULL,
    enabled      BOOLEAN NOT NULL DEFAULT 1,
    created_at   INTEGER NOT NULL,
    updated_at   INTEGER NOT NULL,
    deleted_at   INTEGER NULL
);

CREATE TABLE IF NOT EXISTS change_log (
    entity_type  TEXT NOT NULL,
    entity_id    TEXT NOT NULL,
    op           TEXT NOT NULL,
    updated_at   INTEGER NOT NULL
);
```

### 数据验证规则

- `status` 仅允许 `0` 或 `1`。
- `due_date` 为 `NULL` 时表示无截止日期。
- `position` 必须为正整数，且保持单调递增。
- `category_id` 必须存在于 `categories.id` 中，或删除级联处理。
- `time_of_day` 必须符合 `HH:mm` 格式。
- `change_log.op` 仅允许 `insert`、`update`、`delete`。

### 软删除机制

- 所有实体均包含 `deleted_at` 字段。
- 删除操作不物理移除记录，而是将 `deleted_at` 设置为当前时间戳。
- 查询时需添加 `WHERE deleted_at IS NULL` 条件。
- 软删除便于未来同步与审计，避免数据丢失。

**章节来源**
- [跨平台待办事项 App 设计文档:99-125](file://docs/specs/2026-12-23-todo-app-design.md#L99-L125)
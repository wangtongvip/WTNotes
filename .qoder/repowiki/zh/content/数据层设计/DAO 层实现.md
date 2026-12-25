# DAO 层实现

<cite>
**本文引用的文件**   
- [2026-12-23-todo-app-design.md](file://docs/specs/2026-12-23-todo-app-design.md)
- [2026-12-23-stage1a-data-layer.md](file://docs/plans/2026-12-23-stage1a-data-layer.md)
</cite>

## 目录

1. [引言](#引言)
2. [项目结构](#项目结构)
3. [核心组件](#核心组件)
4. [架构总览](#架构总览)
5. [详细组件分析](#详细组件分析)
6. [依赖关系分析](#依赖关系分析)
7. [性能考量](#性能考量)
8. [故障排查指南](#故障排查指南)
9. [结论](#结论)

## 引言

WTNotes 的 DAO 层位于 `data` 层，负责把领域实体与 SQLite 数据行进行双向映射，并通过手写 DAO 与 Repository 实现弥补 sqflite 缺乏编译期类型安全的问题。设计文档明确指出：sqflite 是唯一五端都有适配的选择，代价是失去编译期类型安全，因此需要用手写 DAO 层补回类型与语义约束。

DAO 层不直接暴露原始 SQL 给业务层；业务调用方只依赖 Repository 接口，Repository 再委托 DAO 完成建表、查询、插入、更新、软删除、事务、变更日志和排序等具体操作。所有失败统一通过 `Result<T>` 返回，而不是向调用方抛出异常。

本文件重点说明以下目标：

- 手写 DAO 层的设计模式与职责边界。
- 如何通过 Mapper、Repository 和 `Result<T>` 恢复类型安全与错误可预测性。
- CRUD 方法如何封装，以及事务如何同时落业务表和 `change_log`。
- 复杂查询如何实现：关键词搜索、分类筛选、活跃列表与完成列表排序。
- 数据映射机制：SQLite 结果集如何转换为 Dart 实体对象。
- 错误处理策略、数据库连接管理与资源释放。
- 批量操作、索引利用和查询优化技巧。

## 项目结构

数据层按功能域组织，每个领域包含 domain、data 两个子目录：domain 放纯 Dart 实体与 Repository 接口，data 放 sqflite DAO、Mapper 和 Repository 实现。全局数据基础设施放在 `lib/data` 下。

```mermaid
graph TB
Presentation["表现层<br/>Flutter UI 与 Riverpod"] --> Domain["领域层<br/>实体与 Repository 接口"]
Domain --> Data["数据层<br/>sqflite DAO、Mapper、Repository 实现"]
Data --> Platform["平台层<br/>通知、小组件、共享存储"]
subgraph "数据层"
AppDatabase["AppDatabase<br/>建表、迁移、连接管理"]
TodoDao["TodoDao<br/>待办表读写"]
CategoryDao["CategoryDao<br/>分类表读写"]
ChangeLogDao["ChangeLogDao<br/>变更日志"]
TodoMapper["TodoMapper<br/>待办行映射"]
CategoryMapper["CategoryMapper<br/>分类行映射"]
PositionHelper["PositionHelper<br/>稀疏排序算法"]
Seed["DefaultCategories<br/>预设分类"]
end
Data --> AppDatabase
Data --> TodoDao
Data --> CategoryDao
Data --> ChangeLogDao
Data --> TodoMapper
Data --> CategoryMapper
Data --> PositionHelper
Data --> Seed
```

**图表来源**   
- [2026-12-23-stage1a-data-layer.md:21-65](file://docs/plans/2026-12-23-stage1a-data-layer.md#L21-L65)
- [2026-12-23-stage1a-data-layer.md:1135-1366](file://docs/plans/2026-12-23-stage1a-data-layer.md#L1135-L1366)
- [2026-12-23-stage1a-data-layer.md:1754-1979](file://docs/plans/2026-12-23-stage1a-data-layer.md#L1754-L1979)
- [2026-12-23-stage1a-data-layer.md:2468-2946](file://docs/plans/2026-12-23-stage1a-data-layer.md#L2468-L2946)

### 关键目录与文件

| 路径 | 职责 |
|---|---|
| `lib/data/app_database.dart` | 打开数据库、创建表、建立索引、定义 schema 版本和迁移入口 |
| `lib/features/todo/data/todo_dao.dart` | 待办表的增删改查、位置更新、软删除、条件查询 |
| `lib/features/category/data/category_dao.dart` | 分类表的查询、插入、更新、软删除 |
| `lib/features/sync/data/change_log_dao.dart` | 变更日志追加、读取、最大序列号 |
| `lib/features/todo/data/todo_mapper.dart` | `TodoItem` 与 SQLite 行的双向映射 |
| `lib/features/category/data/category_mapper.dart` | `Category` 与 SQLite 行的双向映射 |
| `lib/data/position_helper.dart` | 稀疏排序位置计算与整体重排 |
| `lib/data/seed.dart` | 预设分类常量 |
| `lib/core/result.dart` | 成功与失败的统一封装 |
| `lib/core/app_exception.dart` | `NotFoundException`、`InvalidArgumentException` |
| `lib/core/clock.dart` | 时间抽象，供测试注入固定时间 |
| `lib/core/uuid_v7.dart` | UUID v7 生成器 |
| `lib/core/app_date.dart` | 日期归一化、逾期判断、格式化 |

**章节来源**   
- [2026-12-23-stage1a-data-layer.md:21-65](file://docs/plans/2026-12-23-stage1a-data-layer.md#L21-L65)
- [2026-12-23-stage1a-data-layer.md:1135-1366](file://docs/plans/2026-12-23-stage1a-data-layer.md#L1135-L1366)

## 核心组件

DAO 层的核心由四类组件组成：数据库连接与 schema、DAO 访问类、Mapper 映射类和 Repository 实现类。

### 数据库连接与 Schema

`AppDatabase` 提供静态 `open` 方法，接收可选的 `path` 和 `factory`。默认使用 `sqflite` 的 `databaseFactory`，Windows 端可在启动时注入 `databaseFactoryFfi`，测试显式注入 `databaseFactoryFfi` 并使用内存数据库。

建表阶段创建四张表：

| 表名 | 主要字段 | 用途 |
|---|---|---|
| `todo_items` | `id`、`title`、`note`、`status`、`due_date`、`category_id`、`position`、`completed_at`、`created_at`、`updated_at`、`deleted_at` | 待办事项 |
| `categories` | `id`、`name`、`color`、`position`、`created_at`、`updated_at`、`deleted_at` | 分类 |
| `reminder_schedules` | `id`、`time_of_day`、`enabled`、时间戳字段 | 提醒计划 |
| `change_log` | `seq`、`entity_type`、`entity_id`、`op`、`updated_at` | 变更日志 |

索引包括：

| 索引名 | 作用 |
|---|---|
| `idx_todo_active` | 加速活跃列表过滤与排序 |
| `idx_todo_category` | 加速按分类筛选 |
| `idx_change_log_seq` | 加速变更日志顺序读取 |

`onConfigure` 开启外键约束，`onCreate` 执行建表，`onUpgrade` 保留迁移扩展点。

**章节来源**   
- [2026-12-23-stage1a-data-layer.md:1135-1366](file://docs/plans/2026-12-23-stage1a-data-layer.md#L1135-L1366)

### DAO 访问类

DAO 类的方法首参数统一为 `DatabaseExecutor`，这样可以在业务事务内复用同一个事务句柄。DAO 不负责业务校验，也不直接返回 `Result<T>`；它只做数据访问，并把异常交给上层 Repository 捕获。

主要 DAO 方法如下：

| DAO | 方法 | 行为 |
|---|---|---|
| `TodoDao` | `queryActive` | 查询未删除、未完成事项，支持分类和关键词过滤 |
| `TodoDao` | `queryCompleted` | 查询未删除、已完成事项，按完成时间倒序 |
| `TodoDao` | `queryAllActive` | 无过滤的活跃列表，用于排序计算 |
| `TodoDao` | `findById` | 按主键查找单条记录 |
| `TodoDao` | `maxActivePosition` | 获取活跃项的最大 position |
| `TodoDao` | `insertRow` | 插入一行 |
| `TodoDao` | `updateRow` | 按 id 整行更新 |
| `TodoDao` | `updatePosition` | 更新 position 并刷新 updated_at |
| `TodoDao` | `softDeleteRow` | 软删除单条记录 |
| `TodoDao` | `softDeleteCompleted` | 批量软删除已完成记录 |
| `CategoryDao` | `queryActive` | 查询未删除分类，按 position 升序 |
| `CategoryDao` | `findById` | 按主键查找分类 |
| `CategoryDao` | `maxPosition` | 获取最大 position |
| `CategoryDao` | `countActive` | 统计未删除分类数量 |
| `CategoryDao` | `insertRow` | 插入分类 |
| `CategoryDao` | `updateRow` | 按 id 更新分类 |
| `CategoryDao` | `softDeleteRow` | 软删除分类 |
| `ChangeLogDao` | `append` | 在事务内追加一条变更日志 |
| `ChangeLogDao` | `listAll` | 按 seq 顺序读取全部日志 |
| `ChangeLogDao` | `maxSeq` | 读取最大 seq |

**章节来源**   
- [2026-12-23-stage1a-data-layer.md:2468-2946](file://docs/plans/2026-12-23-stage1a-data-layer.md#L2468-L2946)
- [2026-12-23-stage1a-data-layer.md:1981-2451](file://docs/plans/2026-12-23-stage1a-data-layer.md#L1981-L2451)
- [2026-12-23-stage1a-data-layer.md:1516-1752](file://docs/plans/2026-12-23-stage1a-data-layer.md#L1516-L1752)

### Mapper 映射类

Mapper 负责把 SQLite 行 Map 转换为领域实体，或把领域实体转换为写入行。时间字段统一以毫秒 epoch 整数存储，读回时使用本地时区构造 `DateTime`。`status` 用 `0` 表示 active、`1` 表示 done。

`TodoMapper` 还负责把 `dueDate`、`completedAt`、`deletedAt` 等可空时间字段安全转换，避免非空值误判。`CategoryMapper` 负责颜色整数、时间戳和软删除字段的往返。

**章节来源**   
- [2026-12-23-stage1a-data-layer.md:1754-1979](file://docs/plans/2026-12-23-stage1a-data-layer.md#L1754-L1979)

### Repository 实现类

Repository 实现类是 DAO 与业务之间的边界。它负责：

- 输入校验，例如标题去空格后不能为空。
- 时间归一化，例如截止日期归一到本地零点。
- 事务包裹，确保业务写入与 `change_log` 写入原子一致。
- 异常捕获，把内部抛出的 `NotFoundException`、`InvalidArgumentException` 包装成 `Failure<T>`。
- 调用 DAO 完成实际数据访问。
- 调用 `ChangeLogDao` 追加变更日志。

**章节来源**   
- [2026-12-23-stage1a-data-layer.md:2948-3671](file://docs/plans/2026-12-23-stage1a-data-layer.md#L2948-L3671)
- [2026-12-23-stage1a-data-layer.md:1981-2451](file://docs/plans/2026-12-23-stage1a-data-layer.md#L1981-L2451)

## 架构总览

WTNotes 采用严格单向依赖：表现层依赖领域层，领域层依赖 Repository 接口，数据层实现 Repository，平台层收敛各端差异。

```mermaid
graph TB
Presentation["表现层<br/>Flutter UI + Riverpod"] --> TodoRepo["TodoRepository 接口"]
Presentation --> CategoryRepo["CategoryRepository 接口"]
TodoRepo --> TodoRepoImpl["TodoRepositoryImpl"]
CategoryRepo --> CategoryRepoImpl["CategoryRepositoryImpl"]
TodoRepoImpl --> TodoDao
CategoryRepoImpl --> CategoryDao
TodoRepoImpl --> ChangeLogDao
CategoryRepoImpl --> ChangeLogDao
TodoDao --> TodoMapper
CategoryDao --> CategoryMapper
TodoDao --> AppDatabase
CategoryDao --> AppDatabase
ChangeLogDao --> AppDatabase
```

**图表来源**   
- [2026-12-23-todo-app-design.md:60-72](file://docs/specs/2026-12-23-todo-app-design.md#L60-L72)
- [2026-12-23-stage1a-data-layer.md:21-65](file://docs/plans/2026-12-23-stage1a-data-layer.md#L21-L65)

### 数据模型

数据模型统一携带 UUID v7 主键和三个时间戳字段，删除一律软删除。

```mermaid
erDiagram
TODO_ITEMS {
TEXT id PK
TEXT title
TEXT note
INTEGER status
INTEGER due_date
TEXT category_id
INTEGER position
INTEGER completed_at
INTEGER created_at
INTEGER updated_at
INTEGER deleted_at
}
CATEGORIES {
TEXT id PK
TEXT name
INTEGER color
INTEGER position
INTEGER created_at
INTEGER updated_at
INTEGER deleted_at
}
REMINDER_SCHEDULES {
TEXT id PK
TEXT time_of_day
INTEGER enabled
INTEGER created_at
INTEGER updated_at
INTEGER deleted_at
}
CHANGE_LOG {
INTEGER seq PK
TEXT entity_type
TEXT entity_id
TEXT op
INTEGER updated_at
}
CATEGORIES ||--o{ TODO_ITEMS : "category_id"
```

**图表来源**   
- [2026-12-23-todo-app-design.md:99-125](file://docs/specs/2026-12-23-todo-app-design.md#L99-L125)
- [2026-12-23-stage1a-data-layer.md:1284-1340](file://docs/plans/2026-12-23-stage1a-data-layer.md#L1284-L1340)

## 详细组件分析

### 手写 DAO 层如何弥补 sqflite 的类型安全问题

sqflite 本身只提供字符串 SQL 和 Map 结果集，编译器无法检查列名、字段类型和表结构是否匹配。WTNotes 通过以下机制恢复类型安全：

1. **实体类型安全**：`TodoItem`、`Category` 是强类型 Dart 对象，字段不可随意修改，`copyWith` 明确控制哪些字段可替换。
2. **Mapper 集中映射**：所有行到实体的转换集中在 `TodoMapper`、`CategoryMapper`，避免散落各处的手动赋值。
3. **DAO 方法签名约束**：DAO 方法只接受必要参数，返回领域实体或基础 Dart 类型，不暴露原始 Map。
4. **Repository 契约**：业务层只依赖 Repository 接口，接口返回 `Result<T>`，调用方必须处理成功与失败分支。
5. **测试驱动验证**：Mapper 往返测试保证行与实体等价；DAO 测试保证查询、排序、过滤符合预期。

这种分层方式让 sqflite 的运行时风险被限制在 data 层内部，而 domain 层和 presentation 层仍然享受 Dart 的类型系统。

**章节来源**   
- [2026-12-23-todo-app-design.md:44-59](file://docs/specs/2026-12-23-todo-app-design.md#L44-L59)
- [2026-12-23-stage1a-data-layer.md:1754-1979](file://docs/plans/2026-12-23-stage1a-data-layer.md#L1754-L1979)
- [2026-12-23-stage1a-data-layer.md:1010-1133](file://docs/plans/2026-12-23-stage1a-data-layer.md#L1010-L1133)

### CRUD 操作的封装方式

CRUD 操作分为两层：DAO 负责底层 SQL 操作，Repository 负责业务语义。

#### 新增

新增流程包括：

1. Repository 校验输入，例如标题去空格后不能为空。
2. 从 Clock 获取当前时间。
3. 在事务中生成 UUID v7、计算 position、构造实体。
4. 调用 DAO 插入行。
5. 调用 ChangeLogDao 追加 insert 日志。
6. 返回领域实体。

#### 查询

查询由 DAO 完成，Repository 直接转发。`queryActive` 和 `queryCompleted` 共用 `_query` 辅助方法，根据 base 条件、分类条件和关键词条件拼接 where 子句。

#### 更新

更新流程包括：

1. Repository 校验标题。
2. 在事务中读取现有记录。
3. 使用 `copyWith` 只覆盖允许更新的字段。
4. 调用 DAO 整行更新。
5. 追加 update 日志。

#### 删除

删除一律软删除。`softDeleteRow` 设置 `deleted_at`，并限定 `deleted_at IS NULL`，防止重复删除。`clearCompleted` 先取出已完成 id 列表，再批量软删除，最后为每条记录追加 delete 日志。

```mermaid
flowchart TD
Start(["Repository 调用"]) --> Validate["输入校验"]
Validate --> Valid{"输入合法？"}
Valid --> |否| ReturnFailure["返回 Failure"]
Valid --> |是| BeginTx["开始事务"]
BeginTx --> BuildEntity["构建或更新领域实体"]
BuildEntity --> WriteTable["DAO 写入业务表"]
WriteTable --> AppendLog["ChangeLogDao 追加日志"]
AppendLog --> Commit["提交事务"]
Commit --> ReturnSuccess["返回 Success"]
ReturnFailure --> End(["结束"])
ReturnSuccess --> End
```

**图表来源**   
- [2026-12-23-stage1a-data-layer.md:3473-3579](file://docs/plans/2026-12-23-stage1a-data-layer.md#L3473-L3579)
- [2026-12-23-stage1a-data-layer.md:2343-2441](file://docs/plans/2026-12-23-stage1a-data-layer.md#L2343-L2441)

**章节来源**   
- [2026-12-23-stage1a-data-layer.md:3473-3579](file://docs/plans/2026-12-23-stage1a-data_layer.md#L3473-L3579)
- [2026-12-23-stage1a-data-layer.md:2343-2441](file://docs/plans/2026-12-23-stage1a-data-layer.md#L2343-L2441)

### 事务处理策略

所有写操作都在单个事务内完成业务写入与 `change_log` 追加。Repository 使用 `db.transaction` 包裹 DAO 和 ChangeLogDao 调用。如果事务内任何一步失败，整个事务回滚，不会出现业务表已写但日志缺失的情况。

集成测试中还包含一个伪造的 `_FailingChangeLogDao`，用于验证当日志写入失败时，事务会整体回滚，业务数据也不会残留。

**章节来源**   
- [2026-12-23-stage1a-data-layer.md:1602-1633](file://docs/plans/2026-12-23-stage1a-data-layer.md#L1602-L1633)
- [2026-12-23-stage1a-data-layer.md:3883-3903](file://docs/plans/2026-12-23-stage1a-data-layer.md#L3883-L3903)

### 复杂查询的实现

#### 带条件的搜索查询

`keyword` 对 `title` 和 `note` 做大小写不敏感的包含匹配。SQL 使用 `LOWER(title) LIKE ? ESCAPE '\' OR LOWER(COALESCE(note, '')) LIKE ? ESCAPE '\'`。`_escapeLike` 会把反斜杠、百分号、下划线转义，使 `%`、`_`、`\` 按字面量匹配，而不是作为通配符。

#### 分类筛选

`categoryId` 为 null 表示不限分类。当传入分类 id 时，where 条件追加 `category_id = ?`。分类与 keyword 同时生效时取交集。

#### 排序查询

活跃列表按 `position ASC, created_at ASC, id ASC` 排序。完成列表按 `completed_at DESC, id ASC` 排序。分类列表按 `position ASC, created_at ASC, id ASC` 排序。

```mermaid
flowchart TD
Query(["查询请求"]) --> Base["确定 base 条件"]
Base --> Category{"有分类？"}
Category --> |是| AddCategory["追加 category_id 条件"]
Category --> |否| KeywordCheck
AddCategory --> KeywordCheck{"有关键词？"}
KeywordCheck --> |是| Escape["转义 LIKE 通配符"]
Escape --> AddKeyword["追加 title/note 模糊条件"]
KeywordCheck --> |否| OrderBy
AddKeyword --> OrderBy["拼接 orderBy"]
OrderBy --> Execute["执行查询"]
Execute --> Map["Mapper 转换为实体"]
Map --> Result(["返回实体列表"])
```

**图表来源**   
- [2026-12-23-stage1a-data-layer.md:2893-2930](file://docs/plans/2026-12-23-stage1a-data-layer.md#L2893-L2930)

**章节来源**   
- [2026-12-23-stage1a-data-layer.md:2893-2930](file://docs/plans/2026-12-23-stage1a-data-layer.md#L2893-L2930)

### 数据映射机制

数据映射由 Mapper 承担。`TodoMapper.fromRow` 从 Map 中取出字段并构造 `TodoItem`；`TodoMapper.toRow` 把 `TodoItem` 转为 Map。时间字段统一使用毫秒 epoch，状态字段在 `0` 和 `1` 之间转换。

`CategoryMapper` 处理颜色整数、时间戳和软删除字段。测试保证往返后实体相等，且可空字段保持 null。

**章节来源**   
- [2026-12-23-stage1a-data-layer.md:1887-1963](file://docs/plans/2026-12-23-stage1a-data-layer.md#L1887-L1963)

### 错误处理和异常捕获策略

错误处理分三层：

1. **DAO 层**：不捕获业务异常，只执行数据访问。
2. **Repository 层**：使用 `_guard` 包裹业务逻辑，捕获异常并返回 `Failure<T>`。
3. **调用方**：通过 `Result.isSuccess`、`valueOrNull`、`fold` 处理成功与失败。

业务异常包括：

| 异常类型 | 触发场景 |
|---|---|
| `NotFoundException` | 查询不到实体、更新不存在记录、软删除不存在记录 |
| `InvalidArgumentException` | 标题或名称为空、newIndex 越界 |

**章节来源**   
- [2026-12-23-stage1a-data-layer.md:2196-2218](file://docs/plans/2026-12-23-stage1a-data-layer.md#L2196-L2218)
- [2026-12-23-stage1a-data-layer.md:2443-2449](file://docs/plans/2026-12-23-stage1a-data-layer.md#L2443-L2449)
- [2026-12-23-stage1a-data-layer.md:3648-3654](file://docs/plans/2026-12-23-stage1a-data-layer.md#L3648-L3654)

### 数据库连接管理和资源释放

`AppDatabase.open` 负责打开数据库、设置 schema 版本、配置外键、创建表和迁移。测试中使用 `inMemoryDatabasePath` 和 `databaseFactoryFfi` 创建内存数据库，并在 `tearDown` 中关闭数据库连接。

生产环境默认使用 `sqflite` 的 `databaseFactory`，Windows 端注入 `databaseFactoryFfi`。测试显式注入 FFI factory，保证纯 Dart 环境可运行。

**章节来源**   
- [2026-12-23-stage1a-data-layer.md:1135-1366](file://docs/plans/2026-12-23-stage1a-data-layer.md#L1135-L1366)
- [2026-12-23-stage1a-data-layer.md:1151-1152](file://docs/plans/2026-12-23-stage1a-data-layer.md#L1151-L1152)

### 常见操作模式的代码示例路径

| 操作模式 | 参考路径 |
|---|---|
| 新建待办并写入变更日志 | [2026-12-23-stage1a-data-layer.md:3473-3502](file://docs/plans/2026-12-23-stage1a-data-layer.md#L3473-L3502) |
| 更新待办并保留原状态 | [2026-12-23-stage1a-data-layer.md:3504-3524](file://docs/plans/2026-12-23-stage1a-data-layer.md#L3504-L3524) |
| 完成事项并移出活跃列表 | [2026-12-23-stage1a-data-layer.md:3526-3540](file://docs/plans/2026-12-23-stage1a-data-layer.md#L3526-L3540) |
| 撤销完成并保留 position | [2026-12-23-stage1a-data-layer.md:3542-3556](file://docs/plans/2026-12-23-stage1a-data-layer.md#L3542-L3556) |
| 软删除单条事项 | [2026-12-23-stage1a-data-layer.md:3558-3566](file://docs/plans/2026-12-23-stage1a-data-layer.md#L3558-L3566) |
| 批量清空已完成事项 | [2026-12-23-stage1a-data-layer.md:3568-3579](file://docs/plans/2026-12-23-stage1a-data-layer.md#L3568-L3579) |
| 拖拽排序取中点 | [2026-12-23-stage1a-data-layer.md:3581-3616](file://docs/plans/2026-12-23-stage1a-data-layer.md#L3581-L3616) |
| 间隔耗尽时整体重排 | [2026-12-23-stage1a-data-layer.md:3803-3839](file://docs/plans/2026-12-23-stage1a-data-layer.md#L3803-L3839) |
| 分类新增、更新、软删除 | [2026-12-23-stage1a-data-layer.md:2343-2441](file://docs/plans/2026-12-23-stage1a-data-layer.md#L2343-L2441) |
| 变更日志追加与读取 | [2026-12-23-stage1a-data-layer.md:1700-1736](file://docs/plans/2026-12-23-stage1a-data-layer.md#L1700-L1736) |

## 依赖关系分析

DAO 层依赖关系清晰：Repository 实现依赖 DAO、Mapper、PositionHelper、ChangeLogDao、Clock、UuidV7 和 AppDate。DAO 依赖 Mapper 和 sqflite 的 `sqlite_api` 类型。

```mermaid
graph LR
TodoRepositoryImpl["TodoRepositoryImpl"] --> TodoDao
TodoRepositoryImpl --> ChangeLogDao
TodoRepositoryImpl --> PositionHelper
TodoRepositoryImpl --> UuidV7
TodoRepositoryImpl --> Clock
TodoRepositoryImpl --> AppDate
CategoryRepositoryImpl["CategoryRepositoryImpl"] --> CategoryDao
CategoryRepositoryImpl --> ChangeLogDao
CategoryRepositoryImpl --> PositionHelper
CategoryRepositoryImpl --> UuidV7
CategoryRepositoryImpl --> Clock
TodoDao --> TodoMapper
CategoryDao --> CategoryMapper
TodoDao --> SqlApi["sqflite sqlite_api"]
CategoryDao --> SqlApi
ChangeLogDao --> SqlApi
```

**图表来源**   
- [2026-12-23-stage1a-data-layer.md:3411-3435](file://docs/plans/2026-12-23-stage1a-data-layer.md#L3411-L3435)
- [2026-12-23-stage1a-data-layer.md:2310-2332](file://docs/plans/2026-12-23-stage1a-data-layer.md#L2310-L2332)
- [2026-12-23-stage1a-data-layer.md:2769-2772](file://docs/plans/2026-12-23-stage1a-data-layer.md#L2769-L2772)

### 耦合与内聚

- DAO 与 Mapper 高内聚：每个 DAO 对应一个 Mapper，字段映射集中管理。
- Repository 与 DAO 低耦合：Repository 只依赖 DAO 接口方法，便于测试替换。
- ChangeLogDao 被多个 Repository 复用，形成稳定的审计依赖。
- PositionHelper 是纯函数工具，无外部依赖，易于单元测试。

### 潜在循环依赖

当前结构没有循环依赖。domain 层不 import data 层；data 层可以引用 core 层；platform 层位于最底层。

**章节来源**   
- [2026-12-23-stage1a-data-layer.md:21-65](file://docs/plans/2026-12-23-stage1a-data-layer.md#L21-L65)

## 性能考量

### 索引利用

`idx_todo_active` 覆盖 `deleted_at`、`status`、`position`，适合活跃列表过滤与排序。`idx_todo_category` 加速按分类筛选。`idx_change_log_seq` 加速变更日志顺序读取。

### 查询优化

- 活跃列表和完成列表使用不同 base 条件，避免在应用层过滤。
- 关键词搜索使用 `LOWER(...)` 和 `ESCAPE`，避免通配符误匹配。
- `completedIds` 只选择 `id` 列，减少数据传输。
- `maxActivePosition` 使用 `MAX(position)` 聚合，避免加载全表。

### 批量操作

`softDeleteCompleted` 一次性更新所有已完成记录的 `deleted_at`，比逐条更新更高效。`clearCompleted` 先取出 id 列表，再批量更新，最后逐条追加日志。

### 稀疏排序与整体重排

`PositionHelper` 初始间隔为 1024，插入时取前后项中点。相邻间隔小于 1 时返回 null，Repository 触发整体重排，重新分配 `[gap, 2*gap, ..., count*gap]`。重排只为 position 发生变化的项追加日志，避免无效日志。

### 事务粒度

所有写操作在最小必要事务内完成，既保证一致性，又避免长时间持有锁。

**章节来源**   
- [2026-12-23-stage1a-data-layer.md:1368-1514](file://docs/plans/2026-12-23-stage1a-data-layer.md#L1368-L1514)
- [2026-12-23-stage1a-data-layer.md:3803-3839](file://docs/plans/2026-12-23-stage1a-data-layer.md#L3803-L3839)
- [2026-12-23-stage1a-data-layer.md:2882-2891](file://docs/plans/2026-12-23-stage1a-data-layer.md#L2882-L2891)

## 故障排查指南

### 常见问题

| 现象 | 可能原因 | 排查方向 |
|---|---|---|
| 查询结果为空 | 关键词未转义导致 LIKE 行为异常 | 检查 `_escapeLike` 是否转义 `%`、`_`、`\` |
| 更新失败 | 记录不存在或已软删除 | 检查 `_require` 是否抛出 `NotFoundException` |
| 软删除无效 | where 条件缺少 `deleted_at IS NULL` | 检查 `softDeleteRow` 条件 |
| 变更日志缺失 | 事务未包裹或日志写入失败 | 检查 Repository 是否使用 `db.transaction` |
| 排序错乱 | position 间隔耗尽但未重排 | 检查 `PositionHelper.between` 返回值 |
| 测试失败 | 未初始化 FFI 或未关闭数据库 | 检查 `sqfliteFfiInit` 和 `tearDown` |

### 调试建议

1. 使用内存数据库快速复现问题。
2. 通过 `ChangeLogDao.listAll` 查看事务是否完整。
3. 通过 `ChangeLogDao.maxSeq` 确认日志单调递增。
4. 使用 `FixedClock` 固定时间，避免时间相关断言不稳定。
5. 使用 `Result.fold` 打印失败分支的错误对象。

**章节来源**   
- [2026-12-23-stage1a-data-layer.md:1602-1633](file://docs/plans/2026-12-23-stage1a-data-layer.md#L1602-L1633)
- [2026-12-23-stage1a-data-layer.md:2925-2930](file://docs/plans/2026-12-23-stage1a-data-layer.md#L2925-L2930)
- [2026-12-23-stage1a-data-layer.md:3883-3903](file://docs/plans/2026-12-23-stage1a-data-layer.md#L3883-L3903)

## 结论

WTNotes 的 DAO 层通过手写 DAO、Mapper、Repository 和 `Result<T>` 的组合，有效弥补了 sqflite 缺乏编译期类型安全的问题。数据访问被限制在 data 层，领域层保持纯 Dart，表现层只依赖 Repository 接口。

CRUD 操作通过 Repository 统一封装，事务保证业务表与变更日志的一致性。复杂查询通过 DAO 的条件拼接、LIKE 转义和索引优化实现。数据映射集中在 Mapper，时间戳、状态、软删除等细节由 Mapper 统一管理。

未来若需替换底层数据库实现，只需替换 data 层的 Repository 实现，domain 层和表现层无需改动。这符合设计文档中“UI 与用例只依赖 Repository 接口”的架构约定。
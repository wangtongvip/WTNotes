# 条目级提醒设计：指定日期时间 / 每周多选

**日期**：2026-12-25
**上游规格**：`docs/specs/2026-12-23-todo-app-design.md`
**优先级约束**：macOS 优先达到商用级，其余端后置
**状态**：已确认

## 1. 目标与范围

每条待办可以单独设置一条提醒，支持两种模式：

- **指定日期时间**：某一时刻只提醒一次
- **每周**：勾选周一至周日中的任意多天 + 一个时刻，循环提醒

设置页里的全局提醒（统一提醒时间）逻辑不变，仍然按现有方式工作。

**已确认的决策**

| 决策 | 结论 |
|---|---|
| 与全局提醒的关系 | 已设提醒的条目**从全局提醒清单里排除**（不计入条数、正文不列出）；全局提醒本身照常触发 |
| 全局总开关 | 总开关只管全局提醒。关闭时**条目提醒仍然触发** |
| 每条条目的提醒数 | 最多 1 条。数据模型用独立表，便于以后放宽成多条 |
| 通知内容 | 标题 = 事项标题；正文优先备注，无备注时用分类名，再无则「待办提醒」 |
| 通知 id 冲突 | 引入 slot 维度：slot 0 保留给全局提醒，条目提醒按 todoId 稳定哈希分配 slot 1~1000 |
| 排期额度 | 全局 2 天 / 上限 16；条目 7 天 / 上限 40；合计 ≤ 56 < iOS 64 条上限 |
| 备份格式 | `currentVersion` 1 → 2；v1 备份可导入（条目提醒视为空），v2 备份被旧版 app 导入时明确报错 |
| 事务边界 | 不原子：先保存事项，再保存提醒。提醒失败时事项已落库，界面提示失败可重试 |
| 点击通知跳转 | 不实现。payload 只带上，与现有全局提醒保持一致 |

**范围外**

- 一条事项多条提醒
- 提醒的独立启用/暂停开关（存在即生效，删除即取消）
- 每月 / 每月第 N 个周几 / 农历等重复规则
- 点击通知跳转到具体事项
- Android / iOS / 鸿蒙 / Windows 侧的平台适配改动

## 2. 数据模型

### 2.1 新表 `item_reminders`

```sql
CREATE TABLE IF NOT EXISTS item_reminders (
  id         TEXT PRIMARY KEY,
  todo_id    TEXT NOT NULL,
  mode       TEXT NOT NULL,      -- 'once' | 'weekly'
  at         INTEGER,            -- once：本地日期时间（epoch ms，精确到分）；weekly 为 NULL
  weekdays   INTEGER NOT NULL DEFAULT 0,  -- weekly：位掩码，周一=1 … 周日=64；once 为 0
  hour       INTEGER NOT NULL,
  minute     INTEGER NOT NULL,
  created_at INTEGER NOT NULL,
  updated_at INTEGER NOT NULL,
  deleted_at INTEGER
);
CREATE UNIQUE INDEX IF NOT EXISTS idx_item_reminder_todo
  ON item_reminders(todo_id) WHERE deleted_at IS NULL;
```

约定：

- **部分唯一索引**保证「每条事项最多一条未删除提醒」，同时允许软删除后的历史行存在（软删后同一 todo 可重新插入）。
- **不加 `enabled`**：存在即生效，取消即软删除。
- **不加外键**：与现有 `todo_items.category_id` 的风格一致。一致性由两处保证 —— 调度查询用 JOIN 过滤、事项物理删除时同事务清理。
- `hour` / `minute` 两种模式都存：`once` 的 `at` 已含时刻，冗余存一份便于展示与校验统一。
- `schemaVersion` 2 → 3。`AppDatabase._createSchema` 与 `_migrate` 共用同一个 `_createItemReminderTable`（`IF NOT EXISTS` 幂等），`_migrate` 追加 `if (oldVersion < 3)` 分支。

### 2.2 领域实体

`lib/features/item_reminder/domain/item_reminder.dart`

```dart
enum ItemReminderMode {
  once,
  weekly;

  static ItemReminderMode fromWire(String value) =>
      ItemReminderMode.values.firstWhere((e) => e.name == value);
}

class ItemReminder {
  const ItemReminder({
    required this.id,
    required this.todoId,
    required this.mode,
    required this.at,        // once 非空；weekly 恒为 null
    required this.weekdays,  // weekly ∈ [1, 127]；once 恒为 0
    required this.hour,
    required this.minute,
    required this.createdAt,
    required this.updatedAt,
    this.deletedAt,
  });

  static const int allWeekdays = 0x7F;  // 127，每天
  static const int workdays = 0x1F;     // 31，周一至周五

  /// DateTime.weekday（1=周一 … 7=周日）对应的位。
  static int weekdayBit(int weekday) => 1 << (weekday - 1);

  static bool isValidTime(int hour, int minute) =>
      hour >= 0 && hour <= 23 && minute >= 0 && minute <= 59;

  static bool isValidWeekdays(int weekdays) => weekdays >= 1 && weekdays <= allWeekdays;

  final String id;
  final String todoId;
  final ItemReminderMode mode;
  final DateTime? at;
  final int weekdays;
  final int hour;
  final int minute;
  final DateTime createdAt;
  final DateTime updatedAt;
  final DateTime? deletedAt;

  bool get isDeleted => deletedAt != null;

  /// weekly 模式下 [day] 是否命中勾选的星期。once 恒为 false。
  bool occursOn(DateTime day) =>
      mode == ItemReminderMode.weekly && weekdays & weekdayBit(day.weekday) != 0;

  /// `09:30`
  String get timeLabel =>
      '${hour.toString().padLeft(2, '0')}:${minute.toString().padLeft(2, '0')}';

  /// 卡片与设置里的简短文案：`12月25日 09:30` / `每天 09:30` / `工作日 09:30` / `每周一、三 09:30`
  String get label;

  /// 编辑器里的完整文案：`2026年12月25日 09:30`
  String get fullLabel;

  ItemReminder copyWith({
    ItemReminderMode? mode,
    Object? at = _unset,
    int? weekdays,
    int? hour,
    int? minute,
    DateTime? updatedAt,
    Object? deletedAt = _unset,
  });  // 与 ReminderSchedule 同风格：可空字段用 _unset 哨兵区分「不传」与「显式清空」
  // == / hashCode 覆盖全部字段
}
```

`label` 规则：

| mode | weekdays | 文案 |
|---|---|---|
| once | — | `12月25日 09:30` |
| weekly | 127 | `每天 09:30` |
| weekly | 31 | `工作日 09:30` |
| weekly | 其他 | `每周一、三 09:30`（按周一至周日顺序列出，顿号分隔） |

### 2.3 变更日志

`ChangeEntity` 增加 `itemReminder`。`fromWire` 用 `values.firstWhere`，旧日志只含 `todo` / `category` / `reminder`，不受影响。

## 3. 数据访问与仓储

### 3.1 `ItemReminderDao`

首参数为 `DatabaseExecutor`，可在事务内复用（与 `TodoDao` / `ReminderDao` 一致）。

```dart
/// 未删除的提醒，按 todo_id 升序。
Future<List<ItemReminder>> queryActive(DatabaseExecutor db);

/// 全部记录（含软删除），供备份导出使用。
Future<List<ItemReminder>> queryAll(DatabaseExecutor db);

/// 待办状态事项的未删除提醒，供调度使用。
Future<List<ItemReminder>> queryForActiveTodos(DatabaseExecutor db);

Future<ItemReminder?> findById(DatabaseExecutor db, String id);

/// 某条事项的未删除提醒。
Future<ItemReminder?> findByTodoId(DatabaseExecutor db, String todoId);

Future<void> insertRow(DatabaseExecutor db, ItemReminder reminder);

/// 按 id 覆盖写入，备份导入用。
Future<void> upsertRow(DatabaseExecutor db, ItemReminder reminder);

Future<int> softDeleteRow(DatabaseExecutor db, {required String id, required DateTime at});

/// 物理删除某条事项的全部提醒行。事项被彻底删除时调用。
Future<int> purgeForTodo(DatabaseExecutor db, String todoId);

/// 批量物理删除。[todoIds] 为空时不做任何查询，直接返回 0。
Future<int> purgeForTodos(DatabaseExecutor db, List<String> todoIds);

Future<int> countActive(DatabaseExecutor db);
```

`queryForActiveTodos` 的 SQL（已完成、已软删除的事项都不参与调度）：

```sql
SELECT r.* FROM item_reminders r
JOIN todo_items t ON t.id = r.todo_id
WHERE r.deleted_at IS NULL AND t.deleted_at IS NULL AND t.status = 0
ORDER BY r.todo_id ASC
```

### 3.2 `ItemReminderRepository`

```dart
abstract interface class ItemReminderRepository {
  /// 全部未删除提醒，键为 todoId。供列表渲染 chip 使用。
  Future<Result<Map<String, ItemReminder>>> listAll();

  /// 待办状态事项的未删除提醒，供调度使用。
  Future<Result<List<ItemReminder>>> listForActiveTodos();

  /// 某条事项的未删除提醒，不存在时返回 null。
  Future<Result<ItemReminder?>> findByTodoId(String todoId);

  /// 保存某条事项的提醒：新增或覆盖。每条事项最多保留一条未删除提醒。
  Future<Result<ItemReminder>> save({
    required String todoId,
    required ItemReminderMode mode,
    DateTime? at,
    int weekdays = 0,
    required int hour,
    required int minute,
  });

  /// 取消某条事项的提醒（软删除）。没有提醒时视为成功。
  Future<Result<void>> removeForTodo(String todoId);
}
```

`save` 的事务语义：

1. 校验参数，非法时抛 `InvalidArgumentException`：
   - `hour` / `minute` 必须构成合法时刻
   - `once`：`at` 非空且 `weekdays == 0`
   - `weekly`：`at == null` 且 `weekdays ∈ [1, 127]`
2. 事项不存在或已软删除 → `NotFoundException`
3. 查现有未删除行：
   - **内容完全相同**（mode / at / weekdays / hour / minute 全等）→ 直接返回现有行，不写库、不记日志（幂等，避免无谓重排）
   - **内容不同** → 软删旧行（`deleted_at` = `updated_at` = now）+ `change_log` 记 `delete`，插入新行（新 UUID v7）+ `change_log` 记 `insert`
   - **不存在** → 插入新行 + `change_log` 记 `insert`

`removeForTodo`：软删未删除行 + `change_log` 记 `delete`；没有未删除行时直接 `Success(null)`。

### 3.3 与事项生命周期的联动

| 事项操作 | 提醒行为 |
|---|---|
| 标记完成 | 不触发（`queryForActiveTodos` 过滤 `status = 0`）；提醒行保留 |
| 撤销完成 | 自动恢复排期 |
| 移入回收站 | 不触发；提醒行保留 |
| 从回收站恢复 | 自动恢复排期 |
| 彻底删除（`purge`） | 同事务 `purgeForTodo` 物理删除，不留孤儿行 |
| 清空回收站（`purgeAll`） | 同事务 `purgeForTodos` 物理删除 |

`TodoRepositoryImpl` 注入 `ItemReminderDao`（默认 `const ItemReminderDao()`），在 `purge` / `purgeAll` 的事务内调用。`purgeAll` 先取 `deletedIds` 再删提醒，顺序在同一个 `db.transaction` 内。

## 4. 调度与通知

### 4.1 通知 id 的 slot 维度

**问题**：现有 id 只由「日期 + 时刻」决定，`replaceAll` 用 `keep.add(id)` 去重 —— 同一 id 只保留第一条。条目提醒与全局提醒同分钟、多个条目同分钟，都会互相覆盖。

**方案**：id 增加 slot 维度。

```dart
// lib/platform/notifications/notification_service.dart
abstract final class NotificationSlots {
  /// slot 0 留给全局提醒；1..count-1 分配给条目提醒。
  static const int count = 1001;

  /// 条目提醒的稳定 slot。只依赖 todoId 字符串，跨运行、跨平台一致，
  /// 且与集合中其它条目无关（增删别的条目不会让本条 id 漂移）。
  static int forTodo(String todoId) => 1 + _fnv1a(todoId) % (count - 1);

  static int _fnv1a(String value) {
    var hash = 0x811c9dc5;
    for (final unit in value.codeUnits) {
      hash ^= unit & 0xFF;
      hash = (hash * 0x01000193) & 0xFFFFFFFF;
    }
    return hash;
  }
}
```

```dart
// lib/platform/notifications/local_notification_service.dart
static const int idBase = 9100;
static const int _daySlots = 4;
static const int _minutesPerDay = 24 * 60;
static const int idSpan = _daySlots * _minutesPerDay;              // 5760
static const int totalSpan = NotificationSlots.count * idSpan;     // 5,765,760
static const int immediateId = idBase + totalSpan;                 // 5,774,860

static int idFor(ScheduledNotification notification) {
  final at = notification.at;
  final day = DateTime.utc(at.year, at.month, at.day).millisecondsSinceEpoch ~/
      Duration.millisecondsPerDay;
  return idBase +
      notification.slot * idSpan +
      (day % _daySlots) * _minutesPerDay +
      at.hour * 60 +
      at.minute;
}

static Set<int> staleIds(Iterable<int> existing, Set<int> keep) => existing
    .where((id) => id >= idBase && id < idBase + totalSpan && !keep.contains(id))
    .toSet();
```

- **slot 0 保留给全局提醒**：`idFor` 在 slot = 0 时与现有公式完全一致，已排期的全局通知 id 不变，升级后不会残留或重复。
- `ScheduledNotification` 增加 `final int slot`（默认 0），`==` / `hashCode` 带上该字段。
- `pendingCount()` 的统计段上界同步改为 `idBase + totalSpan`。
- `immediateId` 仍在段外，重排不会动它。
- **撞 slot 的退化**：仅当同一分钟内有超过 1000 条条目提醒时才可能撞车。撞车时 `replaceAll` 保留先传入的那条 —— 调度器传入前按 `(at, slot, payload)` 排序，`payload` 形如 `item-reminder:<todoId>`，因此保留的是 todoId 字典序最小者，结果确定、不随机。

### 4.2 排期窗口与上限

| | horizonDays | limit |
|---|---|---|
| 全局提醒 | 2（不变） | 32 → **16** |
| 条目提醒 | **7** | **40** |
| 合计 | | ≤ 56 < iOS 64 条待发上限 |

- 条目提醒需要 7 天窗口：weekly 必须覆盖整整一周才能把所有勾选的星期都排进去。
- 超出上限时按时间升序截断。窗口滚动由既有机制保障：应用启动时与 `AppLifecycleState.resumed` 时都会触发重排（`todo_shell_page.dart`）。
- `ReminderPlanner.upcoming` 的默认 `limit` 由 32 改为 16，`horizonDays` 保持 2。

### 4.3 条目触发点与文案

`lib/features/item_reminder/domain/item_reminder_planner.dart` —— 纯函数，无 IO，可直接单测。

```dart
class ItemReminderOccurrence {
  const ItemReminderOccurrence({
    required this.at,
    required this.todoId,
    required this.reminderId,
  });
  final DateTime at;
  final String todoId;
  final String reminderId;
}

class ItemReminderMessage {
  const ItemReminderMessage({required this.title, required this.body});
  final String title;
  final String body;
}

class ItemReminderPlanner {
  static const int horizonDays = 7;
  static const int limit = 40;

  /// 从 [now] 起覆盖 [horizonDays] 天的全部触发点，按 (at, todoId) 升序。
  /// 只保留严格晚于 [now] 的时刻，因此已过期的 once 不会重复触发。
  static List<ItemReminderOccurrence> upcoming({
    required DateTime now,
    required List<ItemReminder> reminders,
    int horizonDays = 7,
    int limit = 40,
  });

  /// 标题 = 事项标题；正文 = 备注 ?? 分类名 ?? '待办提醒'。
  static ItemReminderMessage compose({
    required TodoItem item,
    Category? category,
  });
}
```

`upcoming` 规则：

- 过滤掉已软删除的提醒
- `once`：`at` 非空且 `at.isAfter(now)` → 一条
- `weekly`：逐日（`DateTime(now.year, now.month, now.day + day)`）判断 `occursOn`，命中则取 `hour:minute` 组合成时刻，`isAfter(now)` 才保留
- 排序 `(at, todoId)`，`take(limit)`

### 4.4 `ReminderScheduler.sync()` 改造

`ReminderScheduler` 新增两个依赖：`ItemReminderRepository itemReminders`、`CategoryRepository categories`。

`ReminderSyncReport` 增加字段：

```dart
class ReminderSyncReport {
  const ReminderSyncReport({
    required this.reason,
    required this.scheduled,
    this.itemScheduled = 0,
  });

  final ReminderSyncReason reason;
  final int scheduled;      // 全局提醒条数
  final int itemScheduled;  // 条目提醒条数

  bool get isScheduled => reason == ReminderSyncReason.scheduled;
  int get total => scheduled + itemScheduled;
}
```

新流程：

```
1. initialize() + permissionStatus()
   → denied：replaceAll(const [])，return noPermission      （与现状一致）
2. now = clock.now()
3. itemReminders = itemReminders.listForActiveTodos()
4. items = todos.listActive()
5. 排条目提醒（不受总开关影响）
   - occurrences = ItemReminderPlanner.upcoming(now, itemReminders)
   - 逐条按 todoId 找事项，找不到则跳过（JOIN 已过滤，理论上不会缺）
   - compose(item, category) → ScheduledNotification(slot: NotificationSlots.forTodo(todoId),
     payload: 'item-reminder:<todoId>')
6. enabled = settings.remindersEnabled()
   - false → reason = disabled，跳过第 7 步
7. enabled 为真：
   - schedules = reminders.list()
   - occurrences = ReminderPlanner.upcoming(now, schedules)
   - 空 → reason = noSchedules
   - 非空 → remindedIds = itemReminders 的 todoId 集合
            remaining = items 去掉 remindedIds
            message = remaining 为空且 items 非空
                      ? const ReminderMessage(title: '待办都已单独提醒', body: '今天没有需要统一提醒的事项。')
                      : ReminderPlanner.compose(active: remaining)
            逐条 ScheduledNotification(slot: 0, payload: 'reminder:<scheduleId>')
            reason = scheduled
8. planned 按 (at, slot, payload) 升序排序
9. replaceAll(planned)
10. return ReminderSyncReport(reason, scheduled, itemScheduled: planned 中 slot > 0 的条数)
```

关键行为变更：

- **权限检查提到最前面**：条目提醒也需要权限，`denied` 时全部清空。
- **总开关关闭不再清空排期**，只排条目提醒。现有测试「总开关关闭时清空排期且不读提醒时间 / `initializeCalls == 0`」需要随之更新。
- **全局文案排除已设提醒的条目**；全部被排除时用固定文案区分「本来就没有待办」与「待办都单独设了提醒」。

### 4.5 设置页文案

`ReminderSection`：

- 描述改为：「每天在设定时间用系统通知提醒你检查待办清单；单条事项的提醒在编辑事项时单独设置，不受此开关影响」
- 状态文案：

| reason | 文案 |
|---|---|
| scheduled | `已排期未来 {total} 条提醒（统一 {scheduled} + 条目 {itemScheduled}）` |
| disabled | `itemScheduled > 0` → `统一提醒已关闭，条目提醒已排期 {itemScheduled} 条`；否则 `统一提醒已关闭` |
| noPermission | `未获得通知权限，暂不提醒` |
| noSchedules | `itemScheduled > 0` → `没有启用中的提醒时间，条目提醒已排期 {itemScheduled} 条`；否则 `没有启用中的提醒时间` |

## 5. 界面

### 5.1 编辑对话框

`showTodoEditor(context, {TodoItem? item, required List<Category> categories, ItemReminder? reminder})`

`TodoDraft` 增加 `final ReminderDraft? reminder`（默认 null = 无提醒）。

```dart
// lib/features/item_reminder/presentation/reminder_draft.dart
sealed class ReminderDraft {
  const ReminderDraft();
}

class OnceReminderDraft extends ReminderDraft {
  const OnceReminderDraft({required this.at});
  final DateTime at;
}

class WeeklyReminderDraft extends ReminderDraft {
  const WeeklyReminderDraft({
    required this.weekdays,
    required this.hour,
    required this.minute,
  });
  final int weekdays;
  final int hour;
  final int minute;
}
```

新增「提醒」区块（沿用现有 `_FieldLabel` + `Wrap` + `AppChip` 版式）：

```
提醒
[无] [指定时间] [每周]

指定时间：
  [12月25日]  [09:30]        ← 两个 OutlinedButton，分别触发 showDatePicker / showTimePicker
  （若所选时刻早于当前时间，内联提示「该时间已过，保存后不会触发」，不拦截保存）

每周：
  [一] [二] [三] [四] [五] [六] [日]   ← AppChip 多选
  [09:30]
  （未选任何一天时，保存被拦截并显示「请至少选择一天」）
```

初始值：

- 编辑已有 `once` 提醒 → 模式 = 指定时间，`at` = 提醒的 `at`
- 编辑已有 `weekly` 提醒 → 模式 = 每周，勾选与时刻取提醒的值
- 无提醒 → 模式 = 无；用户首次切到「指定时间」时默认取「今天 09:30，已过则明天 09:30」；切到「每周」时默认勾选工作日（31）+ 09:30

### 5.2 列表卡片

`lib/features/item_reminder/presentation/widgets/reminder_tag.dart`

- 版式与 `DueBadge` / `_CompletedTag` 一致：高 22、圆角 `AppTokens.rXs`、图标 12px
- 图标 `Icons.notifications_none_rounded`，文案取 `ItemReminder.label`
- `once` 且 `at` 早于当前时间 → 文案追加 ` · 已过`，颜色用 `palette.textFaint`

`TodoCard` 增加 `final ItemReminder? reminder`（默认 null）；meta `Wrap` 里追加 `if (reminder != null) ReminderTag(reminder: reminder!)`，`hasMeta` 条件扩展为 `category != null || item.dueDate != null || completedAt != null || reminder != null`。卡片保持纯展示，不自己读 provider。

`todo_list_view.dart` watch `itemRemindersProvider` 后按 `item.id` 下发；`completed_list_view.dart` 与 `trash_list_view.dart` 不显示提醒 chip。

### 5.3 Provider 与写操作

```dart
// lib/features/item_reminder/presentation/item_reminder_providers.dart
final itemRemindersProvider = FutureProvider<Map<String, ItemReminder>>((ref) async {
  final repo = await ref.watch(itemReminderRepositoryProvider.future);
  return _unwrap(await repo.listAll());
});

class ItemReminderActions {
  const ItemReminderActions(this.ref);
  final WidgetRef ref;

  /// 保存提醒。成功后刷新 provider 并重排。
  Future<Result<ItemReminder>> save(String todoId, ReminderDraft draft);

  /// 取消提醒。没有提醒时视为成功。
  Future<Result<void>> remove(String todoId);
}
```

`lib/data/providers.dart` 增加 `itemReminderRepositoryProvider`（与既有仓储装配同风格）。

`TodoActions` 改造（`todo/presentation/providers.dart`）：

```dart
Future<Result<TodoItem>> create({
  required String title,
  String? note,
  DateTime? dueDate,
  String? categoryId,
  ReminderDraft? reminder,
});

Future<Result<TodoItem>> update(TodoItem item, {ReminderDraft? reminder});
```

- 先保存事项（`_run`），成功后再应用提醒：draft 非空 → `save`；draft 为 null → `remove`（新建时是 no-op，编辑时是用户选了「无」）
- 提醒保存失败时返回 `Failure`，事项本身已落库，界面提示失败可重试
- `invalidateTodoData` 追加 `ref.invalidate(itemRemindersProvider)`
- 事项与提醒各自触发一次 `reminderSyncProvider.request()`，由既有 400ms 防抖合并为一次重排

`todo_shell_page.dart` 的 `_openEditor`：编辑时先读 `itemRemindersProvider` 拿到该事项的提醒传给对话框（读取失败兜底为 null），保存时把 `draft.reminder` 透传给 `TodoActions`。

## 6. 备份

`BackupDocument`：

- 新增 `final List<ItemReminder> itemReminders`（默认 `const []`）
- `currentVersion` 1 → 2
- `toJson()` 输出 `itemReminders` 数组；条目字段 `id / todoId / mode / at / weekdays / hour / minute / createdAt / updatedAt / deletedAt`，`mode` 存字符串
- `decode()`：`version ≤ 2` 接受；`version == 1` 的备份没有 `itemReminders` 字段，`_readList` 对 null 返回 `const []`，因此旧备份可正常导入；`version > 2` 仍报错，旧版 app 导入新备份会明确提示升级，不会静默丢掉条目提醒

`BackupService`：

- 构造注入 `ItemReminderDao`
- 导出追加 `itemReminders: await itemReminderDao.queryAll(db)`
- 导入按 id 做 LWW 合并（与其它三类实体一致），`upsertRow` + `change_log` 记 `ChangeEntity.itemReminder`，计入 `BackupImportReport` 的 inserted / updated / skipped
- 引用了本地不存在事项的提醒行照常保留，调度时的 JOIN 会过滤掉

## 7. 测试策略

新增：

- `test/features/item_reminder/item_reminder_test.dart` —— `label` / `fullLabel` 各分支、`occursOn`、`weekdayBit`、`isValidTime`
- `test/features/item_reminder/item_reminder_planner_test.dart` —— once 已过期 / 未过期、weekly 掩码命中、跨周边界、排序稳定性、`limit` 截断、`compose` 三种正文来源
- `test/features/item_reminder/item_reminder_repository_impl_test.dart` —— 参数校验、每条最多一条（覆盖写 + 软删旧行）、内容相同幂等不记日志、`removeForTodo` 幂等、事项不存在时 `NotFoundException`、`change_log` 记录
- `test/features/item_reminder/item_reminder_dao_test.dart` —— `queryForActiveTodos` 过滤已完成 / 已软删除事项、`purgeForTodo(s)` 物理删除
- `test/support/fake_item_reminder_repository.dart` —— 内存版仓储，语义与实现对齐

修改：

- `test/platform/notifications/notification_ids_test.dart` —— slot 0 与旧公式一致、不同 slot 同分钟不冲突、slot 稳定性（同一 todoId 恒等）、段上界与 `immediateId` 不被清理、`staleIds` 跨 slot
- `test/features/reminder/reminder_scheduler_test.dart` —— 总开关关闭仍排条目提醒、无权限全部清空、已设提醒的条目不进全局文案、全部被排除时的固定文案、`itemScheduled` 计数、排序确定性
- `test/data/app_database_test.dart` —— schema 3 建表与 2 → 3 迁移
- `test/features/backup/backup_service_test.dart` —— v1 备份导入兼容（条目提醒为空）、v2 往返、v3 被拒绝、条目提醒 LWW 合并
- `test/features/todo/todo_repository_trash_test.dart` —— `purge` / `purgeAll` 物理删除对应提醒行
- `test/features/todo/presentation/todo_shell_test.dart` —— 编辑器三种模式与校验、卡片提醒 chip
- `test/support/fake_reminder_services.dart` —— `FakeNotificationService` 无需改动（slot 在 `ScheduledNotification` 上）

## 8. 文件清单

**新增**

- `lib/features/item_reminder/domain/item_reminder.dart`
- `lib/features/item_reminder/domain/item_reminder_planner.dart`
- `lib/features/item_reminder/domain/item_reminder_repository.dart`
- `lib/features/item_reminder/data/item_reminder_dao.dart`
- `lib/features/item_reminder/data/item_reminder_mapper.dart`
- `lib/features/item_reminder/data/item_reminder_repository_impl.dart`
- `lib/features/item_reminder/presentation/item_reminder_providers.dart`
- `lib/features/item_reminder/presentation/reminder_draft.dart`
- `lib/features/item_reminder/presentation/widgets/reminder_tag.dart`
- `test/support/fake_item_reminder_repository.dart`

**修改**

- `lib/data/app_database.dart` —— `schemaVersion` 3、`_createItemReminderTable`、`_migrate` 分支
- `lib/data/providers.dart` —— `itemReminderRepositoryProvider`
- `lib/features/sync/data/change_op.dart` —— `ChangeEntity.itemReminder`
- `lib/platform/notifications/notification_service.dart` —— `ScheduledNotification.slot`、`NotificationSlots`
- `lib/platform/notifications/local_notification_service.dart` —— `idFor` / `staleIds` / `pendingCount` / `immediateId`
- `lib/features/reminder/domain/reminder_planner.dart` —— 默认 `limit` 16
- `lib/features/reminder/application/reminder_scheduler.dart` —— 新依赖、新流程、`ReminderSyncReport.itemScheduled`
- `lib/features/reminder/presentation/reminder_providers.dart` —— 装配新依赖
- `lib/features/settings/presentation/widgets/reminder_section.dart` —— 描述与状态文案
- `lib/features/todo/data/todo_repository_impl.dart` —— `purge` / `purgeAll` 清理提醒行
- `lib/features/todo/presentation/todo_editor_dialog.dart` —— 提醒区块
- `lib/features/todo/presentation/providers.dart` —— `invalidateTodoData`、`TodoActions.create/update`
- `lib/features/todo/presentation/todo_list_view.dart` —— 下发提醒
- `lib/features/todo/presentation/todo_shell_page.dart` —— 打开编辑器与保存
- `lib/features/todo/presentation/widgets/todo_card.dart` —— `reminder` 参数与 chip
- `lib/features/backup/domain/backup_codec.dart` —— `itemReminders`、`currentVersion` 2
- `lib/features/backup/data/backup_service.dart` —— 导出与导入

## 9. 边界与已知取舍

- **once 过期后不自动清理**：保留配置，卡片标「已过」，用户可自行改期或删除。
- **两种模式的时间语义不同**：`once` 存绝对时刻（epoch ms），设备时区变化后仍在同一绝对时刻触发；`weekly` 存「星期 + 时:分」，始终跟随设备本地时区的墙上时间。
- **提醒与事项不原子**：提醒保存失败时事项已落库，界面提示失败；用户重新打开编辑器保存即可重试。
- **内容相同的重复保存是幂等的**：不写库、不记日志、不触发重排。
- **同分钟超过 1000 条条目提醒才会撞 slot**：撞车时确定性保留 todoId 最小的一条。
- **条目提醒额度 40 条**：超出时按时间升序截断，靠启动与回到前台的重排滚动补齐。
- **不实现点击通知跳转**：payload 只带上，与现有全局提醒一致。

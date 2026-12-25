# 条目级提醒 实施计划

**目标：** 每条待办可单独设置一条提醒（指定日期时间 / 每周多选 + 时刻），已设提醒的条目从全局提醒清单排除，全局提醒逻辑不变。

**架构：** 新增 `features/item_reminder` 垂直切片（domain 实体与纯函数 planner → data DAO/Mapper/仓储实现 → presentation provider/草稿/标签）。调度侧改造 `ReminderScheduler`：权限检查前置，条目提醒独立于全局总开关，通知 id 引入 slot 维度避免同分钟互相覆盖。备份格式版本 1 → 2。

**技术栈：** Flutter 3.50.4 / Dart 3.14.4、Riverpod 3.5.0、sqflite、flutter_local_notifications、`package:material_ui/material_ui.dart`

**上游规格：** `docs/specs/2026-12-25-item-reminder-design.md`

## 全局约束

- 分层单向依赖 `presentation → domain → data → platform`；仓储实现只在 `lib/data/providers.dart` 装配一次
- 所有可能失败的调用返回 `Result<T>`，不抛异常给 UI；UI 用 `describeError` 转提示
- 实体统一携带 UUID v7 主键与 `created_at` / `updated_at` / `deleted_at`；写操作同事务 append `change_log`
- DAO 方法首参数为 `DatabaseExecutor`，以便事务内复用
- 可空字段的 `copyWith` 用 `_unset` 哨兵区分「不传」与「显式清空」
- 纯函数（planner）不接触数据库、时钟与平台通道，必须可直接单测
- 每次改动后执行 `flutter test`；收尾执行 `dart format lib test` 与 `flutter analyze`
- 格式化命令：`~/development/flutter/bin/cache/dart-sdk/bin/dart format lib test`

## 任务 1：领域实体 `ItemReminder`

**涉及文件**
- 新建：`lib/features/item_reminder/domain/item_reminder.dart`
- 测试：`test/features/item_reminder/item_reminder_test.dart`

**产出接口**

```dart
enum ItemReminderMode { once, weekly;
  static ItemReminderMode fromWire(String value) =>
      ItemReminderMode.values.firstWhere((e) => e.name == value);
}

class ItemReminder {
  const ItemReminder({
    required this.id, required this.todoId, required this.mode,
    required this.at, required this.weekdays,
    required this.hour, required this.minute,
    required this.createdAt, required this.updatedAt, this.deletedAt,
  });

  static const int allWeekdays = 0x7F;   // 127
  static const int workdays = 0x1F;      // 31
  static int weekdayBit(int weekday) => 1 << (weekday - 1);
  static bool isValidTime(int hour, int minute);
  static bool isValidWeekdays(int weekdays);

  final String id; final String todoId; final ItemReminderMode mode;
  final DateTime? at; final int weekdays; final int hour; final int minute;
  final DateTime createdAt; final DateTime updatedAt; final DateTime? deletedAt;

  bool get isDeleted;
  bool occursOn(DateTime day);
  String get timeLabel;   // '09:30'
  String get label;       // '12月25日 09:30' / '每天 09:30' / '工作日 09:30' / '每周一、三 09:30'
  String get fullLabel;   // '2026年12月25日 09:30'
  ItemReminder copyWith({...});
}
```

- [ ] 步骤 1：写测试 —— `weekdayBit(1) == 1`、`weekdayBit(7) == 64`；`isValidTime(24, 0) == false`、`isValidWeekdays(0) == false`、`isValidWeekdays(128) == false`；`occursOn` 对 once 恒 false、对 weekly 按掩码；`label` 四种分支；`fullLabel`；`copyWith(at: null)` 显式清空、不传保持；`fromWire('once')` / 非法值抛 `StateError`
- [ ] 步骤 2：运行 `flutter test test/features/item_reminder/item_reminder_test.dart` —— 预期 FAIL（文件不存在）
- [ ] 步骤 3：实现 `item_reminder.dart`。`label` 的 weekly 分支：127 → `每天`，31 → `工作日`，否则按周一至周日顺序列出 `一、三`；`once` → `'${AppDate.formatShort(at!)} ${timeLabel}'`
- [ ] 步骤 4：重跑测试 —— 预期 PASS
- [ ] 步骤 5：`dart format lib test`

## 任务 2：`ItemReminderPlanner`

**涉及文件**
- 新建：`lib/features/item_reminder/domain/item_reminder_planner.dart`
- 测试：`test/features/item_reminder/item_reminder_planner_test.dart`

**产出接口**

```dart
class ItemReminderOccurrence {
  const ItemReminderOccurrence({required this.at, required this.todoId, required this.reminderId});
  final DateTime at; final String todoId; final String reminderId;
}

class ItemReminderMessage {
  const ItemReminderMessage({required this.title, required this.body});
  final String title; final String body;
}

class ItemReminderPlanner {
  static const int horizonDays = 7;
  static const int limit = 40;

  static List<ItemReminderOccurrence> upcoming({
    required DateTime now,
    required List<ItemReminder> reminders,
    int horizonDays = 7,
    int limit = 40,
  });

  static ItemReminderMessage compose({required TodoItem item, Category? category});
}
```

- [ ] 步骤 1：写测试 —— once 已过期不产出；once 未过期产出 1 条；weekly 只在勾选的星期产出；weekly 跨周边界（第 7 天）仍命中；已软删除的提醒被过滤；排序按 `(at, todoId)`；`limit` 截断；`compose` 依次取备注 / 分类名 / `'待办提醒'`
- [ ] 步骤 2：运行测试 —— 预期 FAIL
- [ ] 步骤 3：实现。`weekly` 逐日 `DateTime(now.year, now.month, now.day + day)`，命中 `occursOn` 后组合 `hour:minute`，仅保留 `isAfter(now)`
- [ ] 步骤 4：重跑测试 —— 预期 PASS
- [ ] 步骤 5：`dart format lib test`

## 任务 3：schema 3 与迁移

**涉及文件**
- 修改：`lib/data/app_database.dart`
- 测试：`test/data/app_database_test.dart`

- [ ] 步骤 1：改测试 —— 「建表包含四张业务表」改为包含 `item_reminders`；新增「2 → 3 迁移建出 item_reminders」：先用 `databaseFactoryFfi.openDatabase(path, options: OpenDatabaseOptions(version: 2, onCreate: 建旧 schema))` 造一个 v2 库，再 `AppDatabase.open` 同一路径，断言表存在
- [ ] 步骤 2：运行 `flutter test test/data/app_database_test.dart` —— 预期 FAIL
- [ ] 步骤 3：实现 —— `schemaVersion = 3`；新增 `_createItemReminderTable(DatabaseExecutor db)`（`CREATE TABLE IF NOT EXISTS` + 部分唯一索引 `WHERE deleted_at IS NULL`），在 `_createSchema` 末尾与 `_migrate` 的 `if (oldVersion < 3)` 分支各调用一次
- [ ] 步骤 4：重跑测试 —— 预期 PASS
- [ ] 步骤 5：`dart format lib test`

## 任务 4：Mapper 与 DAO

**涉及文件**
- 新建：`lib/features/item_reminder/data/item_reminder_mapper.dart`
- 新建：`lib/features/item_reminder/data/item_reminder_dao.dart`
- 测试：`test/features/item_reminder/item_reminder_dao_test.dart`

**产出接口**

```dart
class ItemReminderMapper {
  static ItemReminder fromRow(Map<String, Object?> row);
  static Map<String, Object?> toRow(ItemReminder reminder);
}

class ItemReminderDao {
  const ItemReminderDao();
  Future<List<ItemReminder>> queryActive(DatabaseExecutor db);
  Future<List<ItemReminder>> queryAll(DatabaseExecutor db);
  Future<List<ItemReminder>> queryForActiveTodos(DatabaseExecutor db);
  Future<ItemReminder?> findById(DatabaseExecutor db, String id);
  Future<ItemReminder?> findByTodoId(DatabaseExecutor db, String todoId);
  Future<void> insertRow(DatabaseExecutor db, ItemReminder reminder);
  Future<void> upsertRow(DatabaseExecutor db, ItemReminder reminder);
  Future<int> softDeleteRow(DatabaseExecutor db, {required String id, required DateTime at});
  Future<int> purgeForTodo(DatabaseExecutor db, String todoId);
  Future<int> purgeForTodos(DatabaseExecutor db, List<String> todoIds); // 空列表直接返回 0
  Future<int> countActive(DatabaseExecutor db);
}
```

- [ ] 步骤 1：写测试 —— `queryForActiveTodos` 过滤已完成事项、过滤已软删除事项、过滤已软删除提醒；`purgeForTodo` 物理删除该事项的全部行（含软删的）；`purgeForTodos([])` 返回 0 且不抛；`findByTodoId` 只返回未删除行；`upsertRow` 覆盖同 id
- [ ] 步骤 2：运行测试 —— 预期 FAIL
- [ ] 步骤 3：实现。`queryForActiveTodos` 用 JOIN：
  ```sql
  SELECT r.* FROM item_reminders r
  JOIN todo_items t ON t.id = r.todo_id
  WHERE r.deleted_at IS NULL AND t.deleted_at IS NULL AND t.status = 0
  ORDER BY r.todo_id ASC
  ```
- [ ] 步骤 4：重跑测试 —— 预期 PASS
- [ ] 步骤 5：`dart format lib test`

## 任务 5：仓储接口与实现

**涉及文件**
- 新建：`lib/features/item_reminder/domain/item_reminder_repository.dart`
- 新建：`lib/features/item_reminder/data/item_reminder_repository_impl.dart`
- 测试：`test/features/item_reminder/item_reminder_repository_impl_test.dart`

**产出接口**

```dart
abstract interface class ItemReminderRepository {
  Future<Result<Map<String, ItemReminder>>> listAll();
  Future<Result<List<ItemReminder>>> listForActiveTodos();
  Future<Result<ItemReminder?>> findByTodoId(String todoId);
  Future<Result<ItemReminder>> save({
    required String todoId,
    required ItemReminderMode mode,
    DateTime? at,
    int weekdays = 0,
    required int hour,
    required int minute,
  });
  Future<Result<void>> removeForTodo(String todoId);
}
```

- [ ] 步骤 1：写测试 —— 参数校验（非法时刻 / once 缺 at / once 带 weekdays / weekly 缺 weekdays / weekly 带 at）；事项不存在返回 `NotFoundException`；首次保存插入 1 行 + `change_log` insert；重复保存内容相同 → 不新增行、不追加日志、返回同一 id；保存内容不同 → 旧行软删 + 新行插入 + 日志 delete + insert；`removeForTodo` 软删并记日志；重复 `removeForTodo` 成功且不再记日志；`listAll` 以 todoId 为键且不含软删行
- [ ] 步骤 2：运行测试 —— 预期 FAIL
- [ ] 步骤 3：实现。`save` 在一个 `db.transaction` 内完成「查事项 → 查现有行 → 内容相同则直接返回 / 否则软删旧行 + 插入新行」，每步写操作 append `ChangeEntity.itemReminder`（任务 6 提供枚举值，本任务先加枚举）
- [ ] 步骤 4：重跑测试 —— 预期 PASS
- [ ] 步骤 5：`dart format lib test`

## 任务 6：`ChangeEntity.itemReminder`

**涉及文件**
- 修改：`lib/features/sync/data/change_op.dart`
- 测试：`test/features/sync/change_log_dao_test.dart`（追加一条断言）

- [ ] 步骤 1：测试追加 —— `ChangeEntity.fromWire('itemReminder')` 返回 `ChangeEntity.itemReminder`
- [ ] 步骤 2：运行测试 —— 预期 FAIL
- [ ] 步骤 3：枚举增加 `itemReminder`
- [ ] 步骤 4：重跑测试 —— 预期 PASS

## 任务 7：通知 slot 维度

**涉及文件**
- 修改：`lib/platform/notifications/notification_service.dart`
- 修改：`lib/platform/notifications/local_notification_service.dart`
- 测试：`test/platform/notifications/notification_ids_test.dart`

**产出接口**

```dart
// notification_service.dart
abstract final class NotificationSlots {
  static const int count = 1001;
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

class ScheduledNotification {
  const ScheduledNotification({
    required this.at, required this.title, required this.body,
    this.payload, this.slot = 0,
  });
  final int slot;   // == / hashCode 带上
}

// local_notification_service.dart
static const int idSpan = _daySlots * _minutesPerDay;           // 5760
static const int totalSpan = NotificationSlots.count * idSpan;  // 5,765,760
static const int immediateId = idBase + totalSpan;              // 5,774,860
static int idFor(ScheduledNotification n) => idBase + n.slot * idSpan
    + (day % _daySlots) * _minutesPerDay + n.at.hour * 60 + n.at.minute;
static Set<int> staleIds(Iterable<int> existing, Set<int> keep) => existing
    .where((id) => id >= idBase && id < idBase + totalSpan && !keep.contains(id))
    .toSet();
```

- [ ] 步骤 1：改测试 —— slot 0 的 id 与旧公式一致（`idBase + (day % 4) * 1440 + minuteOfDay`）；同分钟不同 slot 的 id 互不相同；`NotificationSlots.forTodo` 对同一 todoId 恒等、落在 `[1, 1000]`；id 落在 `[idBase, idBase + totalSpan)` 且不等于 `immediateId`；`staleIds` 清理跨 slot 的旧 id、且永不清理 `immediateId`；`pendingCount` 段上界（用 `totalSpan` 断言）
- [ ] 步骤 2：运行测试 —— 预期 FAIL
- [ ] 步骤 3：实现上述改动，`pendingCount()` 的过滤上界同步改为 `idBase + totalSpan`
- [ ] 步骤 4：重跑测试 —— 预期 PASS
- [ ] 步骤 5：`dart format lib test`

## 任务 8：全局提醒额度下调

**涉及文件**
- 修改：`lib/features/reminder/domain/reminder_planner.dart`
- 测试：`test/features/reminder/reminder_planner_test.dart`

- [ ] 步骤 1：测试追加 —— 默认 `limit` 为 16：造 20 个启用中的提醒时间，断言 `upcoming` 默认只产出 16 条
- [ ] 步骤 2：运行测试 —— 预期 FAIL
- [ ] 步骤 3：`upcoming` 的默认 `limit` 由 32 改为 16，`horizonDays` 保持 2
- [ ] 步骤 4：重跑测试 —— 预期 PASS

## 任务 9：`ReminderScheduler` 改造

**涉及文件**
- 修改：`lib/features/reminder/application/reminder_scheduler.dart`
- 新建：`test/support/fake_item_reminder_repository.dart`
- 测试：`test/features/reminder/reminder_scheduler_test.dart`

**产出接口**

```dart
class ReminderSyncReport {
  const ReminderSyncReport({
    required this.reason,
    required this.scheduled,
    this.itemScheduled = 0,
  });
  final ReminderSyncReason reason;
  final int scheduled;
  final int itemScheduled;
  bool get isScheduled => reason == ReminderSyncReason.scheduled;
  int get total => scheduled + itemScheduled;
}

class ReminderScheduler {
  ReminderScheduler({
    required this.reminders,
    required this.settings,
    required this.todos,
    required this.categories,       // 新增
    required this.itemReminders,    // 新增
    required this.notifications,
    required this.clock,
  });
}
```

- [ ] 步骤 1：写 `FakeItemReminderRepository`（内存版，语义与实现对齐：`save` 覆盖同 todoId、`removeForTodo` 幂等、`listForActiveTodos` 过滤已完成与已删除事项）与测试：
  - 无权限 → 全部清空，`reason == noPermission`
  - 总开关关闭 + 有条目提醒 → 仍排条目提醒，`reason == disabled`，`scheduled == 0`，`itemScheduled > 0`
  - 总开关关闭 + 无条目提醒 → 排期为空
  - 已设提醒的条目不进全局文案（正文不含该标题、条数不含它）
  - 全部待办都设了提醒 → 全局文案为「待办都已单独提醒」
  - 本来没有待办 → 全局文案仍为「待办清单已清空」
  - 条目通知的 `slot == NotificationSlots.forTodo(todoId)`、`payload == 'item-reminder:<todoId>'`、标题为事项标题
  - 传入顺序确定：同 `at` 时 slot 0 在前
  - `itemScheduled` 统计实际排入的条目通知数
- [ ] 步骤 2：运行测试 —— 预期 FAIL
- [ ] 步骤 3：按规格 4.4 改写 `sync()`：权限检查前置 → 读条目提醒与待办 → 排条目通知 → 按总开关决定是否排全局 → 排序 `(at, slot, payload)` → `replaceAll`
- [ ] 步骤 4：重跑测试 —— 预期 PASS
- [ ] 步骤 5：`dart format lib test`

## 任务 10：调度装配与设置页文案

**涉及文件**
- 修改：`lib/features/reminder/presentation/reminder_providers.dart`
- 修改：`lib/features/settings/presentation/widgets/reminder_section.dart`

- [ ] 步骤 1：`reminderSchedulerProvider` 注入 `categories` 与 `itemReminders`（来自 `data/providers.dart` 的 `categoryRepositoryProvider` / `itemReminderRepositoryProvider`，后者由任务 13 提供；本任务先加 provider）
- [ ] 步骤 2：`ReminderSection` 描述改为「每天在设定时间用系统通知提醒你检查待办清单；单条事项的提醒在编辑事项时单独设置，不受此开关影响」；`_statusText` 按规格 4.5 的四分支改写
- [ ] 步骤 3：运行 `flutter test test/features/settings/presentation/settings_view_test.dart` —— 预期 PASS（必要时同步断言文案）
- [ ] 步骤 4：`dart format lib test`

## 任务 11：彻底删除时清理提醒行

**涉及文件**
- 修改：`lib/features/todo/data/todo_repository_impl.dart`
- 测试：`test/features/todo/todo_repository_trash_test.dart`

- [ ] 步骤 1：测试追加 —— 事项带提醒时 `purge` 后 `item_reminders` 无该 todoId 的行；`purgeAll` 后全部清空；活跃事项的提醒不受影响
- [ ] 步骤 2：运行测试 —— 预期 FAIL
- [ ] 步骤 3：`TodoRepositoryImpl` 注入 `ItemReminderDao`（默认 `const ItemReminderDao()`），在 `purge` 事务内调 `purgeForTodo`、`purgeAll` 事务内调 `purgeForTodos(ids)`
- [ ] 步骤 4：重跑测试 —— 预期 PASS
- [ ] 步骤 5：`dart format lib test`

## 任务 12：备份格式 2

**涉及文件**
- 修改：`lib/features/backup/domain/backup_codec.dart`
- 修改：`lib/features/backup/data/backup_service.dart`
- 测试：`test/features/backup/backup_service_test.dart`

- [ ] 步骤 1：改测试 —— 导出含 `itemReminders`；v1 备份（无该字段）导入成功且条目提醒为空；v2 往返一致；`version: 3` 被拒绝；条目提醒 LWW 合并（备份更新覆盖本地、较旧保留本地）；导入写 `change_log` 且 `entity_type == 'itemReminder'`
- [ ] 步骤 2：运行测试 —— 预期 FAIL
- [ ] 步骤 3：`BackupDocument` 增加 `final List<ItemReminder> itemReminders = const []`、`currentVersion = 2`、`toJson` / `decode` 双向映射（`mode` 存字符串）；`BackupService` 注入 `ItemReminderDao`，导出调 `queryAll`、导入按 LWW `upsertRow` + `change_log`
- [ ] 步骤 4：重跑测试 —— 预期 PASS
- [ ] 步骤 5：`dart format lib test`

## 任务 13：Provider 与草稿

**涉及文件**
- 修改：`lib/data/providers.dart`
- 新建：`lib/features/item_reminder/presentation/item_reminder_providers.dart`
- 新建：`lib/features/item_reminder/presentation/reminder_draft.dart`

**产出接口**

```dart
// data/providers.dart
final itemReminderRepositoryProvider = FutureProvider<ItemReminderRepository>((ref) async {
  final db = await ref.watch(databaseProvider.future);
  return ItemReminderRepositoryImpl(db: db, clock: const SystemClock());
});

// reminder_draft.dart
sealed class ReminderDraft { const ReminderDraft(); }
class OnceReminderDraft extends ReminderDraft {
  const OnceReminderDraft({required this.at});
  final DateTime at;
}
class WeeklyReminderDraft extends ReminderDraft {
  const WeeklyReminderDraft({required this.weekdays, required this.hour, required this.minute});
  final int weekdays; final int hour; final int minute;
}

// item_reminder_providers.dart
final itemRemindersProvider = FutureProvider<Map<String, ItemReminder>>((ref) async {...});

class ItemReminderActions {
  const ItemReminderActions(this.ref);
  final WidgetRef ref;
  Future<Result<ItemReminder>> save(String todoId, ReminderDraft draft);
  Future<Result<void>> remove(String todoId);
}
```

- [ ] 步骤 1：实现 `ReminderDraft` 与 `itemReminderRepositoryProvider`
- [ ] 步骤 2：实现 `itemRemindersProvider`（`listAll()`）与 `ItemReminderActions`：`save` 把草稿转成仓储参数（once → `at` + `hour/minute` 取自 `at`；weekly → `weekdays` + `hour/minute`），成功后 `ref.invalidate(itemRemindersProvider)` + `ref.read(reminderSyncProvider.notifier).request()`
- [ ] 步骤 3：`dart format lib test`

## 任务 14：编辑器提醒区块

**涉及文件**
- 修改：`lib/features/todo/presentation/todo_editor_dialog.dart`
- 测试：`test/features/todo/presentation/todo_editor_test.dart`（新建）

**接口变更**

```dart
class TodoDraft {
  const TodoDraft({
    required this.title, required this.note,
    required this.dueDate, required this.categoryId,
    this.reminder,
  });
  final ReminderDraft? reminder;
}

Future<TodoDraft?> showTodoEditor(
  BuildContext context, {
  TodoItem? item,
  required List<Category> categories,
  ItemReminder? reminder,
});
```

- [ ] 步骤 1：写 widget 测试 —— 默认选中「无」；切到「指定时间」出现日期与时间按钮，保存后 `draft.reminder` 为 `OnceReminderDraft` 且时刻正确；切到「每周」后不选任何一天点保存 → 出现「请至少选择一天」且不关闭对话框；勾选周一与周三 → `draft.reminder` 为 `WeeklyReminderDraft(weekdays: 5, ...)`；传入已有 `once` 提醒时初始选中「指定时间」并回填时刻；传入已有 `weekly` 提醒时回填勾选与时刻；选「无」保存 → `draft.reminder == null`
- [ ] 步骤 2：运行测试 —— 预期 FAIL
- [ ] 步骤 3：实现区块（沿用 `_FieldLabel` + `Wrap` + `AppChip`）：模式 chip「无 / 指定时间 / 每周」；指定时间用两个 `OutlinedButton` 触发 `showDatePicker` / `showTimePicker`，时刻早于当前时间时显示内联提示但不拦截保存；每周用 7 个 `AppChip` 多选 + 时间按钮；未选任何一天时 `_submit` 拦截
- [ ] 步骤 4：重跑测试 —— 预期 PASS
- [ ] 步骤 5：`dart format lib test`

## 任务 15：卡片标签与列表下发

**涉及文件**
- 新建：`lib/features/item_reminder/presentation/widgets/reminder_tag.dart`
- 修改：`lib/features/todo/presentation/widgets/todo_card.dart`
- 修改：`lib/features/todo/presentation/todo_list_view.dart`
- 测试：`test/features/todo/presentation/todo_shell_test.dart`

- [ ] 步骤 1：测试追加 —— 待办卡片展示提醒文案（`每周一、三 09:30`）；once 已过期时文案含「已过」；已完成页不展示提醒标签
- [ ] 步骤 2：运行测试 —— 预期 FAIL
- [ ] 步骤 3：实现 `ReminderTag`（高 22、圆角 `AppTokens.rXs`、图标 12px，`once` 且已过期用 `palette.textFaint` 并追加 ` · 已过`）；`TodoCard` 增加 `final ItemReminder? reminder`（默认 null）并入 `hasMeta` 与 meta `Wrap`；`todo_list_view` watch `itemRemindersProvider` 后按 `item.id` 下发
- [ ] 步骤 4：重跑测试 —— 预期 PASS
- [ ] 步骤 5：`dart format lib test`

## 任务 16：页面接线

**涉及文件**
- 修改：`lib/features/todo/presentation/providers.dart`
- 修改：`lib/features/todo/presentation/todo_shell_page.dart`

- [ ] 步骤 1：`TodoActions.create` 增加 `ReminderDraft? reminder`、`update` 增加 `{ReminderDraft? reminder}`；先保存事项，成功后应用提醒（draft 非空 → `save`，null → `remove`）；提醒失败时返回 `Failure`（事项已落库）；`invalidateTodoData` 追加 `ref.invalidate(itemRemindersProvider)`
- [ ] 步骤 2：`todo_shell_page.dart` 的 `_openEditor` 先读 `itemRemindersProvider`（失败兜底 null）传给 `showTodoEditor`，保存时把 `draft.reminder` 透传给 `TodoActions`
- [ ] 步骤 3：测试追加 —— 编辑事项时把提醒从「无」改为「每周」后，`itemRemindersProvider` 能读到新提醒；改为「无」后读不到
- [ ] 步骤 4：运行 `flutter test` —— 预期 PASS
- [ ] 步骤 5：`dart format lib test`

## 任务 17：收尾验证

- [ ] 步骤 1：`flutter test` —— 全量通过
- [ ] 步骤 2：`~/development/flutter/bin/cache/dart-sdk/bin/dart format lib test` —— 无待格式化文件
- [ ] 步骤 3：`flutter analyze` —— 无 issue
- [ ] 步骤 4：只读核对真实库迁移：备份 `~/Library/Containers/.../wtnotes.db` 后，用只读 sqlite3 确认 `schemaVersion` 期望值；不在用户库上做任何写操作

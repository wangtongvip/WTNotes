# macOS 打磨设计：回收站、二次确认与图标

**日期**：2026-12-25
**上游规格**：`docs/specs/2026-12-23-todo-app-design.md`
**优先级约束**：macOS 优先达到商用级，其余端后置（见记忆「WTNotes 优先 macOS 达商用级后再做其他端」）
**状态**：已确认

## 1. 目标与范围

本轮把 macOS 端打磨到可交付状态，覆盖四项需求：

1. 删除列表条目需要二次确认
2. 勾选完成需要二次确认
3. 删除后进入回收站，回收站可清空或彻底删除某一条
4. 设置里的任何删除动作都需要二次确认
5. 重新设计 App 图标（优雅简洁）

**已确认的决策**

| 决策 | 结论 |
|---|---|
| 回收站范围 | 仅待办条目。分类与提醒时间的删除**不进**回收站，只需二次确认 |
| 回收站恢复 | 支持恢复到待办列表，回到原优先级位置 |
| 确认强度 | 所有状态变更每次确认，不提供「不再询问」跳过 |
| 图标 | 候选 A：深靛蓝到紫渐变底 + 居中白色对勾 |
| 运行验证 | 分次授权：自动测试与构建先做完，需要看真实界面时先问用户 |

**范围外**

- 分类 / 提醒时间的回收站
- 数据库 schema 升级（回收站完全复用现有 `deleted_at`，`schemaVersion` 保持 2）
- 提醒调度逻辑（不动）
- Android / iOS / 鸿蒙 / Windows 侧的任何改动

## 2. 回收站

### 2.1 数据模型

复用现有软删除字段，不新增列、不升版本：

- `todo_items.deleted_at IS NOT NULL` 即「在回收站」
- 现有索引 `idx_todo_active(deleted_at, status, position)` 可直接服务回收站查询
- 物理删除（purge）后该行从表中移除，备份导出（`queryAll`）也随之不再包含

### 2.2 数据访问层

`TodoDao` 新增四个方法（首参数仍为 `DatabaseExecutor`，可在事务内复用）：

```dart
/// 回收站列表：已软删除，按删除时间倒序。
Future<List<TodoItem>> queryDeleted(
  DatabaseExecutor db, {
  String? categoryId,
  String? keyword,
});

/// 已删除事项的 id，用于批量物理删除时逐条记变更日志。
Future<List<String>> deletedIds(DatabaseExecutor db);

/// 从回收站恢复：清空 deleted_at 并刷新 updated_at。
Future<int> restoreRow(DatabaseExecutor db, {required String id, required DateTime at});

/// 彻底删除一条已删除事项。活跃事项不受影响（WHERE 带 deleted_at IS NOT NULL）。
Future<int> purgeRow(DatabaseExecutor db, String id);

/// 清空回收站。活跃事项不受影响。
Future<int> purgeAllDeleted(DatabaseExecutor db);
```

排序约定：`deleted_at DESC, id ASC`（最近删除的在前；同一毫秒内按 id 稳定排序）。

### 2.3 仓储接口

`TodoRepository` 新增四个方法：

```dart
/// 回收站事项，按删除时间倒序。支持分类与关键字过滤。
Future<Result<List<TodoItem>>> listDeleted({String? categoryId, String? keyword});

/// 从回收站恢复到原 position。事项不在回收站时返回 NotFoundException。
Future<Result<TodoItem>> restore(String id);

/// 彻底删除一条回收站事项。事项不在回收站时返回 NotFoundException。
Future<Result<void>> purge(String id);

/// 清空回收站。活跃事项不受影响。
Future<Result<void>> purgeAll();
```

### 2.4 关键语义

| 语义 | 约定 | 理由 |
|---|---|---|
| 恢复后的 position | **保留原 position**，不追加到末尾 | 用户预期「回到原来的位置」；排序用 `position ASC, created_at ASC, id ASC` 稳定兜住并列 |
| 恢复后的状态 | 保持删除前的 `status`（已完成的事项恢复后仍在已完成列表） | 回收站不改变完成状态，避免二次语义混淆 |
| 恢复的 `updated_at` | 刷新为当前时间 | LWW 合并需要「恢复」这一变更传播到其他端 |
| `change_log` 记录 | 恢复记 `ChangeOp.update`；彻底删除与清空逐条记 `ChangeOp.delete` | 复用现有 op 枚举，不新增取值，避免破坏 `ChangeOp.fromWire` |
| 活跃事项保护 | `purge` / `purgeAll` 的 SQL 必须带 `deleted_at IS NOT NULL`；`restore` 必须带 `deleted_at IS NOT NULL` | 防止误用把活跃事项物理删除或把活跃事项当回收站项处理 |
| 与备份的关系 | 回收站内容仍在导出范围内（`queryAll` 含已删除）；彻底删除后不再出现 | 备份是数据保全手段，回收站是删除缓冲，两者不冲突 |

### 2.5 表现层 provider

`lib/features/todo/presentation/providers.dart` 新增：

```dart
/// 回收站筛选条件，与待办页、已完成页互相独立。
final trashFilterProvider =
    NotifierProvider<TodoFilterNotifier, TodoFilter>(TodoFilterNotifier.new);

/// 回收站列表，受 trashFilterProvider 过滤。
final trashTodosProvider = FutureProvider<List<TodoItem>>((ref) async { ... });

/// 回收站条目数，不受筛选影响，用于导航徽标。
final trashCountProvider = FutureProvider<int>((ref) async { ... });
```

`invalidateTodoData` 必须同时失效 `trashTodosProvider` 与 `trashCountProvider`；`TodoActions` 新增 `restore` / `purge` / `purgeAll` 三个写操作，成功后统一走既有 `_refresh()`（含提醒重排）。

`test/support/fake_repositories.dart` 的内存仓储同步实现四个新方法，否则依赖它的 widget 测试无法编译。

## 3. 二次确认

### 3.1 统一组件

新增 `lib/ui/confirm_dialog.dart`：

```dart
/// 危险操作二次确认。返回 true 表示用户确认。
Future<bool> showConfirmDialog(
  BuildContext context, {
  required String title,
  required String message,
  required String confirmLabel,
  String cancelLabel = '取消',
});
```

- 复用现有 `AlertDialog` 视觉：取消为 `TextButton`，确认为 `FilledButton`（`palette.overdue` 底 + `palette.onOverdue` 字）
- `destructive` 语义由调用方的文案承载，组件不做额外分支
- 键盘：`Esc` 取消（`AlertDialog` 默认行为），`Enter` 触发默认按钮

### 3.2 确认清单

全部 10 处，每次都弹，不提供跳过：

| # | 入口 | 标题 | 说明 | 确认按钮 |
|---|---|---|---|---|
| 1 | 待办页删除条目 | 删除「{title}」？ | 事项会移入回收站，可随时恢复。 | 移入回收站 |
| 2 | 待办页勾选完成 | 标记为已完成？ | 「{title}」将移入已完成列表。 | 标记完成 |
| 3 | 已完成页撤销完成 | 撤销完成？ | 「{title}」将回到待办列表原位置。 | 撤销完成 |
| 4 | 已完成页删除条目 | 删除「{title}」？ | 事项会移入回收站，可随时恢复。 | 移入回收站 |
| 5 | 已完成页清空 | 清空已完成？ | 全部 {n} 项将移入回收站，可随时恢复。 | 移入回收站 |
| 6 | 回收站彻底删除单条 | 彻底删除「{title}」？ | 此操作不可撤销。 | 彻底删除 |
| 7 | 回收站清空 | 清空回收站？ | 全部 {n} 项将被永久删除，不可撤销。 | 全部删除 |
| 8 | 设置-分类删除 | 删除分类「{name}」？ | 分类下的待办不会被删除，只是变为无分类。 | 删除 |
| 9 | 设置-提醒时间删除 | 删除提醒时间 {label}？ | 该时间的提醒将不再触发。 | 删除 |
| 10 | 设置-清空已完成（若存在入口） | — | 当前设置页无此入口，不涉及 | — |

### 3.3 连带调整

- **移除「已标记完成」toast 的「撤销」action**：撤销完成现在必须确认，toast 上的即时撤销会绕过确认语义。撤销统一走已完成页。
- **已完成页「清空」文案**：从「此操作不可撤销」改为「将移入回收站，可随时恢复」。
- **分类删除文案**：保持现状（分类不进回收站，说明仍准确）。
- **提醒时间删除**：新增确认弹窗。

## 4. 回收站界面

### 4.1 导航

`todo_shell_page.dart` 的视图由 3 项扩为 4 项，索引顺序：

| 索引 | 视图 | 侧边栏图标 | 徽标 |
|---|---|---|---|
| 0 | 待办 | `inbox_outlined` / `inbox_rounded` | 未完成数 |
| 1 | 已完成 | `check_circle_outline_rounded` / `check_circle_rounded` | 已完成数 |
| 2 | 回收站 | `delete_outline_rounded` / `delete_rounded` | 回收站数 |
| 3 | 设置 | `settings_outlined` / `settings_rounded` | — |

- 宽屏侧边栏与窄屏底部导航同步为 4 项
- 回收站徽标仅在数量 > 0 时显示
- FAB 仍只在窄屏且处于待办页时显示

### 4.2 页面

新增 `lib/features/todo/presentation/trash_list_view.dart`：

- `SectionHeader`：eyebrow `回收站`、title `已删除`、subtitle `{n} 项`、action 为「清空」按钮（数量 > 0 时）
- 搜索框（`AppSearchField`，hint `搜索已删除`）+ 分类筛选（`CategoryChipBar`），与另外两页独立
- 列表项为新增的 `TrashCard`
- 空态：
  - 无筛选且为空：图标 `delete_outline_rounded`、标题「回收站是空的」、说明「删除的事项会保留在这里，可随时恢复或彻底删除」
  - 有筛选但无结果：沿用「没有匹配的事项」+「清除筛选」

新增 `lib/features/todo/presentation/widgets/trash_card.dart`：

- 展示：标题（删除线，弱化色）、分类标签、备注、「删除于 {时间}」
- 操作：恢复（`Icons.restore_rounded`，tooltip「恢复」）、彻底删除（`Icons.delete_forever_outlined`，tooltip「彻底删除」）
- **不含**勾选圈、不含拖拽手柄（回收站不可排序、不可完成）
- 整行点击不进入编辑（回收站只读，避免在回收站里改数据）

## 5. 图标

### 5.1 设计方向

候选 A：深靛蓝到紫的渐变圆角方形 + 居中白色对勾。最克制、最接近系统级工具质感，浅色与深色壁纸上都压得住。

### 5.2 制作管线

新增 `tool/make_app_icon.swift`（Swift + CoreGraphics + ImageIO），输入源图、输出到 `macos/Runner/Assets.xcassets/AppIcon.appiconset/`：

1. 读入 1024×1024 源图
2. 自动检测四周纯色背景边距并裁出图标主体（从四角采样背景色，向内扫描到首个非背景像素）
3. 按 macOS 图标规范重排：1024 画布内主体 824×824、居中（四周各 100 留白），主体圆角半径约 185
4. 圆角外填透明
5. 按整张 1024 画布等比缩放输出 7 个尺寸：16 / 32 / 64 / 128 / 256 / 512 / 1024
6. 源图保存到 `tool/icon/icon_source.png` 以便复现（不进 `pubspec.yaml` 的 assets，不打包进 App）

`Contents.json` 无需改动（文件名与尺寸声明已匹配）。

### 5.3 校验

- 产物尺寸与 alpha 通道：`sips -g pixelWidth -g pixelHeight -g hasAlpha`
- 构建后确认图标入包：`build/macos/Build/Products/Debug/WTNotes.app/Contents/Resources/AppIcon.icns` 存在且非空
- 真实观感（Dock / 访达）需运行应用观察，属分次授权范围

## 6. 测试与验证策略

**单元 / 集成测试（真实 SQLite）** — `test/features/todo/todo_repository_trash_test.dart`

- `listDeleted`：只返回已删除、按 `deleted_at` 倒序、支持分类与关键字过滤
- `restore`：`deleted_at` 清空、position 保留、`updated_at` 刷新、`change_log` 记 `update`、恢复后出现在 `listActive` / `listCompleted`
- `restore` 对活跃事项 → `NotFoundException`
- `purge`：行被物理删除、`listDeleted` 与 `queryAll` 均不再包含、`change_log` 记 `delete`
- `purge` 对活跃事项 → `NotFoundException`（保护生效）
- `purgeAll`：全部已删除被物理删除、活跃事项不受影响、逐条记 `change_log`

**Widget 测试**

- `test/ui/confirm_dialog_test.dart`：标题 / 说明 / 按钮文案、取消返回 false、确认返回 true
- `test/features/todo/presentation/trash_list_view_test.dart`：渲染与空态、恢复、彻底删除（确认后执行、取消不执行）、清空（确认后执行）、搜索与分类筛选
- 现有 `todo_shell_test.dart` / `todo_shell_golden_test.dart` 更新：4 个导航项、回收站徽标、确认弹窗；golden 用 `--update-goldens` 重新生成

**静态核验**

- `flutter analyze` 零问题
- `flutter test` 全绿
- `flutter build macos --debug` 成功
- 图标产物校验（见 5.3）

**真实运行验证（分次授权）**

需要用户明确同意后执行，每次几分钟，验完立即归还焦点：

- 删除 / 完成 / 撤销 / 清空 的确认弹窗观感与文案
- 回收站列表、恢复、彻底删除、清空
- 侧边栏 4 项与徽标
- Dock 与访达中的图标观感

## 7. 风险

1. **golden 基准大面积变化**：导航由 3 项变 4 项、弹窗新增，现有 golden 全部失配。属预期，`--update-goldens` 重新生成后需目视复核。
2. **确认弹窗显著增加操作步数**：这是用户明确要求的取舍，不提供跳过开关。
3. **恢复后 position 并列**：若原 position 已被其他活跃事项占用，顺序由 `created_at` 决定，可能与用户记忆中的位置略有偏差。属可接受语义。
4. **图标自动裁边依赖源图背景为纯色**：若源图带渐变背景或阴影，裁边可能不准，需人工检查产物并按需调整脚本参数。

## 8. 分类删除：占用条目改派（2026-12-25 追加）

### 8.1 背景

`todo_items.category_id` **没有外键约束**。删除分类后，事项仍保留已删除分类的 id：UI 用 `categoryMap[item.categoryId]` 查不到就当成「无分类」显示，但数据里留着悬空 id —— 回收站恢复、备份导入导出与未来的同步都会把它带出去。删除分类时必须显式处理占用条目。

### 8.2 决策

| 决策 | 结论 |
|---|---|
| 占用范围 | 全部：未完成 + 已完成 + 回收站（`WHERE category_id = ?`，不过滤 `deleted_at` 与 `status`） |
| 两种处理方式 | ① 统一替换成一个分类；② 逐条指定新分类。同一对话框内分段切换 |
| 目标分类来源 | 其他现有分类 + 「无分类」+「＋ 新建分类…」（选中后当场创建并自动选中） |
| 逐条模式初值 | 全部默认「无分类」，用户只改想改的那几条；提交按钮始终可用 |
| 占用为空时 | 不弹改派对话框，走普通二次确认 |
| 分类本身 | 仍不进回收站，删除后不可恢复 |
| 原子性 | 改派 + 软删除分类在同一事务；任一条校验失败整体回滚 |

### 8.3 数据层

`TodoDao` 新增两个方法：

```dart
/// 占用指定分类的全部事项（含已完成与回收站），按创建时间升序。
Future<List<TodoItem>> queryByCategory(DatabaseExecutor db, String categoryId);

/// 改派事项分类并刷新 updated_at。[categoryId] 为 null 表示改为无分类。
Future<int> reassignCategory(
  DatabaseExecutor db, {
  required String id,
  required String? categoryId,
  required DateTime at,
});
```

### 8.4 应用层

新增 `lib/features/category/application/category_deletion_service.dart`。删除分类跨两个实体（分类 + 事项），放不进任何单一仓储，因此独立成一个应用层服务，持有 `CategoryDao` + `TodoDao` + `ChangeLogDao`，由它独占事务：

```dart
/// 占用 [categoryId] 的全部事项。分类不存在或已删除时返回 NotFoundException。
Future<Result<List<TodoItem>>> listOccupied(String categoryId);

/// 在同一事务内改派事项并软删除分类。
///
/// [assignments] 必须**恰好**覆盖当前占用该分类的全部事项 id（键为事项 id，
/// 值为目标分类 id，null 表示无分类）：
/// - 出现不属于该分类的 id → InvalidArgumentException
/// - 缺少任一占用事项的 id → InvalidArgumentException
/// - 目标分类不存在 / 已删除 / 就是待删除的分类 → NotFoundException / InvalidArgumentException
///
/// 改派逐条记 `ChangeEntity.todo` + `ChangeOp.update`，分类软删除记
/// `ChangeEntity.category` + `ChangeOp.delete`。
Future<Result<void>> deleteWithReassignment({
  required String categoryId,
  required Map<String, String?> assignments,
});
```

`lib/data/providers.dart` 新增 `categoryDeletionServiceProvider`（装配 `db` + `SystemClock`）。

### 8.5 表现层

`CategoryActions` 新增 `occupied(categoryId)` 与 `removeWithReassignment({categoryId, assignments})`，成功后失效 `categoriesProvider`、`diagnosticsProvider` 与 `invalidateTodoData`；原 `remove` 从 UI 路径移除，避免两条删除路径并存。

新增 `lib/features/settings/presentation/widgets/category_deletion_dialog.dart`：

```dart
/// 删除分类前的改派结果。
class CategoryDeletionPlan {
  const CategoryDeletionPlan(this.assignments);
  final Map<String, String?> assignments;
}

Future<CategoryDeletionPlan?> showCategoryDeletionDialog(
  BuildContext context, {
  required Category category,
  required List<TodoItem> occupied,
});
```

- 标题「删除分类「{name}」？」；说明「有 {n} 项事项正在使用这个分类，请选择如何处理」
- 分段切换：统一替换 / 逐条指定
- 统一替换：一个目标下拉 + 说明「全部 {n} 项将改为「{目标}」」
- 逐条指定：受限高度滚动列表，每行 = 标题 + 状态标签（待办 / 已完成 / 回收站）+ 目标下拉
- 下拉项：无分类、其他现有分类、「＋ 新建分类…」。选中「＋ 新建分类…」后打开现有 `showCategoryEditor`，创建成功即自动选中该新分类；取消或失败则回退原选择
- 底部：取消 / 删除分类（`palette.overdue` 危险按钮）
- 分类下拉数据来自 `categoriesProvider`（`CategoryActions.create` 会失效它），排除待删除分类自身

`CategorySection._delete` 新流程：先 `occupied`；为空 → `showConfirmDialog`（标题「删除分类「{name}」？」、说明「该分类下没有事项。删除后无法恢复。」、确认「删除」）；非空 → `showCategoryDeletionDialog` → 拿到 plan 后 `removeWithReassignment`。

### 8.6 测试

`test/features/category/category_deletion_service_test.dart`（真实 SQLite）：

- `listOccupied`：返回未完成 + 已完成 + 已软删除事项；不含其他分类事项；分类不存在 → `NotFoundException`
- `deleteWithReassignment`：事项分类按 assignments 改派（含 null → 无分类）、`updated_at` 刷新、分类被软删除、`change_log` 逐条记 todo `update` + category `delete`
- 缺少某个占用事项的 id → `InvalidArgumentException`，且事务回滚（分类仍在、事项分类未变）
- assignments 含不属于该分类的 id → `InvalidArgumentException` + 回滚
- 目标分类为待删除分类自身 → `InvalidArgumentException`
- 目标分类不存在 → `NotFoundException`
- 空 assignments + 无占用事项 → 分类正常软删除


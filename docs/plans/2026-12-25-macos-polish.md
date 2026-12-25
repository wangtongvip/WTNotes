# macOS 打磨实施计划（回收站 · 二次确认 · 分类改派 · 图标）

**目标：** 把 macOS 端打磨到可交付状态 —— 删除与完成都需二次确认、删除进入可恢复的回收站、删除分类时显式处理占用条目、换上新图标。

**架构：** 回收站完全复用现有 `todo_items.deleted_at`，不升 schema。删除分类跨两个实体（分类 + 事项），放不进任何单一仓储，新增应用层服务 `CategoryDeletionService` 独占事务。所有危险操作统一走 `lib/ui/confirm_dialog.dart`。

**技术栈：** Flutter 3.50.4 / Dart 3.14.4、Riverpod 3.5.0、sqflite_common 2.5.19（测试用 sqflite_common_ffi）、`package:material_ui/material_ui.dart`。

## 全局约束

- 不新增 `ChangeOp` / `ChangeEntity` 取值（`fromWire` 用 `firstWhere` 无兜底，新增会破坏解析）
- 不升 `AppDatabase.schemaVersion`（保持 2）
- 不新增生产依赖；`sqflite_common_ffi` 只留在 dev_dependencies
- 分类与提醒时间的删除**不进**回收站
- 恢复保留原 `position` 与删除前的 `status`
- `purge` / `purgeAll` / `restore` 的 SQL 必须带 `deleted_at IS NOT NULL`，活跃事项不受影响
- 所有状态变更每次都确认，不提供「不再询问」跳过
- 组件内禁止裸数字间距，用 `AppTokens`
- 本工程不在 git 下，用「检查点」代替提交：每个任务末尾跑格式化 + analyze + 相关测试
- 格式化直接用 `~/development/flutter/bin/cache/dart-sdk/bin/dart format lib test`（走 flutter wrapper 会因沙盒禁写 SDK cache 报 Operation not permitted）
- 验证不得干扰用户正常使用电脑；需要看真实界面时先征得同意

## 任务 1：确认弹窗组件

**涉及文件**

- 新建：`lib/ui/confirm_dialog.dart`
- 测试：`test/ui/confirm_dialog_test.dart`

**接口契约**

- 产出：`Future<bool> showConfirmDialog(BuildContext context, {required String title, required String message, required String confirmLabel, String cancelLabel = '取消'})`。返回 `true` 表示确认；取消、`Esc`、点击遮罩一律返回 `false`。取消为 `TextButton`，确认为 `FilledButton`（`palette.overdue` 底 + `palette.onOverdue` 字）。

- [ ] 步骤 1：写失败测试 —— 标题 / 说明 / 两个按钮文案可见；点取消返回 `false`；点确认返回 `true`
- [ ] 步骤 2：`flutter test test/ui/confirm_dialog_test.dart` → FAIL（`showConfirmDialog` 未定义）
- [ ] 步骤 3：按契约实现，封装 `showDialog<bool>`，`result ?? false`
- [ ] 步骤 4：重跑 → PASS
- [ ] 步骤 5：检查点（format + analyze）

## 任务 2：回收站与分类占用 DAO

**涉及文件**

- 修改：`lib/features/todo/data/todo_dao.dart`
- 测试：`test/features/todo/todo_dao_test.dart`（追加 group）

**接口契约**

- 产出（首参数仍为 `DatabaseExecutor`）：
  - `Future<List<TodoItem>> queryDeleted(db, {String? categoryId, String? keyword})` —— 排序 `deleted_at DESC, id ASC`，复用现有 `_query`
  - `Future<List<String>> deletedIds(db)`
  - `Future<int> restoreRow(db, {required String id, required DateTime at})` —— `WHERE id = ? AND deleted_at IS NOT NULL`
  - `Future<int> purgeRow(db, String id)` —— `db.delete`，`WHERE id = ? AND deleted_at IS NOT NULL`
  - `Future<int> purgeAllDeleted(db)` —— `db.delete`，`WHERE deleted_at IS NOT NULL`
  - `Future<List<TodoItem>> queryByCategory(db, String categoryId)` —— 不过滤 `deleted_at` / `status`，排序 `created_at ASC, id ASC`
  - `Future<int> reassignCategory(db, {required String id, required String? categoryId, required DateTime at})`
- 消费：无（第一个任务）

- [ ] 步骤 1：写失败测试 —— `queryDeleted` 只返回已删除且按删除时间倒序；`restoreRow` 对活跃事项影响 0 行；`purgeRow` / `purgeAllDeleted` 不动活跃事项；`queryByCategory` 含已完成与已删除
- [ ] 步骤 2：`flutter test test/features/todo/todo_dao_test.dart` → FAIL
- [ ] 步骤 3：实现 7 个方法；`queryDeleted` 走 `_query(db, base: 'deleted_at IS NOT NULL', orderBy: 'deleted_at DESC, id ASC', ...)`
- [ ] 步骤 4：重跑 → PASS
- [ ] 步骤 5：检查点

## 任务 3：回收站仓储

**涉及文件**

- 修改：`lib/features/todo/domain/todo_repository.dart`
- 修改：`lib/features/todo/data/todo_repository_impl.dart`
- 测试：新建 `test/features/todo/todo_repository_trash_test.dart`

**接口契约**

- 产出：
  - `Future<Result<List<TodoItem>>> listDeleted({String? categoryId, String? keyword})`
  - `Future<Result<TodoItem>> restore(String id)`
  - `Future<Result<void>> purge(String id)`
  - `Future<Result<void>> purgeAll()`
- 语义：新增私有 `_requireDeleted(txn, id)`（要求 `deletedAt != null`，否则 `NotFoundException('回收站中没有该事项: $id')`）；恢复记 `ChangeOp.update`，彻底删除与清空逐条记 `ChangeOp.delete`；恢复返回 `existing.copyWith(deletedAt: null, updatedAt: now)`
- 消费：任务 2 的 DAO 方法

- [ ] 步骤 1：写失败测试 —— `listDeleted` 只含已删除并按删除时间倒序、支持分类与关键字过滤；`restore` 清空 `deleted_at`、保留 `position`、保留 `status`、刷新 `updated_at`、`change_log` 记 `update`、恢复后回到 `listActive` / `listCompleted`；`restore` / `purge` 对活跃事项 → `NotFoundException`；`purge` 后 `listDeleted` 与 `queryAll` 均不含该行且记 `delete`；`purgeAll` 清空全部已删除、活跃事项不变、逐条记 `delete`
- [ ] 步骤 2：`flutter test test/features/todo/todo_repository_trash_test.dart` → FAIL
- [ ] 步骤 3：接口加 4 个方法，实现按契约；`purgeAll` 先 `deletedIds` 再 `purgeAllDeleted` 后逐条 `_log`
- [ ] 步骤 4：重跑 → PASS
- [ ] 步骤 5：检查点

## 任务 4：分类删除服务

**涉及文件**

- 新建：`lib/features/category/application/category_deletion_service.dart`
- 修改：`lib/data/providers.dart`（新增 `categoryDeletionServiceProvider`）
- 测试：新建 `test/features/category/category_deletion_service_test.dart`

**接口契约**

- 产出：
  - `Future<Result<List<TodoItem>>> listOccupied(String categoryId)`
  - `Future<Result<void>> deleteWithReassignment({required String categoryId, required Map<String, String?> assignments})`
- 校验（任一不满足即抛错，事务整体回滚）：
  - 分类不存在或已删除 → `NotFoundException`
  - assignments 出现不属于该分类的 id → `InvalidArgumentException`
  - assignments 缺少任一占用事项 id → `InvalidArgumentException`
  - 目标分类 == 待删除分类 → `InvalidArgumentException`
  - 目标分类不存在或已删除 → `NotFoundException`
- 写入：改派逐条记 `ChangeEntity.todo` + `ChangeOp.update`；分类软删除记 `ChangeEntity.category` + `ChangeOp.delete`
- 消费：任务 2 的 `queryByCategory` / `reassignCategory`

- [ ] 步骤 1：写失败测试 —— 覆盖设计文档 8.6 的 7 组用例（含回滚断言：分类仍在、事项分类未变）
- [ ] 步骤 2：`flutter test test/features/category/category_deletion_service_test.dart` → FAIL
- [ ] 步骤 3：实现服务（构造参数 `db` / `clock` / `categoryDao` / `todoDao` / `changeLogDao`，`_guard` 包 `Result`）；在 `lib/data/providers.dart` 装配 provider
- [ ] 步骤 4：重跑 → PASS
- [ ] 步骤 5：检查点

## 任务 5：测试替身同步

**涉及文件**

- 修改：`test/support/fake_repositories.dart`
- 新建：`test/support/fake_category_deletion_service.dart`

**接口契约**

- `FakeTodoRepository` 实现 `listDeleted` / `restore` / `purge` / `purgeAll`（语义与实现一致：`_deleted` 列表按 `deletedAt` 倒序；`restore` 要求已删除否则 `NotFoundException`；`purge` 物理移除；`purgeAll` 移除全部已删除）
- `FakeCategoryDeletionService` 实现 `listOccupied` / `deleteWithReassignment`，数据源为注入的 `FakeTodoRepository` + `FakeCategoryRepository`
- 消费：任务 3、任务 4 的接口

- [ ] 步骤 1：写失败测试 —— `test/support/fake_repositories_test.dart`：替身与真实实现的关键语义一致（restore 保 position、purge 物理移除、purgeAll 不动活跃）
- [ ] 步骤 2：跑该测试 → FAIL
- [ ] 步骤 3：实现两个替身
- [ ] 步骤 4：重跑 → PASS
- [ ] 步骤 5：检查点（同时确认 `flutter test` 全量仍绿）

## 任务 6：provider 层

**涉及文件**

- 修改：`lib/features/todo/presentation/providers.dart`
- 修改：`lib/features/settings/presentation/settings_providers.dart`

**接口契约**

- 产出：
  - `trashFilterProvider`（`NotifierProvider<TodoFilterNotifier, TodoFilter>`）
  - `trashTodosProvider`（`FutureProvider<List<TodoItem>>`，受 `trashFilterProvider` 过滤）
  - `trashCountProvider`（`FutureProvider<int>`，不受筛选影响）
  - `TodoActions.restore(String id)` / `purge(String id)` / `purgeAll()`
  - `CategoryActions.occupied(String categoryId)` / `removeWithReassignment({required String categoryId, required Map<String, String?> assignments})`；删除原 `CategoryActions.remove`
- `invalidateTodoData` 必须失效 `trashTodosProvider` 与 `trashCountProvider`；`CategoryActions` 写成功后失效 `categoriesProvider` + `diagnosticsProvider` 并调用 `invalidateTodoData(ref)`

- [ ] 步骤 1：写失败测试 —— `test/features/todo/presentation/todo_providers_test.dart`：删除后 `trashTodosProvider` 与 `trashCountProvider` 刷新；`trashCountProvider` 不受 `trashFilterProvider` 影响
- [ ] 步骤 2：跑测试 → FAIL
- [ ] 步骤 3：按契约实现
- [ ] 步骤 4：重跑 → PASS
- [ ] 步骤 5：检查点

## 任务 7：回收站界面

**涉及文件**

- 新建：`lib/features/todo/presentation/widgets/trash_card.dart`
- 新建：`lib/features/todo/presentation/trash_list_view.dart`
- 测试：新建 `test/features/todo/presentation/trash_list_view_test.dart`

**接口契约**

- `TrashCard({required TodoItem item, required Category? category, required VoidCallback onRestore, required VoidCallback onPurge})`：标题带删除线并弱化、分类标签、备注、「删除于 {时间}」；操作按钮 `Icons.restore_rounded`（tooltip「恢复」）与 `Icons.delete_forever_outlined`（tooltip「彻底删除」）；**不含**勾选圈与拖拽手柄，整行不可点击进入编辑
- `TrashListView`：复用 `SectionHeader`（eyebrow `回收站`、title `已删除`、subtitle `{n} 项`、action「清空」仅在数量 > 0 时）+ `AppSearchField`（hint `搜索已删除`）+ `CategoryChipBar`，筛选走 `trashFilterProvider`
- 空态：无筛选为空 → 图标 `delete_outline_rounded`、标题「回收站是空的」、说明「删除的事项会保留在这里，可随时恢复或彻底删除」；有筛选无结果 → 「没有匹配的事项」+「清除筛选」
- 消费：任务 6 的 provider

- [ ] 步骤 1：写失败测试 —— 渲染与两种空态；恢复（确认后执行、取消不执行）；彻底删除（确认后执行、取消不执行）；清空（确认后执行）；搜索与分类筛选
- [ ] 步骤 2：跑测试 → FAIL
- [ ] 步骤 3：实现 `TrashCard` 与 `TrashListView`（确认弹窗用任务 1 组件，文案见任务 9 表）
- [ ] 步骤 4：重跑 → PASS
- [ ] 步骤 5：检查点

## 任务 8：导航接入

**涉及文件**

- 修改：`lib/features/todo/presentation/todo_shell_page.dart`
- 修改：`test/features/todo/presentation/todo_shell_test.dart`
- 修改：`test/features/todo/presentation/todo_shell_golden_test.dart`

**接口契约**

- 视图扩为 4 项，索引固定：0 待办 / 1 已完成 / 2 回收站 / 3 设置
- 侧边栏与窄屏底部导航同步 4 项；回收站图标 `delete_outline_rounded` / `delete_rounded`；回收站徽标仅在数量 > 0 时显示
- FAB 仍只在窄屏且处于待办页时显示

- [ ] 步骤 1：更新测试 —— 导航 4 项、回收站徽标；新增「切到回收站页可见列表」
- [ ] 步骤 2：跑测试 → FAIL
- [ ] 步骤 3：改 `todo_shell_page.dart`
- [ ] 步骤 4：重跑 → PASS；`flutter test --update-goldens` 重新生成基准图
- [ ] 步骤 5：检查点

## 任务 9：确认接入与分类改派对话框

**涉及文件**

- 新建：`lib/features/settings/presentation/widgets/category_deletion_dialog.dart`
- 修改：`lib/features/todo/presentation/todo_list_view.dart`
- 修改：`lib/features/todo/presentation/completed_list_view.dart`
- 修改：`lib/features/settings/presentation/widgets/category_section.dart`
- 修改：`lib/features/settings/presentation/widgets/reminder_section.dart`
- 修改：`test/features/todo/presentation/todo_shell_test.dart`
- 修改：`test/features/settings/presentation/settings_view_test.dart`

**接口契约**

确认清单（全部每次确认）：

| # | 入口 | 标题 | 说明 | 确认按钮 |
|---|---|---|---|---|
| 1 | 待办页删除条目 | 删除「{title}」？ | 事项会移入回收站，可随时恢复。 | 移入回收站 |
| 2 | 待办页勾选完成 | 标记为已完成？ | 「{title}」将移入已完成列表。 | 标记完成 |
| 3 | 已完成页撤销完成 | 撤销完成？ | 「{title}」将回到待办列表原位置。 | 撤销完成 |
| 4 | 已完成页删除条目 | 删除「{title}」？ | 事项会移入回收站，可随时恢复。 | 移入回收站 |
| 5 | 已完成页清空 | 清空已完成？ | 全部 {n} 项将移入回收站，可随时恢复。 | 移入回收站 |
| 6 | 回收站彻底删除单条 | 彻底删除「{title}」？ | 此操作不可撤销。 | 彻底删除 |
| 7 | 回收站清空 | 清空回收站？ | 全部 {n} 项将被永久删除，不可撤销。 | 全部删除 |
| 8 | 设置-分类删除（无占用） | 删除分类「{name}」？ | 该分类下没有事项。删除后无法恢复。 | 删除 |
| 9 | 设置-提醒时间删除 | 删除提醒时间 {label}？ | 该时间的提醒将不再触发。 | 删除 |

连带调整：

- 移除待办页「已标记完成」toast 的「撤销」action（撤销完成现在必须确认）
- 分类有占用条目时走改派对话框，不再用上表第 8 条

`showCategoryDeletionDialog(context, {required Category category, required List<TodoItem> occupied})` 返回 `CategoryDeletionPlan?`：

- 标题「删除分类「{name}」？」、说明「有 {n} 项事项正在使用这个分类，请选择如何处理」
- 分段切换：统一替换 / 逐条指定
- 统一替换：单个目标下拉 + 说明「全部 {n} 项将改为「{目标}」」
- 逐条指定：受限高度滚动列表，每行 = 标题 + 状态标签（待办 / 已完成 / 回收站）+ 目标下拉，初值全为「无分类」
- 下拉项：无分类、其他现有分类（来自 `categoriesProvider`，排除待删除分类）、`＋ 新建分类…`；选中后打开 `showCategoryEditor`，创建成功即自动选中新分类，取消或失败回退原选择
- 底部：取消 / 删除分类（危险按钮）

`CategorySection._delete` 流程：`occupied` → 为空走第 8 条确认；非空走改派对话框 → `removeWithReassignment`。

- [ ] 步骤 1：写失败测试 —— 9 处确认的标题 / 说明 / 确认按钮文案；取消不执行、确认才执行；分类改派对话框两种模式、当场新建分类、逐条初值为无分类；提醒时间删除需确认
- [ ] 步骤 2：跑测试 → FAIL
- [ ] 步骤 3：按契约实现（含移除完成 toast 的撤销 action）
- [ ] 步骤 4：重跑 → PASS；`flutter test --update-goldens` 更新基准图
- [ ] 步骤 5：检查点

## 任务 10：图标

**涉及文件**

- 新建：`tool/make_app_icon.swift`
- 新建：`tool/icon/icon_source.png`（由已选定的候选 A 复制而来）
- 覆盖：`macos/Runner/Assets.xcassets/AppIcon.appiconset/app_icon_*.png`（`Contents.json` 不改）

**接口契约**

- 输入 1024×1024 源图；输出 16 / 32 / 64 / 128 / 256 / 512 / 1024 七个尺寸，文件名与 `Contents.json` 声明一致
- 版式：1024 画布内主体 824×824 居中（四周各 100 留白），主体圆角半径约 185，圆角外透明

- [ ] 步骤 1：`cp /Users/wangtong/.qoder/vibe_images/icon-candidate-a_1798179231.png tool/icon/icon_source.png`；`sips -g pixelWidth -g pixelHeight` 确认 1024×1024
- [ ] 步骤 2：写 `tool/make_app_icon.swift`（CoreGraphics + ImageIO）：读源图 → 从四角采样背景色并向内扫描裁出主体 → 缩放到 824×824 居中绘制到 1024 透明画布 → 按圆角 185 裁切 → 等比输出 7 个尺寸
- [ ] 步骤 3：`swift tool/make_app_icon.swift` 生成产物
- [ ] 步骤 4：`sips -g pixelWidth -g pixelHeight -g hasAlpha` 逐个校验尺寸与 alpha
- [ ] 步骤 5：检查点

## 任务 11：全量验证

**涉及文件**：无改动

- [ ] 步骤 1：`dart format lib test` 无差异
- [ ] 步骤 2：`flutter analyze` 零问题
- [ ] 步骤 3：`flutter test` 全绿
- [ ] 步骤 4：`flutter build macos --debug` 成功；确认 `build/macos/Build/Products/Debug/WTNotes.app/Contents/Resources/AppIcon.icns` 存在且非空
- [ ] 步骤 5：向用户汇报，等授权后做真实运行验证（确认弹窗观感、回收站流程、侧边栏 4 项、Dock 与访达图标）

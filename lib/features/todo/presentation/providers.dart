import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';
import 'package:path/path.dart' as p;
import 'package:sqflite_common/sqflite.dart';
import 'package:wtnotes/core/app_date.dart';
import 'package:wtnotes/core/result.dart';
import 'package:wtnotes/data/app_database.dart';
import 'package:wtnotes/data/providers.dart';
import 'package:wtnotes/features/category/domain/category.dart';
import 'package:wtnotes/features/item_reminder/presentation/item_reminder_providers.dart';
import 'package:wtnotes/features/item_reminder/presentation/reminder_draft.dart';
import 'package:wtnotes/features/reminder/presentation/reminder_providers.dart';
import 'package:wtnotes/features/todo/domain/todo_item.dart';
import 'package:wtnotes/features/todo/domain/todo_repository.dart';
import 'package:wtnotes/features/widget/presentation/widget_providers.dart';

export 'package:wtnotes/data/providers.dart'
    show categoryRepositoryProvider, databaseProvider, todoRepositoryProvider;

final categoriesProvider = FutureProvider<List<Category>>((ref) async {
  final repo = await ref.watch(categoryRepositoryProvider.future);
  return _unwrap(await repo.list());
});

const Object _unset = Object();

/// 列表过滤条件。分类与关键字均为可选，交集生效。
class TodoFilter {
  const TodoFilter({this.categoryId, this.keyword = ''});

  final String? categoryId;
  final String keyword;

  bool get isEmpty => categoryId == null && keywordOrNull == null;

  String? get keywordOrNull {
    final trimmed = keyword.trim();
    return trimmed.isEmpty ? null : trimmed;
  }

  TodoFilter copyWith({Object? categoryId = _unset, String? keyword}) =>
      TodoFilter(
        categoryId: identical(categoryId, _unset)
            ? this.categoryId
            : categoryId as String?,
        keyword: keyword ?? this.keyword,
      );
}

class TodoFilterNotifier extends Notifier<TodoFilter> {
  @override
  TodoFilter build() => const TodoFilter();

  void setCategory(String? id) => state = state.copyWith(categoryId: id);

  void setKeyword(String keyword) => state = state.copyWith(keyword: keyword);

  void clear() => state = const TodoFilter();
}

/// 待办页筛选条件。
final todoFilterProvider = NotifierProvider<TodoFilterNotifier, TodoFilter>(
  TodoFilterNotifier.new,
);

/// 已完成页筛选条件。与待办页互相独立，避免筛选串页。
final completedFilterProvider =
    NotifierProvider<TodoFilterNotifier, TodoFilter>(TodoFilterNotifier.new);

/// 回收站页筛选条件。与另外两页互相独立。
final trashFilterProvider = NotifierProvider<TodoFilterNotifier, TodoFilter>(
  TodoFilterNotifier.new,
);

final activeTodosProvider = FutureProvider<List<TodoItem>>((ref) async {
  final repo = await ref.watch(todoRepositoryProvider.future);
  final filter = ref.watch(todoFilterProvider);
  return _unwrap(
    await repo.listActive(
      categoryId: filter.categoryId,
      keyword: filter.keywordOrNull,
    ),
  );
});

final completedTodosProvider = FutureProvider<List<TodoItem>>((ref) async {
  final repo = await ref.watch(todoRepositoryProvider.future);
  final filter = ref.watch(completedFilterProvider);
  return _unwrap(
    await repo.listCompleted(
      categoryId: filter.categoryId,
      keyword: filter.keywordOrNull,
    ),
  );
});

/// 待办概览统计，始终基于全量数据，不受筛选影响。
class TodoStats {
  const TodoStats({
    required this.total,
    required this.dueToday,
    required this.overdue,
  });

  final int total;
  final int dueToday;
  final int overdue;
}

final activeStatsProvider = FutureProvider<TodoStats>((ref) async {
  final repo = await ref.watch(todoRepositoryProvider.future);
  final items = _unwrap(await repo.listActive());
  final now = DateTime.now();
  return TodoStats(
    total: items.length,
    dueToday: items.where((e) => AppDate.isDueToday(e.dueDate, now)).length,
    overdue: items.where((e) => AppDate.isOverdue(e.dueDate, now)).length,
  );
});

final completedCountProvider = FutureProvider<int>((ref) async {
  final repo = await ref.watch(todoRepositoryProvider.future);
  return _unwrap(await repo.listCompleted()).length;
});

final trashTodosProvider = FutureProvider<List<TodoItem>>((ref) async {
  final repo = await ref.watch(todoRepositoryProvider.future);
  final filter = ref.watch(trashFilterProvider);
  return _unwrap(
    await repo.listDeleted(
      categoryId: filter.categoryId,
      keyword: filter.keywordOrNull,
    ),
  );
});

/// 回收站条目数，始终基于全量数据，不受筛选影响，用于导航徽标。
final trashCountProvider = FutureProvider<int>((ref) async {
  final repo = await ref.watch(todoRepositoryProvider.future);
  return _unwrap(await repo.listDeleted()).length;
});

/// 主题模式：跟随系统 / 浅色 / 深色。
class ThemeModeNotifier extends Notifier<ThemeMode> {
  @override
  ThemeMode build() => ThemeMode.system;

  void set(ThemeMode mode) => state = mode;
}

final themeModeProvider = NotifierProvider<ThemeModeNotifier, ThemeMode>(
  ThemeModeNotifier.new,
);

/// 诊断面板展示的运行期信息。
class DiagnosticsInfo {
  const DiagnosticsInfo({
    required this.databasePath,
    required this.schemaVersion,
    required this.logCount,
    required this.categoryCount,
  });

  final String databasePath;
  final int schemaVersion;
  final int logCount;
  final int categoryCount;
}

final diagnosticsProvider = FutureProvider<DiagnosticsInfo>((ref) async {
  final db = await ref.watch(databaseProvider.future);
  final categories = await ref.watch(categoriesProvider.future);
  final countRow = (await db.rawQuery('SELECT COUNT(*) AS c FROM change_log'))
      .first;
  return DiagnosticsInfo(
    databasePath: p.join(
      await databaseFactory.getDatabasesPath(),
      AppDatabase.defaultFileName,
    ),
    schemaVersion: AppDatabase.schemaVersion,
    logCount: countRow['c']! as int,
    categoryCount: categories.length,
  );
});

T _unwrap<T>(Result<T> result) =>
    result.fold(onSuccess: (value) => value, onFailure: (error) => throw error);

/// 数据被改写后统一刷新列表与统计。写操作与备份导入共用。
void invalidateTodoData(WidgetRef ref) {
  ref.invalidate(activeTodosProvider);
  ref.invalidate(completedTodosProvider);
  ref.invalidate(activeStatsProvider);
  ref.invalidate(completedCountProvider);
  ref.invalidate(trashTodosProvider);
  ref.invalidate(trashCountProvider);
  ref.invalidate(diagnosticsProvider);
  ref.invalidate(itemRemindersProvider);
}

/// 写操作入口。UI 只调用这里，成功后统一刷新受影响的数据。
class TodoActions {
  const TodoActions(this.ref);

  final WidgetRef ref;

  Future<Result<TodoItem>> create({
    required String title,
    String? note,
    DateTime? dueDate,
    String? categoryId,
    ReminderDraft? reminder,
  }) async {
    final result = await _run(
      (repo) => repo.create(
        title: title,
        note: note,
        dueDate: dueDate,
        categoryId: categoryId,
      ),
    );
    return _applyReminder(result, reminder);
  }

  Future<Result<TodoItem>> update(
    TodoItem item, {
    ReminderDraft? reminder,
  }) async {
    final result = await _run((repo) => repo.update(item));
    return _applyReminder(result, reminder);
  }

  /// 事项已落库后再应用提醒。提醒失败不影响事项本身，但结果如实报告失败。
  Future<Result<TodoItem>> _applyReminder(
    Result<TodoItem> result,
    ReminderDraft? draft,
  ) async {
    final item = result.valueOrNull;
    if (item == null) return result;

    final actions = ItemReminderActions(ref);
    final applied = draft == null
        ? await actions.remove(item.id)
        : await actions.save(item.id, draft);
    return applied.fold(
      onSuccess: (_) => result,
      onFailure: (error) => Failure<TodoItem>(error),
    );
  }

  Future<Result<TodoItem>> complete(String id) =>
      _run((repo) => repo.complete(id));

  Future<Result<TodoItem>> reopen(String id) => _run((repo) => repo.reopen(id));

  Future<Result<void>> softDelete(String id) =>
      _run((repo) => repo.softDelete(id));

  Future<Result<void>> clearCompleted() =>
      _run((repo) => repo.clearCompleted());

  /// 从回收站恢复到原位置。
  Future<Result<TodoItem>> restore(String id) =>
      _run((repo) => repo.restore(id));

  /// 彻底删除一条回收站事项。
  Future<Result<void>> purge(String id) => _run((repo) => repo.purge(id));

  /// 清空回收站。
  Future<Result<void>> purgeAll() => _run((repo) => repo.purgeAll());

  Future<Result<void>> moveActive({
    required String id,
    required int newIndex,
  }) => _run((repo) => repo.moveActive(id: id, newIndex: newIndex));

  Future<Result<void>> moveCompleted({
    required String id,
    required int newIndex,
  }) => _run((repo) => repo.moveCompleted(id: id, newIndex: newIndex));

  Future<Result<T>> _run<T>(
    Future<Result<T>> Function(TodoRepository) action,
  ) async {
    final repo = await ref.read(todoRepositoryProvider.future);
    final result = await action(repo);
    if (result.isSuccess) _refresh();
    return result;
  }

  void _refresh() {
    invalidateTodoData(ref);
    // 待办变了，提醒文案随之变化，需要重排；小组件快照也要重发。
    ref.read(reminderSyncProvider.notifier).request();
    ref.read(widgetSyncProvider.notifier).request();
  }
}

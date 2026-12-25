import 'package:wtnotes/core/app_exception.dart';
import 'package:wtnotes/core/result.dart';
import 'package:wtnotes/features/item_reminder/domain/item_reminder.dart';
import 'package:wtnotes/features/item_reminder/domain/item_reminder_repository.dart';
import 'package:wtnotes/features/todo/domain/todo_item.dart';
import 'package:wtnotes/features/todo/domain/todo_status.dart';

import 'fake_repositories.dart';

/// 内存版条目提醒仓储，语义与 [ItemReminderRepositoryImpl] 对齐。
///
/// [todos] 用于还原 JOIN 过滤：已完成、已软删除的事项的提醒不参与调度。
/// 不传时视为没有任何待办事项，[listForActiveTodos] 恒返回空。
class FakeItemReminderRepository implements ItemReminderRepository {
  FakeItemReminderRepository({this.todos, DateTime? now})
    : _now = now ?? DateTime(2026, 12, 23, 9, 0);

  final FakeTodoRepository? todos;
  final DateTime _now;
  final List<ItemReminder> _items = [];
  int _counter = 0;

  List<ItemReminder> get _active =>
      _items.where((e) => !e.isDeleted).toList(growable: false);

  bool _todoExists(String todoId) => (todos?.items ?? const <TodoItem>[]).any(
    (e) => e.id == todoId && !e.isDeleted,
  );

  @override
  Future<Result<Map<String, ItemReminder>>> listAll() async =>
      Success({for (final reminder in _active) reminder.todoId: reminder});

  @override
  Future<Result<List<ItemReminder>>> listForActiveTodos() async {
    final activeIds = (todos?.items ?? const <TodoItem>[])
        .where((e) => !e.isDeleted && e.status == TodoStatus.active)
        .map((e) => e.id)
        .toSet();
    final result = _active.where((e) => activeIds.contains(e.todoId)).toList()
      ..sort((a, b) => a.todoId.compareTo(b.todoId));
    return Success(result);
  }

  @override
  Future<Result<ItemReminder?>> findByTodoId(String todoId) async {
    for (final reminder in _active) {
      if (reminder.todoId == todoId) return Success(reminder);
    }
    return const Success(null);
  }

  @override
  Future<Result<ItemReminder>> save({
    required String todoId,
    required ItemReminderMode mode,
    DateTime? at,
    int weekdays = 0,
    required int hour,
    required int minute,
  }) async {
    if (!ItemReminder.isValidTime(hour, minute)) {
      return const Failure(InvalidArgumentException('提醒时间不合法'));
    }
    if (mode == ItemReminderMode.once) {
      if (at == null) {
        return const Failure(InvalidArgumentException('指定日期时间模式必须给出提醒时刻'));
      }
      if (weekdays != 0) {
        return const Failure(InvalidArgumentException('指定日期时间模式不能带星期掩码'));
      }
    } else {
      if (at != null) {
        return const Failure(InvalidArgumentException('每周模式不能带具体日期'));
      }
      if (!ItemReminder.isValidWeekdays(weekdays)) {
        return const Failure(InvalidArgumentException('每周模式至少选择一天'));
      }
    }
    if (todos != null && !_todoExists(todoId)) {
      return Failure(NotFoundException('事项不存在: $todoId'));
    }

    final index = _items.indexWhere((e) => e.todoId == todoId && !e.isDeleted);
    if (index >= 0) {
      final existing = _items[index];
      final same =
          existing.mode == mode &&
          existing.at == at &&
          existing.weekdays == weekdays &&
          existing.hour == hour &&
          existing.minute == minute;
      if (same) return Success(existing);
      _items[index] = existing.copyWith(deletedAt: _now, updatedAt: _now);
    }

    _counter++;
    final reminder = ItemReminder(
      id: 'item-rem-$_counter',
      todoId: todoId,
      mode: mode,
      at: at,
      weekdays: weekdays,
      hour: hour,
      minute: minute,
      createdAt: _now,
      updatedAt: _now,
    );
    _items.add(reminder);
    return Success(reminder);
  }

  @override
  Future<Result<void>> removeForTodo(String todoId) async {
    final index = _items.indexWhere((e) => e.todoId == todoId && !e.isDeleted);
    if (index >= 0) {
      _items[index] = _items[index].copyWith(deletedAt: _now, updatedAt: _now);
    }
    return const Success(null);
  }
}

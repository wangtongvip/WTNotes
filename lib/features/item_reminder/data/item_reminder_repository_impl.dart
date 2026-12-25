import 'package:sqflite_common/sqlite_api.dart';
import 'package:wtnotes/core/app_exception.dart';
import 'package:wtnotes/core/clock.dart';
import 'package:wtnotes/core/result.dart';
import 'package:wtnotes/core/uuid_v7.dart';
import 'package:wtnotes/features/item_reminder/data/item_reminder_dao.dart';
import 'package:wtnotes/features/item_reminder/domain/item_reminder.dart';
import 'package:wtnotes/features/item_reminder/domain/item_reminder_repository.dart';
import 'package:wtnotes/features/sync/data/change_log_dao.dart';
import 'package:wtnotes/features/sync/data/change_op.dart';

class ItemReminderRepositoryImpl implements ItemReminderRepository {
  ItemReminderRepositoryImpl({
    required this.db,
    required this.clock,
    this.dao = const ItemReminderDao(),
    this.changeLogDao = const ChangeLogDao(),
  });

  final Database db;
  final Clock clock;
  final ItemReminderDao dao;
  final ChangeLogDao changeLogDao;

  @override
  Future<Result<Map<String, ItemReminder>>> listAll() => _guard(() async {
    final reminders = await dao.queryActive(db);
    return {for (final reminder in reminders) reminder.todoId: reminder};
  });

  @override
  Future<Result<List<ItemReminder>>> listForActiveTodos() =>
      _guard(() => dao.queryForActiveTodos(db));

  @override
  Future<Result<ItemReminder?>> findByTodoId(String todoId) =>
      _guard(() => dao.findByTodoId(db, todoId));

  @override
  Future<Result<ItemReminder>> save({
    required String todoId,
    required ItemReminderMode mode,
    DateTime? at,
    int weekdays = 0,
    required int hour,
    required int minute,
  }) => _guard(() async {
    _assertValid(
      mode: mode,
      at: at,
      weekdays: weekdays,
      hour: hour,
      minute: minute,
    );

    final now = clock.now();
    return db.transaction((txn) async {
      await _requireTodo(txn, todoId);

      final existing = await dao.findByTodoId(txn, todoId);
      if (existing != null &&
          _sameContent(existing, mode, at, weekdays, hour, minute)) {
        return existing;
      }

      if (existing != null) {
        await dao.softDeleteRow(txn, id: existing.id, at: now);
        await _log(txn, existing.id, ChangeOp.delete, now);
      }

      final reminder = ItemReminder(
        id: UuidV7.generate(now: now),
        todoId: todoId,
        mode: mode,
        at: at,
        weekdays: weekdays,
        hour: hour,
        minute: minute,
        createdAt: now,
        updatedAt: now,
      );
      await dao.insertRow(txn, reminder);
      await _log(txn, reminder.id, ChangeOp.insert, now);
      return reminder;
    });
  });

  @override
  Future<Result<void>> removeForTodo(String todoId) => _guard(() async {
    final now = clock.now();
    await db.transaction((txn) async {
      final existing = await dao.findByTodoId(txn, todoId);
      if (existing == null) return;
      await dao.softDeleteRow(txn, id: existing.id, at: now);
      await _log(txn, existing.id, ChangeOp.delete, now);
    });
  });

  Future<void> _requireTodo(DatabaseExecutor txn, String todoId) async {
    final rows = await txn.query(
      'todo_items',
      columns: ['id'],
      where: 'id = ? AND deleted_at IS NULL',
      whereArgs: [todoId],
      limit: 1,
    );
    if (rows.isEmpty) {
      throw NotFoundException('事项不存在: $todoId');
    }
  }

  static bool _sameContent(
    ItemReminder existing,
    ItemReminderMode mode,
    DateTime? at,
    int weekdays,
    int hour,
    int minute,
  ) =>
      existing.mode == mode &&
      existing.at == at &&
      existing.weekdays == weekdays &&
      existing.hour == hour &&
      existing.minute == minute;

  static void _assertValid({
    required ItemReminderMode mode,
    required DateTime? at,
    required int weekdays,
    required int hour,
    required int minute,
  }) {
    if (!ItemReminder.isValidTime(hour, minute)) {
      throw InvalidArgumentException('提醒时间不合法: $hour:$minute');
    }
    if (mode == ItemReminderMode.once) {
      if (at == null) {
        throw const InvalidArgumentException('指定日期时间模式必须给出提醒时刻');
      }
      if (weekdays != 0) {
        throw const InvalidArgumentException('指定日期时间模式不能带星期掩码');
      }
      return;
    }
    if (at != null) {
      throw const InvalidArgumentException('每周模式不能带具体日期');
    }
    if (!ItemReminder.isValidWeekdays(weekdays)) {
      throw const InvalidArgumentException('每周模式至少选择一天');
    }
  }

  Future<void> _log(
    DatabaseExecutor txn,
    String id,
    ChangeOp op,
    DateTime at,
  ) => changeLogDao.append(
    txn,
    entity: ChangeEntity.itemReminder,
    entityId: id,
    op: op,
    updatedAt: at,
  );

  Future<Result<T>> _guard<T>(Future<T> Function() action) async {
    try {
      return Success(await action());
    } catch (error) {
      return Failure(error);
    }
  }
}

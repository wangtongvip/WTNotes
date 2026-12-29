import 'package:sqflite_common/sqlite_api.dart';
import 'package:wtnotes/core/app_date.dart';
import 'package:wtnotes/core/app_exception.dart';
import 'package:wtnotes/core/clock.dart';
import 'package:wtnotes/core/result.dart';
import 'package:wtnotes/core/uuid_v7.dart';
import 'package:wtnotes/data/position_helper.dart';
import 'package:wtnotes/features/item_reminder/data/item_reminder_dao.dart';
import 'package:wtnotes/features/sync/data/change_log_dao.dart';
import 'package:wtnotes/features/sync/data/change_op.dart';
import 'package:wtnotes/features/todo/data/todo_dao.dart';
import 'package:wtnotes/features/todo/domain/todo_item.dart';
import 'package:wtnotes/features/todo/domain/todo_repository.dart';
import 'package:wtnotes/features/todo/domain/todo_status.dart';

class TodoRepositoryImpl implements TodoRepository {
  TodoRepositoryImpl({
    required this.db,
    required this.clock,
    this.dao = const TodoDao(),
    this.changeLogDao = const ChangeLogDao(),
    this.itemReminderDao = const ItemReminderDao(),
  });

  final Database db;
  final Clock clock;
  final TodoDao dao;
  final ChangeLogDao changeLogDao;
  final ItemReminderDao itemReminderDao;

  @override
  Future<Result<List<TodoItem>>> listActive({
    String? categoryId,
    String? keyword,
  }) => _guard(
    () => dao.queryActive(db, categoryId: categoryId, keyword: keyword),
  );

  @override
  Future<Result<List<TodoItem>>> listCompleted({
    String? categoryId,
    String? keyword,
  }) => _guard(
    () => dao.queryCompleted(db, categoryId: categoryId, keyword: keyword),
  );

  @override
  Future<Result<TodoItem>> getById(String id) => _guard(() async {
    final item = await dao.findById(db, id);
    if (item == null || item.isDeleted) {
      throw NotFoundException('事项不存在: $id');
    }
    return item;
  });

  @override
  Future<Result<TodoItem>> create({
    required String title,
    String? note,
    DateTime? dueDate,
    String? categoryId,
  }) => _guard(() async {
    final trimmed = title.trim();
    if (trimmed.isEmpty) {
      throw const InvalidArgumentException('事项标题不能为空');
    }
    final now = clock.now();
    return db.transaction((txn) async {
      final item = TodoItem(
        id: UuidV7.generate(now: now),
        title: trimmed,
        note: _normalizeNote(note),
        status: TodoStatus.active,
        dueDate: _normalizeDueDate(dueDate),
        categoryId: categoryId,
        position: PositionHelper.append(await dao.maxActivePosition(txn)),
        createdAt: now,
        updatedAt: now,
      );
      await dao.insertRow(txn, item);
      await _log(txn, item.id, ChangeOp.insert, now);
      return item;
    });
  });

  @override
  Future<Result<TodoItem>> update(TodoItem item) => _guard(() async {
    final trimmed = item.title.trim();
    if (trimmed.isEmpty) {
      throw const InvalidArgumentException('事项标题不能为空');
    }
    final now = clock.now();
    return db.transaction((txn) async {
      final existing = await _require(txn, item.id);
      final updated = existing.copyWith(
        title: trimmed,
        note: _normalizeNote(item.note),
        dueDate: _normalizeDueDate(item.dueDate),
        categoryId: item.categoryId,
        updatedAt: now,
      );
      await dao.updateRow(txn, updated);
      await _log(txn, updated.id, ChangeOp.update, now);
      return updated;
    });
  });

  @override
  Future<Result<TodoItem>> complete(String id) => _guard(() async {
    final now = clock.now();
    return db.transaction((txn) async {
      final existing = await _require(txn, id);
      final updated = existing.copyWith(
        status: TodoStatus.done,
        completedAt: now,
        completedPosition: PositionHelper.append(
          await dao.maxCompletedPosition(txn),
        ),
        updatedAt: now,
      );
      await dao.updateRow(txn, updated);
      await _log(txn, id, ChangeOp.update, now);
      return updated;
    });
  });

  @override
  Future<Result<TodoItem>> reopen(String id) => _guard(() async {
    final now = clock.now();
    return db.transaction((txn) async {
      final existing = await _require(txn, id);
      final updated = existing.copyWith(
        status: TodoStatus.active,
        completedAt: null,
        completedPosition: null,
        updatedAt: now,
      );
      await dao.updateRow(txn, updated);
      await _log(txn, id, ChangeOp.update, now);
      return updated;
    });
  });

  @override
  Future<Result<void>> softDelete(String id) => _guard(() async {
    final now = clock.now();
    await db.transaction((txn) async {
      await _require(txn, id);
      await dao.softDeleteRow(txn, id: id, at: now);
      await _log(txn, id, ChangeOp.delete, now);
    });
  });

  @override
  Future<Result<void>> clearCompleted() => _guard(() async {
    final now = clock.now();
    await db.transaction((txn) async {
      final ids = await dao.completedIds(txn);
      if (ids.isEmpty) return;
      await dao.softDeleteCompleted(txn, at: now);
      for (final id in ids) {
        await _log(txn, id, ChangeOp.delete, now);
      }
    });
  });

  @override
  Future<Result<List<TodoItem>>> listDeleted({
    String? categoryId,
    String? keyword,
  }) => _guard(
    () => dao.queryDeleted(db, categoryId: categoryId, keyword: keyword),
  );

  @override
  Future<Result<TodoItem>> restore(String id) => _guard(() async {
    final now = clock.now();
    return db.transaction((txn) async {
      final existing = await _requireDeleted(txn, id);
      await dao.restoreRow(txn, id: id, at: now);
      await _log(txn, id, ChangeOp.update, now);
      return existing.copyWith(deletedAt: null, updatedAt: now);
    });
  });

  @override
  Future<Result<void>> purge(String id) => _guard(() async {
    final now = clock.now();
    await db.transaction((txn) async {
      await _requireDeleted(txn, id);
      await itemReminderDao.purgeForTodo(txn, id);
      await dao.purgeRow(txn, id);
      await _log(txn, id, ChangeOp.delete, now);
    });
  });

  @override
  Future<Result<void>> purgeAll() => _guard(() async {
    final now = clock.now();
    await db.transaction((txn) async {
      final ids = await dao.deletedIds(txn);
      if (ids.isEmpty) return;
      await itemReminderDao.purgeForTodos(txn, ids);
      await dao.purgeAllDeleted(txn);
      for (final id in ids) {
        await _log(txn, id, ChangeOp.delete, now);
      }
    });
  });

  @override
  Future<Result<void>> moveActive({
    required String id,
    required int newIndex,
  }) => _guard(() async {
    final now = clock.now();
    await db.transaction((txn) async {
      final all = await dao.queryAllActive(txn);
      final currentIndex = all.indexWhere((e) => e.id == id);
      if (currentIndex < 0) {
        throw NotFoundException('事项不存在或已完成: $id');
      }

      if (newIndex < 0 || newIndex > all.length - 1) {
        throw InvalidArgumentException('newIndex 越界: $newIndex');
      }

      final reordered = List<TodoItem>.from(all)
        ..removeAt(currentIndex)
        ..insert(newIndex, all[currentIndex]);

      final before = newIndex > 0 ? reordered[newIndex - 1].position : null;
      final after = newIndex < reordered.length - 1
          ? reordered[newIndex + 1].position
          : null;
      final position = PositionHelper.between(before, after);

      if (position != null) {
        await dao.updatePosition(txn, id: id, position: position, at: now);
        await _log(txn, id, ChangeOp.update, now);
        return;
      }

      final positions = PositionHelper.rebalanced(reordered.length);
      for (var i = 0; i < reordered.length; i++) {
        final current = reordered[i];
        if (current.position == positions[i]) continue;
        await dao.updatePosition(
          txn,
          id: current.id,
          position: positions[i],
          at: now,
        );
        await _log(txn, current.id, ChangeOp.update, now);
      }
    });
  });

  @override
  Future<Result<void>> moveCompleted({
    required String id,
    required int newIndex,
  }) => _guard(() async {
    final now = clock.now();
    await db.transaction((txn) async {
      final all = await dao.queryAllCompleted(txn);
      final currentIndex = all.indexWhere((e) => e.id == id);
      if (currentIndex < 0) {
        throw NotFoundException('事项不存在或未完成: $id');
      }

      if (newIndex < 0 || newIndex > all.length - 1) {
        throw InvalidArgumentException('newIndex 越界: $newIndex');
      }

      final reordered = List<TodoItem>.from(all)
        ..removeAt(currentIndex)
        ..insert(newIndex, all[currentIndex]);

      // completed_position 降序展示：越靠前数值越大。
      // 列表中新位置的上方项为高值 [above]，下方项为低值 [below]。
      final above = newIndex > 0
          ? reordered[newIndex - 1].completedPosition
          : null;
      final below = newIndex < reordered.length - 1
          ? reordered[newIndex + 1].completedPosition
          : null;
      final missingNeighbor =
          (newIndex > 0 && above == null) ||
          (newIndex < reordered.length - 1 && below == null);
      final position = missingNeighbor
          ? null
          : PositionHelper.between(below, above);

      if (position != null) {
        await dao.updateCompletedPosition(
          txn,
          id: id,
          position: position,
          at: now,
        );
        await _log(txn, id, ChangeOp.update, now);
        return;
      }

      final positions = PositionHelper.rebalanced(reordered.length).reversed
          .toList(growable: false);
      for (var i = 0; i < reordered.length; i++) {
        final current = reordered[i];
        if (current.completedPosition == positions[i]) continue;
        await dao.updateCompletedPosition(
          txn,
          id: current.id,
          position: positions[i],
          at: now,
        );
        await _log(txn, current.id, ChangeOp.update, now);
      }
    });
  });

  Future<TodoItem> _require(DatabaseExecutor txn, String id) async {
    final existing = await dao.findById(txn, id);
    if (existing == null || existing.isDeleted) {
      throw NotFoundException('事项不存在: $id');
    }
    return existing;
  }

  /// 要求事项在回收站中。活跃事项与不存在的事项都视为未找到，
  /// 避免误把活跃事项物理删除或当成回收站项处理。
  Future<TodoItem> _requireDeleted(DatabaseExecutor txn, String id) async {
    final existing = await dao.findById(txn, id);
    if (existing == null || !existing.isDeleted) {
      throw NotFoundException('回收站中没有该事项: $id');
    }
    return existing;
  }

  Future<void> _log(
    DatabaseExecutor txn,
    String id,
    ChangeOp op,
    DateTime at,
  ) => changeLogDao.append(
    txn,
    entity: ChangeEntity.todo,
    entityId: id,
    op: op,
    updatedAt: at,
  );

  static String? _normalizeNote(String? note) {
    final trimmed = note?.trim();
    return (trimmed == null || trimmed.isEmpty) ? null : trimmed;
  }

  static DateTime? _normalizeDueDate(DateTime? dueDate) =>
      dueDate == null ? null : AppDate.startOfDay(dueDate);

  Future<Result<T>> _guard<T>(Future<T> Function() action) async {
    try {
      return Success(await action());
    } catch (error) {
      return Failure(error);
    }
  }
}

import 'package:sqflite_common/sqlite_api.dart';
import 'package:wtnotes/features/item_reminder/data/item_reminder_mapper.dart';
import 'package:wtnotes/features/item_reminder/domain/item_reminder.dart';

/// 条目提醒数据访问。方法首参数为 [DatabaseExecutor]，以便在事务内复用。
class ItemReminderDao {
  const ItemReminderDao();

  static const String _table = 'item_reminders';

  /// 未删除的提醒，按 todo_id 升序。
  Future<List<ItemReminder>> queryActive(DatabaseExecutor db) async {
    final rows = await db.query(
      _table,
      where: 'deleted_at IS NULL',
      orderBy: 'todo_id ASC',
    );
    return rows.map(ItemReminderMapper.fromRow).toList(growable: false);
  }

  /// 全部记录（含已删除），供备份导出使用。
  Future<List<ItemReminder>> queryAll(DatabaseExecutor db) async {
    final rows = await db.query(_table, orderBy: 'todo_id ASC, id ASC');
    return rows.map(ItemReminderMapper.fromRow).toList(growable: false);
  }

  /// 待办状态事项的未删除提醒，供调度使用。
  ///
  /// 已完成、已软删除的事项以及引用了不存在事项的提醒行都不参与调度。
  Future<List<ItemReminder>> queryForActiveTodos(DatabaseExecutor db) async {
    final rows = await db.rawQuery('''
      SELECT r.* FROM item_reminders r
      JOIN todo_items t ON t.id = r.todo_id
      WHERE r.deleted_at IS NULL AND t.deleted_at IS NULL AND t.status = 0
      ORDER BY r.todo_id ASC
    ''');
    return rows.map(ItemReminderMapper.fromRow).toList(growable: false);
  }

  Future<ItemReminder?> findById(DatabaseExecutor db, String id) async {
    final rows = await db.query(
      _table,
      where: 'id = ?',
      whereArgs: [id],
      limit: 1,
    );
    return rows.isEmpty ? null : ItemReminderMapper.fromRow(rows.first);
  }

  /// 某条事项的未删除提醒。
  Future<ItemReminder?> findByTodoId(DatabaseExecutor db, String todoId) async {
    final rows = await db.query(
      _table,
      where: 'todo_id = ? AND deleted_at IS NULL',
      whereArgs: [todoId],
      limit: 1,
    );
    return rows.isEmpty ? null : ItemReminderMapper.fromRow(rows.first);
  }

  Future<int> countActive(DatabaseExecutor db) async {
    final rows = await db.rawQuery(
      'SELECT COUNT(*) AS c FROM item_reminders WHERE deleted_at IS NULL',
    );
    return rows.first['c']! as int;
  }

  Future<void> insertRow(DatabaseExecutor db, ItemReminder reminder) async {
    await db.insert(_table, ItemReminderMapper.toRow(reminder));
  }

  /// 按 id 覆盖写入，已存在则整行替换。备份导入用。
  Future<void> upsertRow(DatabaseExecutor db, ItemReminder reminder) async {
    await db.insert(
      _table,
      ItemReminderMapper.toRow(reminder),
      conflictAlgorithm: ConflictAlgorithm.replace,
    );
  }

  Future<int> softDeleteRow(
    DatabaseExecutor db, {
    required String id,
    required DateTime at,
  }) {
    return db.update(
      _table,
      {
        'deleted_at': at.millisecondsSinceEpoch,
        'updated_at': at.millisecondsSinceEpoch,
      },
      where: 'id = ? AND deleted_at IS NULL',
      whereArgs: [id],
    );
  }

  /// 物理删除某条事项的全部提醒行（含已软删除的）。事项被彻底删除时调用。
  Future<int> purgeForTodo(DatabaseExecutor db, String todoId) {
    return db.delete(_table, where: 'todo_id = ?', whereArgs: [todoId]);
  }

  /// 批量物理删除。[todoIds] 为空时不做任何查询，直接返回 0。
  Future<int> purgeForTodos(DatabaseExecutor db, List<String> todoIds) {
    if (todoIds.isEmpty) return Future.value(0);
    final placeholders = List.filled(todoIds.length, '?').join(', ');
    return db.delete(
      _table,
      where: 'todo_id IN ($placeholders)',
      whereArgs: todoIds,
    );
  }
}

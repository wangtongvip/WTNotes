import 'package:sqflite_common/sqlite_api.dart';
import 'package:wtnotes/features/todo/data/todo_mapper.dart';
import 'package:wtnotes/features/todo/domain/todo_item.dart';

/// 待办表数据访问。方法首参数为 [DatabaseExecutor]，以便在事务内复用。
class TodoDao {
  const TodoDao();

  static const String _activeBase = 'deleted_at IS NULL AND status = 0';
  static const String _completedBase = 'deleted_at IS NULL AND status = 1';
  static const String _deletedBase = 'deleted_at IS NOT NULL';

  Future<List<TodoItem>> queryActive(
    DatabaseExecutor db, {
    String? categoryId,
    String? keyword,
  }) => _query(
    db,
    base: _activeBase,
    orderBy: 'position ASC, created_at ASC, id ASC',
    categoryId: categoryId,
    keyword: keyword,
  );

  Future<List<TodoItem>> queryCompleted(
    DatabaseExecutor db, {
    String? categoryId,
    String? keyword,
  }) => _query(
    db,
    base: _completedBase,
    orderBy: 'completed_position IS NULL, completed_position DESC, completed_at DESC, id ASC',
    categoryId: categoryId,
    keyword: keyword,
  );

  /// 无过滤的活跃列表，供排序计算使用。
  Future<List<TodoItem>> queryAllActive(DatabaseExecutor db) => queryActive(db);

  /// 无过滤的已完成列表，供排序计算使用。
  Future<List<TodoItem>> queryAllCompleted(DatabaseExecutor db) =>
      queryCompleted(db);

  /// 全部记录（含已软删除），供备份导出使用。
  Future<List<TodoItem>> queryAll(DatabaseExecutor db) async {
    final rows = await db.query(
      'todo_items',
      orderBy: 'created_at ASC, id ASC',
    );
    return rows.map(TodoMapper.fromRow).toList(growable: false);
  }

  Future<TodoItem?> findById(DatabaseExecutor db, String id) async {
    final rows = await db.query(
      'todo_items',
      where: 'id = ?',
      whereArgs: [id],
      limit: 1,
    );
    return rows.isEmpty ? null : TodoMapper.fromRow(rows.first);
  }

  Future<int> maxActivePosition(DatabaseExecutor db) async {
    final rows = await db.rawQuery(
      'SELECT MAX(position) AS m FROM todo_items WHERE $_activeBase',
    );
    return (rows.first['m'] as int?) ?? 0;
  }

  /// 已完成列表中最大的 completed_position；无已排序项时返回 0。
  Future<int> maxCompletedPosition(DatabaseExecutor db) async {
    final rows = await db.rawQuery(
      'SELECT MAX(completed_position) AS m FROM todo_items WHERE $_completedBase',
    );
    return (rows.first['m'] as int?) ?? 0;
  }

  Future<List<String>> completedIds(DatabaseExecutor db) async {
    final rows = await db.query(
      'todo_items',
      columns: ['id'],
      where: _completedBase,
    );
    return rows.map((r) => r['id']! as String).toList(growable: false);
  }

  Future<void> insertRow(DatabaseExecutor db, TodoItem item) async {
    await db.insert('todo_items', TodoMapper.toRow(item));
  }

  /// 按 id 覆盖写入，已存在则整行替换。备份导入用。
  Future<void> upsertRow(DatabaseExecutor db, TodoItem item) async {
    await db.insert(
      'todo_items',
      TodoMapper.toRow(item),
      conflictAlgorithm: ConflictAlgorithm.replace,
    );
  }

  Future<int> updateRow(DatabaseExecutor db, TodoItem item) {
    return db.update(
      'todo_items',
      TodoMapper.toRow(item),
      where: 'id = ?',
      whereArgs: [item.id],
    );
  }

  Future<int> updatePosition(
    DatabaseExecutor db, {
    required String id,
    required int position,
    required DateTime at,
  }) {
    return db.update(
      'todo_items',
      {'position': position, 'updated_at': at.millisecondsSinceEpoch},
      where: 'id = ?',
      whereArgs: [id],
    );
  }

  Future<int> updateCompletedPosition(
    DatabaseExecutor db, {
    required String id,
    required int position,
    required DateTime at,
  }) {
    return db.update(
      'todo_items',
      {'completed_position': position, 'updated_at': at.millisecondsSinceEpoch},
      where: 'id = ?',
      whereArgs: [id],
    );
  }

  Future<int> softDeleteRow(
    DatabaseExecutor db, {
    required String id,
    required DateTime at,
  }) {
    return db.update(
      'todo_items',
      {'deleted_at': at.millisecondsSinceEpoch},
      where: 'id = ? AND deleted_at IS NULL',
      whereArgs: [id],
    );
  }

  Future<int> softDeleteCompleted(DatabaseExecutor db, {required DateTime at}) {
    return db.update('todo_items', {
      'deleted_at': at.millisecondsSinceEpoch,
    }, where: _completedBase);
  }

  /// 回收站列表：已软删除，按删除时间倒序。
  Future<List<TodoItem>> queryDeleted(
    DatabaseExecutor db, {
    String? categoryId,
    String? keyword,
  }) => _query(
    db,
    base: _deletedBase,
    orderBy: 'deleted_at DESC, id ASC',
    categoryId: categoryId,
    keyword: keyword,
  );

  /// 已删除事项的 id，用于彻底删除时逐条记变更日志。
  Future<List<String>> deletedIds(DatabaseExecutor db) async {
    final rows = await db.query(
      'todo_items',
      columns: ['id'],
      where: _deletedBase,
    );
    return rows.map((r) => r['id']! as String).toList(growable: false);
  }

  /// 从回收站恢复：清空 deleted_at 并刷新 updated_at。活跃事项不受影响。
  Future<int> restoreRow(
    DatabaseExecutor db, {
    required String id,
    required DateTime at,
  }) {
    return db.update(
      'todo_items',
      {'deleted_at': null, 'updated_at': at.millisecondsSinceEpoch},
      where: 'id = ? AND $_deletedBase',
      whereArgs: [id],
    );
  }

  /// 彻底删除一条回收站事项。活跃事项不受影响。
  Future<int> purgeRow(DatabaseExecutor db, String id) {
    return db.delete(
      'todo_items',
      where: 'id = ? AND $_deletedBase',
      whereArgs: [id],
    );
  }

  /// 清空回收站。活跃事项不受影响。
  Future<int> purgeAllDeleted(DatabaseExecutor db) {
    return db.delete('todo_items', where: _deletedBase);
  }

  /// 占用指定分类的全部事项（含已完成与回收站），按创建时间升序。
  Future<List<TodoItem>> queryByCategory(
    DatabaseExecutor db,
    String categoryId,
  ) async {
    final rows = await db.query(
      'todo_items',
      where: 'category_id = ?',
      whereArgs: [categoryId],
      orderBy: 'created_at ASC, id ASC',
    );
    return rows.map(TodoMapper.fromRow).toList(growable: false);
  }

  /// 改派事项分类并刷新 updated_at。[categoryId] 为 null 表示改为无分类。
  Future<int> reassignCategory(
    DatabaseExecutor db, {
    required String id,
    required String? categoryId,
    required DateTime at,
  }) {
    return db.update(
      'todo_items',
      {'category_id': categoryId, 'updated_at': at.millisecondsSinceEpoch},
      where: 'id = ?',
      whereArgs: [id],
    );
  }

  Future<List<TodoItem>> _query(
    DatabaseExecutor db, {
    required String base,
    required String orderBy,
    String? categoryId,
    String? keyword,
  }) async {
    final conditions = <String>[base];
    final args = <Object?>[];

    if (categoryId != null) {
      conditions.add('category_id = ?');
      args.add(categoryId);
    }

    if (keyword != null && keyword.trim().isNotEmpty) {
      final pattern = '%${_escapeLike(keyword.trim().toLowerCase())}%';
      conditions.add(
        r"(LOWER(title) LIKE ? ESCAPE '\' OR LOWER(COALESCE(note, '')) LIKE ? ESCAPE '\')",
      );
      args.addAll([pattern, pattern]);
    }

    final rows = await db.query(
      'todo_items',
      where: conditions.join(' AND '),
      whereArgs: args,
      orderBy: orderBy,
    );
    return rows.map(TodoMapper.fromRow).toList(growable: false);
  }

  /// 转义 LIKE 的通配符，使其按字面量匹配。
  static String _escapeLike(String input) => input
      .replaceAll(r'\', r'\\')
      .replaceAll('%', r'\%')
      .replaceAll('_', r'\_');
}

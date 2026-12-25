import 'package:sqflite_common/sqlite_api.dart';
import 'package:wtnotes/features/category/data/category_mapper.dart';
import 'package:wtnotes/features/category/domain/category.dart';

/// 分类表数据访问。方法首参数为 [DatabaseExecutor]，以便在事务内复用。
class CategoryDao {
  const CategoryDao();

  Future<List<Category>> queryActive(DatabaseExecutor db) async {
    final rows = await db.query(
      'categories',
      where: 'deleted_at IS NULL',
      orderBy: 'position ASC, created_at ASC, id ASC',
    );
    return rows.map(CategoryMapper.fromRow).toList(growable: false);
  }

  Future<List<Category>> queryAll(DatabaseExecutor db) async {
    final rows = await db.query(
      'categories',
      orderBy: 'position ASC, created_at ASC, id ASC',
    );
    return rows.map(CategoryMapper.fromRow).toList(growable: false);
  }

  Future<Category?> findById(DatabaseExecutor db, String id) async {
    final rows = await db.query(
      'categories',
      where: 'id = ?',
      whereArgs: [id],
      limit: 1,
    );
    return rows.isEmpty ? null : CategoryMapper.fromRow(rows.first);
  }

  Future<int> maxPosition(DatabaseExecutor db) async {
    final rows = await db.rawQuery(
      'SELECT MAX(position) AS m FROM categories WHERE deleted_at IS NULL',
    );
    return (rows.first['m'] as int?) ?? 0;
  }

  Future<int> countActive(DatabaseExecutor db) async {
    final rows = await db.rawQuery(
      'SELECT COUNT(*) AS c FROM categories WHERE deleted_at IS NULL',
    );
    return rows.first['c']! as int;
  }

  Future<void> insertRow(DatabaseExecutor db, Category category) async {
    await db.insert('categories', CategoryMapper.toRow(category));
  }

  /// 按 id 覆盖写入，已存在则整行替换。备份导入用。
  Future<void> upsertRow(DatabaseExecutor db, Category category) async {
    await db.insert(
      'categories',
      CategoryMapper.toRow(category),
      conflictAlgorithm: ConflictAlgorithm.replace,
    );
  }

  Future<int> updateRow(DatabaseExecutor db, Category category) {
    return db.update(
      'categories',
      CategoryMapper.toRow(category),
      where: 'id = ?',
      whereArgs: [category.id],
    );
  }

  Future<int> softDeleteRow(
    DatabaseExecutor db, {
    required String id,
    required DateTime at,
  }) {
    return db.update(
      'categories',
      {'deleted_at': at.millisecondsSinceEpoch},
      where: 'id = ? AND deleted_at IS NULL',
      whereArgs: [id],
    );
  }
}

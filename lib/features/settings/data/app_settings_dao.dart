import 'package:sqflite_common/sqlite_api.dart';

/// 键值设置表数据访问。
class AppSettingsDao {
  const AppSettingsDao();

  Future<String?> read(DatabaseExecutor db, String key) async {
    final rows = await db.query(
      'app_settings',
      columns: ['value'],
      where: 'key = ?',
      whereArgs: [key],
      limit: 1,
    );
    return rows.isEmpty ? null : rows.first['value']! as String;
  }

  Future<void> write(DatabaseExecutor db, String key, String value) async {
    await db.insert('app_settings', {
      'key': key,
      'value': value,
    }, conflictAlgorithm: ConflictAlgorithm.replace);
  }
}

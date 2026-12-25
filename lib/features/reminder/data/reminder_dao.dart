import 'package:sqflite_common/sqlite_api.dart';
import 'package:wtnotes/features/reminder/data/reminder_mapper.dart';
import 'package:wtnotes/features/reminder/domain/reminder_schedule.dart';

/// 提醒时间表数据访问。方法首参数为 [DatabaseExecutor]，以便在事务内复用。
class ReminderDao {
  const ReminderDao();

  /// 未删除记录，按一天内的先后升序。
  Future<List<ReminderSchedule>> queryActive(DatabaseExecutor db) async {
    final rows = await db.query(
      'reminder_schedules',
      where: 'deleted_at IS NULL',
      orderBy: 'time_of_day ASC, created_at ASC, id ASC',
    );
    return rows.map(ReminderMapper.fromRow).toList(growable: false);
  }

  /// 全部记录（含已删除），供备份导出使用。
  Future<List<ReminderSchedule>> queryAll(DatabaseExecutor db) async {
    final rows = await db.query(
      'reminder_schedules',
      orderBy: 'time_of_day ASC, created_at ASC, id ASC',
    );
    return rows.map(ReminderMapper.fromRow).toList(growable: false);
  }

  Future<ReminderSchedule?> findById(DatabaseExecutor db, String id) async {
    final rows = await db.query(
      'reminder_schedules',
      where: 'id = ?',
      whereArgs: [id],
      limit: 1,
    );
    return rows.isEmpty ? null : ReminderMapper.fromRow(rows.first);
  }

  /// 是否已存在同一时刻的未删除记录（可排除某个 id，用于编辑时自比较）。
  Future<bool> existsAtTime(
    DatabaseExecutor db, {
    required String timeOfDay,
    String? excludeId,
  }) async {
    final rows = await db.query(
      'reminder_schedules',
      columns: ['id'],
      where: excludeId == null
          ? 'deleted_at IS NULL AND time_of_day = ?'
          : 'deleted_at IS NULL AND time_of_day = ? AND id <> ?',
      whereArgs: excludeId == null ? [timeOfDay] : [timeOfDay, excludeId],
      limit: 1,
    );
    return rows.isNotEmpty;
  }

  Future<int> countActive(DatabaseExecutor db) async {
    final rows = await db.rawQuery(
      'SELECT COUNT(*) AS c FROM reminder_schedules WHERE deleted_at IS NULL',
    );
    return rows.first['c']! as int;
  }

  Future<void> insertRow(DatabaseExecutor db, ReminderSchedule schedule) async {
    await db.insert('reminder_schedules', ReminderMapper.toRow(schedule));
  }

  /// 按 id 覆盖写入，已存在则整行替换。备份导入用。
  Future<void> upsertRow(DatabaseExecutor db, ReminderSchedule schedule) async {
    await db.insert(
      'reminder_schedules',
      ReminderMapper.toRow(schedule),
      conflictAlgorithm: ConflictAlgorithm.replace,
    );
  }

  Future<int> updateRow(DatabaseExecutor db, ReminderSchedule schedule) {
    return db.update(
      'reminder_schedules',
      ReminderMapper.toRow(schedule),
      where: 'id = ?',
      whereArgs: [schedule.id],
    );
  }

  Future<int> softDeleteRow(
    DatabaseExecutor db, {
    required String id,
    required DateTime at,
  }) {
    return db.update(
      'reminder_schedules',
      {'deleted_at': at.millisecondsSinceEpoch},
      where: 'id = ? AND deleted_at IS NULL',
      whereArgs: [id],
    );
  }
}

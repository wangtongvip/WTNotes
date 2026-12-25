import 'package:sqflite_common/sqlite_api.dart';
import 'package:wtnotes/features/sync/data/change_log_entry.dart';
import 'package:wtnotes/features/sync/data/change_op.dart';

/// 变更日志数据访问。所有业务写入必须在同一事务内调用 [append]。
class ChangeLogDao {
  const ChangeLogDao();

  Future<void> append(
    DatabaseExecutor db, {
    required ChangeEntity entity,
    required String entityId,
    required ChangeOp op,
    required DateTime updatedAt,
  }) async {
    await db.insert('change_log', {
      'entity_type': entity.name,
      'entity_id': entityId,
      'op': op.name,
      'updated_at': updatedAt.millisecondsSinceEpoch,
    });
  }

  Future<List<ChangeLogEntry>> listAll(Database db) async {
    final rows = await db.query('change_log', orderBy: 'seq ASC');
    return rows.map(_fromRow).toList(growable: false);
  }

  Future<int> maxSeq(Database db) async {
    final rows = await db.rawQuery('SELECT MAX(seq) AS m FROM change_log');
    return (rows.first['m'] as int?) ?? 0;
  }

  ChangeLogEntry _fromRow(Map<String, Object?> row) => ChangeLogEntry(
    seq: row['seq']! as int,
    entity: ChangeEntity.fromWire(row['entity_type']! as String),
    entityId: row['entity_id']! as String,
    op: ChangeOp.fromWire(row['op']! as String),
    updatedAt: DateTime.fromMillisecondsSinceEpoch(row['updated_at']! as int),
  );
}

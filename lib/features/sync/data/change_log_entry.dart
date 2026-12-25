import 'package:wtnotes/features/sync/data/change_op.dart';

/// 一条变更记录。seq 单调递增，作为未来增量同步的游标。
class ChangeLogEntry {
  const ChangeLogEntry({
    required this.seq,
    required this.entity,
    required this.entityId,
    required this.op,
    required this.updatedAt,
  });

  final int seq;
  final ChangeEntity entity;
  final String entityId;
  final ChangeOp op;
  final DateTime updatedAt;
}

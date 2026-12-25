import 'package:sqflite_common/sqlite_api.dart';
import 'package:wtnotes/core/clock.dart';
import 'package:wtnotes/core/result.dart';
import 'package:wtnotes/features/backup/domain/backup_codec.dart';
import 'package:wtnotes/features/category/data/category_dao.dart';
import 'package:wtnotes/features/item_reminder/data/item_reminder_dao.dart';
import 'package:wtnotes/features/reminder/data/reminder_dao.dart';
import 'package:wtnotes/features/sync/data/change_log_dao.dart';
import 'package:wtnotes/features/sync/data/change_op.dart';
import 'package:wtnotes/features/todo/data/todo_dao.dart';

/// 导入合并的结果统计。
class BackupImportReport {
  const BackupImportReport({
    required this.inserted,
    required this.updated,
    required this.skipped,
  });

  /// 本地不存在的记录数。
  final int inserted;

  /// 本地存在且备份更新的记录数。
  final int updated;

  /// 本地版本不旧于备份、因此保留本地的记录数。
  final int skipped;

  int get total => inserted + updated + skipped;

  @override
  String toString() =>
      'BackupImportReport(新增 $inserted, 更新 $updated, 保留 $skipped)';
}

/// 备份导出与导入。
///
/// 导入按 id 合并，`updated_at` 较新的一方胜出（后写入者胜），
/// 与未来同步的冲突策略保持一致。
class BackupService {
  BackupService({
    required this.db,
    required this.clock,
    this.todoDao = const TodoDao(),
    this.categoryDao = const CategoryDao(),
    this.reminderDao = const ReminderDao(),
    this.itemReminderDao = const ItemReminderDao(),
    this.changeLogDao = const ChangeLogDao(),
  });

  final Database db;
  final Clock clock;
  final TodoDao todoDao;
  final CategoryDao categoryDao;
  final ReminderDao reminderDao;
  final ItemReminderDao itemReminderDao;
  final ChangeLogDao changeLogDao;

  /// 导出全部记录（含软删除）为 JSON 文本。
  Future<Result<String>> exportJson() => _guard(() async {
    final document = BackupDocument(
      version: BackupDocument.currentVersion,
      exportedAt: clock.now(),
      todos: await todoDao.queryAll(db),
      categories: await categoryDao.queryAll(db),
      reminders: await reminderDao.queryAll(db),
      itemReminders: await itemReminderDao.queryAll(db),
    );
    return document.encode();
  });

  /// 校验并合并导入。
  ///
  /// 解析或校验失败时返回 [Failure]，此时数据库完全不被改动。
  Future<Result<BackupImportReport>> importJson(String source) async {
    final decoded = BackupDocument.decode(source);
    if (decoded case Failure<BackupDocument>(:final error)) {
      return Failure(error);
    }
    final document = decoded.valueOrNull!;

    return _guard(() async {
      final now = clock.now();
      return db.transaction((txn) async {
        var inserted = 0;
        var updated = 0;
        var skipped = 0;

        for (final category in document.categories) {
          final existing = await categoryDao.findById(txn, category.id);
          final outcome = _decide(existing?.updatedAt, category.updatedAt);
          if (outcome == _Outcome.skip) {
            skipped++;
            continue;
          }
          await categoryDao.upsertRow(txn, category);
          await changeLogDao.append(
            txn,
            entity: ChangeEntity.category,
            entityId: category.id,
            op: outcome == _Outcome.insert ? ChangeOp.insert : ChangeOp.update,
            updatedAt: now,
          );
          outcome == _Outcome.insert ? inserted++ : updated++;
        }

        for (final item in document.todos) {
          final existing = await todoDao.findById(txn, item.id);
          final outcome = _decide(existing?.updatedAt, item.updatedAt);
          if (outcome == _Outcome.skip) {
            skipped++;
            continue;
          }
          await todoDao.upsertRow(txn, item);
          await changeLogDao.append(
            txn,
            entity: ChangeEntity.todo,
            entityId: item.id,
            op: outcome == _Outcome.insert ? ChangeOp.insert : ChangeOp.update,
            updatedAt: now,
          );
          outcome == _Outcome.insert ? inserted++ : updated++;
        }

        for (final schedule in document.reminders) {
          final existing = await reminderDao.findById(txn, schedule.id);
          final outcome = _decide(existing?.updatedAt, schedule.updatedAt);
          if (outcome == _Outcome.skip) {
            skipped++;
            continue;
          }
          await reminderDao.upsertRow(txn, schedule);
          await changeLogDao.append(
            txn,
            entity: ChangeEntity.reminder,
            entityId: schedule.id,
            op: outcome == _Outcome.insert ? ChangeOp.insert : ChangeOp.update,
            updatedAt: now,
          );
          outcome == _Outcome.insert ? inserted++ : updated++;
        }

        for (final reminder in document.itemReminders) {
          final existing = await itemReminderDao.findById(txn, reminder.id);
          final outcome = _decide(existing?.updatedAt, reminder.updatedAt);
          if (outcome == _Outcome.skip) {
            skipped++;
            continue;
          }
          // 每条事项最多一条未删除提醒：导入未删除行前先软删同 todoId 的其他未删除行。
          if (!reminder.isDeleted) {
            final active = await itemReminderDao.findByTodoId(
              txn,
              reminder.todoId,
            );
            if (active != null && active.id != reminder.id) {
              await itemReminderDao.softDeleteRow(txn, id: active.id, at: now);
              await changeLogDao.append(
                txn,
                entity: ChangeEntity.itemReminder,
                entityId: active.id,
                op: ChangeOp.delete,
                updatedAt: now,
              );
            }
          }
          await itemReminderDao.upsertRow(txn, reminder);
          await changeLogDao.append(
            txn,
            entity: ChangeEntity.itemReminder,
            entityId: reminder.id,
            op: outcome == _Outcome.insert ? ChangeOp.insert : ChangeOp.update,
            updatedAt: now,
          );
          outcome == _Outcome.insert ? inserted++ : updated++;
        }

        return BackupImportReport(
          inserted: inserted,
          updated: updated,
          skipped: skipped,
        );
      });
    });
  }

  static _Outcome _decide(DateTime? existing, DateTime incoming) {
    if (existing == null) return _Outcome.insert;
    return incoming.isAfter(existing) ? _Outcome.update : _Outcome.skip;
  }

  Future<Result<T>> _guard<T>(Future<T> Function() action) async {
    try {
      return Success(await action());
    } catch (error) {
      return Failure(error);
    }
  }
}

enum _Outcome { insert, update, skip }

/// 供 UI 展示的导入结果描述。
extension BackupImportReportText on BackupImportReport {
  String get summary => '新增 $inserted 条，更新 $updated 条，保留本地 $skipped 条';
}

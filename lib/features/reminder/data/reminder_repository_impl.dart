import 'package:sqflite_common/sqlite_api.dart';
import 'package:wtnotes/core/app_exception.dart';
import 'package:wtnotes/core/clock.dart';
import 'package:wtnotes/core/result.dart';
import 'package:wtnotes/core/uuid_v7.dart';
import 'package:wtnotes/features/reminder/data/reminder_dao.dart';
import 'package:wtnotes/features/reminder/domain/reminder_planner.dart';
import 'package:wtnotes/features/reminder/domain/reminder_repository.dart';
import 'package:wtnotes/features/reminder/domain/reminder_schedule.dart';
import 'package:wtnotes/features/sync/data/change_log_dao.dart';
import 'package:wtnotes/features/sync/data/change_op.dart';

class ReminderRepositoryImpl implements ReminderRepository {
  ReminderRepositoryImpl({
    required this.db,
    required this.clock,
    this.dao = const ReminderDao(),
    this.changeLogDao = const ChangeLogDao(),
  });

  final Database db;
  final Clock clock;
  final ReminderDao dao;
  final ChangeLogDao changeLogDao;

  @override
  Future<Result<List<ReminderSchedule>>> list() =>
      _guard(() => dao.queryActive(db));

  @override
  Future<Result<ReminderSchedule>> create({
    required int hour,
    required int minute,
  }) => _guard(() async {
    _assertValidTime(hour, minute);
    final now = clock.now();
    return db.transaction((txn) async {
      final label = _label(hour, minute);
      if (await dao.existsAtTime(txn, timeOfDay: label)) {
        throw InvalidArgumentException('提醒时间 $label 已存在');
      }
      final schedule = ReminderSchedule(
        id: UuidV7.generate(now: now),
        hour: hour,
        minute: minute,
        enabled: true,
        createdAt: now,
        updatedAt: now,
      );
      await dao.insertRow(txn, schedule);
      await changeLogDao.append(
        txn,
        entity: ChangeEntity.reminder,
        entityId: schedule.id,
        op: ChangeOp.insert,
        updatedAt: now,
      );
      return schedule;
    });
  });

  @override
  Future<Result<ReminderSchedule>> update(ReminderSchedule schedule) =>
      _guard(() async {
        _assertValidTime(schedule.hour, schedule.minute);
        final now = clock.now();
        return db.transaction((txn) async {
          final existing = await dao.findById(txn, schedule.id);
          if (existing == null || existing.isDeleted) {
            throw NotFoundException('提醒时间不存在: ${schedule.id}');
          }
          if (await dao.existsAtTime(
            txn,
            timeOfDay: _label(schedule.hour, schedule.minute),
            excludeId: schedule.id,
          )) {
            throw InvalidArgumentException(
              '提醒时间 ${_label(schedule.hour, schedule.minute)} 已存在',
            );
          }
          final updated = schedule.copyWith(updatedAt: now);
          await dao.updateRow(txn, updated);
          await changeLogDao.append(
            txn,
            entity: ChangeEntity.reminder,
            entityId: updated.id,
            op: ChangeOp.update,
            updatedAt: now,
          );
          return updated;
        });
      });

  @override
  Future<Result<void>> softDelete(String id) => _guard(() async {
    final now = clock.now();
    await db.transaction((txn) async {
      final existing = await dao.findById(txn, id);
      if (existing == null || existing.isDeleted) {
        throw NotFoundException('提醒时间不存在: $id');
      }
      await dao.softDeleteRow(txn, id: id, at: now);
      await changeLogDao.append(
        txn,
        entity: ChangeEntity.reminder,
        entityId: id,
        op: ChangeOp.delete,
        updatedAt: now,
      );
    });
  });

  @override
  Future<Result<void>> seedDefaults() => _guard(() async {
    final now = clock.now();
    await db.transaction((txn) async {
      if (await dao.countActive(txn) > 0) return;
      for (final (hour, minute) in ReminderPlanner.defaultTimes) {
        final schedule = ReminderSchedule(
          id: UuidV7.generate(now: now),
          hour: hour,
          minute: minute,
          enabled: true,
          createdAt: now,
          updatedAt: now,
        );
        await dao.insertRow(txn, schedule);
        await changeLogDao.append(
          txn,
          entity: ChangeEntity.reminder,
          entityId: schedule.id,
          op: ChangeOp.insert,
          updatedAt: now,
        );
      }
    });
  });

  static void _assertValidTime(int hour, int minute) {
    if (!ReminderSchedule.isValidTime(hour, minute)) {
      throw InvalidArgumentException('提醒时间不合法: $hour:$minute');
    }
  }

  static String _label(int hour, int minute) =>
      '${hour.toString().padLeft(2, '0')}:${minute.toString().padLeft(2, '0')}';

  Future<Result<T>> _guard<T>(Future<T> Function() action) async {
    try {
      return Success(await action());
    } catch (error) {
      return Failure(error);
    }
  }
}

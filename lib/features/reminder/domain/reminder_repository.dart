import 'package:wtnotes/core/result.dart';
import 'package:wtnotes/features/reminder/domain/reminder_schedule.dart';

/// 提醒时间仓储接口。
abstract interface class ReminderRepository {
  /// 未删除的提醒时间，按一天内的先后升序。
  Future<Result<List<ReminderSchedule>>> list();

  /// 新增一个提醒时间。[hour] 与 [minute] 必须构成合法时刻。
  Future<Result<ReminderSchedule>> create({
    required int hour,
    required int minute,
  });

  /// 更新时刻与开关。[schedule] 的 updatedAt 由实现覆盖为当前时间。
  Future<Result<ReminderSchedule>> update(ReminderSchedule schedule);

  /// 软删除提醒时间。
  Future<Result<void>> softDelete(String id);

  /// 写入默认提醒时间；已有未删除记录时不做任何事。
  Future<Result<void>> seedDefaults();
}

import 'package:wtnotes/features/reminder/domain/reminder_schedule.dart';

/// [ReminderSchedule] 与数据库行之间的映射。
class ReminderMapper {
  ReminderMapper._();

  static ReminderSchedule fromRow(Map<String, Object?> row) {
    final (hour, minute) = parseTimeOfDay(row['time_of_day']! as String);
    return ReminderSchedule(
      id: row['id']! as String,
      hour: hour,
      minute: minute,
      enabled: (row['enabled']! as int) == 1,
      createdAt: DateTime.fromMillisecondsSinceEpoch(row['created_at']! as int),
      updatedAt: DateTime.fromMillisecondsSinceEpoch(row['updated_at']! as int),
      deletedAt: row['deleted_at'] == null
          ? null
          : DateTime.fromMillisecondsSinceEpoch(row['deleted_at']! as int),
    );
  }

  static Map<String, Object?> toRow(ReminderSchedule schedule) => {
    'id': schedule.id,
    'time_of_day': schedule.label,
    'enabled': schedule.enabled ? 1 : 0,
    'created_at': schedule.createdAt.millisecondsSinceEpoch,
    'updated_at': schedule.updatedAt.millisecondsSinceEpoch,
    'deleted_at': schedule.deletedAt?.millisecondsSinceEpoch,
  };

  /// 解析 `HH:mm`。格式不合法时抛出 [FormatException]，由调用方转成失败结果。
  static (int hour, int minute) parseTimeOfDay(String value) {
    final parts = value.split(':');
    if (parts.length != 2) {
      throw FormatException('提醒时间格式应为 HH:mm', value);
    }
    final hour = int.parse(parts[0]);
    final minute = int.parse(parts[1]);
    if (!ReminderSchedule.isValidTime(hour, minute)) {
      throw FormatException('提醒时间越界', value);
    }
    return (hour, minute);
  }
}

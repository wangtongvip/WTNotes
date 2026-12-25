const Object _unset = Object();

/// 提醒时间实体。[hour] 与 [minute] 构成每天的触发时刻。
///
/// 提醒针对整个待办列表，不绑定单条事项；[deletedAt] 非空表示软删除。
class ReminderSchedule {
  const ReminderSchedule({
    required this.id,
    required this.hour,
    required this.minute,
    required this.enabled,
    required this.createdAt,
    required this.updatedAt,
    this.deletedAt,
  });

  final String id;
  final int hour;
  final int minute;
  final bool enabled;
  final DateTime createdAt;
  final DateTime updatedAt;
  final DateTime? deletedAt;

  bool get isDeleted => deletedAt != null;

  /// 是否为合法的一天内时刻。
  static bool isValidTime(int hour, int minute) =>
      hour >= 0 && hour <= 23 && minute >= 0 && minute <= 59;

  /// `HH:mm` 文本形式，与数据库存储格式一致。
  String get label =>
      '${hour.toString().padLeft(2, '0')}:${minute.toString().padLeft(2, '0')}';

  /// 复制并修改字段。可空字段传入 `null` 表示显式清除，不传表示保持。
  ReminderSchedule copyWith({
    int? hour,
    int? minute,
    bool? enabled,
    DateTime? updatedAt,
    Object? deletedAt = _unset,
  }) {
    return ReminderSchedule(
      id: id,
      hour: hour ?? this.hour,
      minute: minute ?? this.minute,
      enabled: enabled ?? this.enabled,
      createdAt: createdAt,
      updatedAt: updatedAt ?? this.updatedAt,
      deletedAt: identical(deletedAt, _unset)
          ? this.deletedAt
          : deletedAt as DateTime?,
    );
  }

  @override
  bool operator ==(Object other) =>
      identical(this, other) ||
      other is ReminderSchedule &&
          other.id == id &&
          other.hour == hour &&
          other.minute == minute &&
          other.enabled == enabled &&
          other.createdAt == createdAt &&
          other.updatedAt == updatedAt &&
          other.deletedAt == deletedAt;

  @override
  int get hashCode =>
      Object.hash(id, hour, minute, enabled, createdAt, updatedAt, deletedAt);
}

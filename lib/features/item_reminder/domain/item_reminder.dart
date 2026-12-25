import 'package:wtnotes/core/app_date.dart';

const Object _unset = Object();

/// 条目提醒的触发方式。
enum ItemReminderMode {
  /// 指定日期时间，只触发一次。
  once,

  /// 每周的若干天循环触发。
  weekly;

  static ItemReminderMode fromWire(String value) =>
      ItemReminderMode.values.firstWhere((e) => e.name == value);
}

/// 单条事项的提醒配置。每条事项最多一条未删除的提醒。
///
/// [once] 模式由 [at] 决定触发时刻；[weekly] 模式由 [weekdays] 位掩码与
/// [hour] / [minute] 决定。[deletedAt] 非空表示已取消。
class ItemReminder {
  const ItemReminder({
    required this.id,
    required this.todoId,
    required this.mode,
    required this.at,
    required this.weekdays,
    required this.hour,
    required this.minute,
    required this.createdAt,
    required this.updatedAt,
    this.deletedAt,
  });

  /// 周一至周日全选。
  static const int allWeekdays = 0x7F;

  /// 周一至周五。
  static const int workdays = 0x1F;

  static const List<String> _weekdayNames = ['一', '二', '三', '四', '五', '六', '日'];

  /// [DateTime.weekday]（1 = 周一 … 7 = 周日）对应的位。
  static int weekdayBit(int weekday) => 1 << (weekday - 1);

  /// 是否为合法的一天内时刻。
  static bool isValidTime(int hour, int minute) =>
      hour >= 0 && hour <= 23 && minute >= 0 && minute <= 59;

  /// 星期掩码必须至少选中一天，且不越出周一至周日。
  static bool isValidWeekdays(int weekdays) =>
      weekdays >= 1 && weekdays <= allWeekdays;

  final String id;
  final String todoId;
  final ItemReminderMode mode;

  /// [ItemReminderMode.once] 的触发时刻；weekly 模式恒为 null。
  final DateTime? at;

  /// [ItemReminderMode.weekly] 的星期掩码；once 模式恒为 0。
  final int weekdays;

  final int hour;
  final int minute;
  final DateTime createdAt;
  final DateTime updatedAt;
  final DateTime? deletedAt;

  bool get isDeleted => deletedAt != null;

  /// weekly 模式下 [day] 是否命中勾选的星期。once 模式恒为 false。
  bool occursOn(DateTime day) =>
      mode == ItemReminderMode.weekly &&
      weekdays & weekdayBit(day.weekday) != 0;

  /// `09:30`
  String get timeLabel =>
      '${hour.toString().padLeft(2, '0')}:${minute.toString().padLeft(2, '0')}';

  /// 简短文案：`12月25日 09:30` / `每天 09:30` / `工作日 09:30` / `每周一、三 09:30`。
  String get label {
    if (mode == ItemReminderMode.once) {
      final at = this.at;
      return at == null ? timeLabel : '${AppDate.formatShort(at)} $timeLabel';
    }
    if (weekdays == allWeekdays) return '每天 $timeLabel';
    if (weekdays == workdays) return '工作日 $timeLabel';
    final days = <String>[
      for (var weekday = 1; weekday <= 7; weekday++)
        if (weekdays & weekdayBit(weekday) != 0) _weekdayNames[weekday - 1],
    ];
    return '每周${days.join('、')} $timeLabel';
  }

  /// 完整文案：once 给出年月日，weekly 与 [label] 相同。
  String get fullLabel {
    if (mode != ItemReminderMode.once) return label;
    final at = this.at;
    return at == null ? timeLabel : '${AppDate.formatFull(at)} $timeLabel';
  }

  /// 复制并修改字段。可空字段传入 `null` 表示显式清除，不传表示保持。
  ItemReminder copyWith({
    ItemReminderMode? mode,
    Object? at = _unset,
    int? weekdays,
    int? hour,
    int? minute,
    DateTime? updatedAt,
    Object? deletedAt = _unset,
  }) {
    return ItemReminder(
      id: id,
      todoId: todoId,
      mode: mode ?? this.mode,
      at: identical(at, _unset) ? this.at : at as DateTime?,
      weekdays: weekdays ?? this.weekdays,
      hour: hour ?? this.hour,
      minute: minute ?? this.minute,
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
      other is ItemReminder &&
          other.id == id &&
          other.todoId == todoId &&
          other.mode == mode &&
          other.at == at &&
          other.weekdays == weekdays &&
          other.hour == hour &&
          other.minute == minute &&
          other.createdAt == createdAt &&
          other.updatedAt == updatedAt &&
          other.deletedAt == deletedAt;

  @override
  int get hashCode => Object.hash(
    id,
    todoId,
    mode,
    at,
    weekdays,
    hour,
    minute,
    createdAt,
    updatedAt,
    deletedAt,
  );
}

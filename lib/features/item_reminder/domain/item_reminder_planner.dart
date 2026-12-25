import 'package:wtnotes/features/category/domain/category.dart';
import 'package:wtnotes/features/item_reminder/domain/item_reminder.dart';
import 'package:wtnotes/features/todo/domain/todo_item.dart';

/// 一次待触发的条目提醒。
class ItemReminderOccurrence {
  const ItemReminderOccurrence({
    required this.at,
    required this.todoId,
    required this.reminderId,
  });

  final DateTime at;
  final String todoId;
  final String reminderId;

  @override
  bool operator ==(Object other) =>
      identical(this, other) ||
      other is ItemReminderOccurrence &&
          other.at == at &&
          other.todoId == todoId &&
          other.reminderId == reminderId;

  @override
  int get hashCode => Object.hash(at, todoId, reminderId);

  @override
  String toString() => 'ItemReminderOccurrence($todoId @ $at)';
}

/// 条目提醒的通知文案。
class ItemReminderMessage {
  const ItemReminderMessage({required this.title, required this.body});

  final String title;
  final String body;

  @override
  bool operator ==(Object other) =>
      identical(this, other) ||
      other is ItemReminderMessage &&
          other.title == title &&
          other.body == body;

  @override
  int get hashCode => Object.hash(title, body);

  @override
  String toString() => 'ItemReminderMessage($title / $body)';
}

/// 条目提醒规划：把「提醒配置」换算成具体触发点与通知文案。
///
/// 全部为纯函数，不接触数据库、时钟与平台通道，因此可以直接单测。
class ItemReminderPlanner {
  ItemReminderPlanner._();

  /// 覆盖天数。weekly 必须覆盖整整一周才能把所有勾选的星期都排进去。
  static const int horizonDays = 7;

  /// 条目提醒的排期上限，与全局提醒合计不超过 iOS 的 64 条待发通知上限。
  static const int limit = 40;

  /// 从 [now] 起覆盖 [horizonDays] 天的全部触发点，按 (at, todoId) 升序。
  ///
  /// 只保留严格晚于 [now] 的时刻，因此已过期的 once 不会重复触发。
  static List<ItemReminderOccurrence> upcoming({
    required DateTime now,
    required List<ItemReminder> reminders,
    int horizonDays = 7,
    int limit = 40,
  }) {
    final result = <ItemReminderOccurrence>[];

    for (final reminder in reminders) {
      if (reminder.isDeleted) continue;

      if (reminder.mode == ItemReminderMode.once) {
        final at = reminder.at;
        if (at != null && at.isAfter(now)) {
          result.add(_occurrence(reminder, at));
        }
        continue;
      }

      for (var day = 0; day < horizonDays; day++) {
        final base = DateTime(now.year, now.month, now.day + day);
        if (!reminder.occursOn(base)) continue;
        final at = DateTime(
          base.year,
          base.month,
          base.day,
          reminder.hour,
          reminder.minute,
        );
        if (at.isAfter(now)) result.add(_occurrence(reminder, at));
      }
    }

    result.sort((a, b) {
      final byTime = a.at.compareTo(b.at);
      return byTime != 0 ? byTime : a.todoId.compareTo(b.todoId);
    });
    return result.take(limit).toList(growable: false);
  }

  /// 通知文案：标题为事项标题，正文优先备注，其次分类名，最后兜底文案。
  static ItemReminderMessage compose({
    required TodoItem item,
    Category? category,
  }) {
    final note = item.note?.trim();
    final body = (note != null && note.isNotEmpty)
        ? note
        : (category?.name ?? '待办提醒');
    return ItemReminderMessage(title: item.title.trim(), body: body);
  }

  static ItemReminderOccurrence _occurrence(
    ItemReminder reminder,
    DateTime at,
  ) => ItemReminderOccurrence(
    at: at,
    todoId: reminder.todoId,
    reminderId: reminder.id,
  );
}

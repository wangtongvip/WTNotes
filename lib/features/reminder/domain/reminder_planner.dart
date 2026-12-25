import 'package:wtnotes/features/reminder/domain/reminder_schedule.dart';
import 'package:wtnotes/features/todo/domain/todo_item.dart';

/// 一次待触发的提醒。
class ReminderOccurrence {
  const ReminderOccurrence({required this.at, required this.scheduleId});

  final DateTime at;
  final String scheduleId;

  @override
  bool operator ==(Object other) =>
      identical(this, other) ||
      other is ReminderOccurrence &&
          other.at == at &&
          other.scheduleId == scheduleId;

  @override
  int get hashCode => Object.hash(at, scheduleId);

  @override
  String toString() => 'ReminderOccurrence($scheduleId @ $at)';
}

/// 通知文案。
class ReminderMessage {
  const ReminderMessage({required this.title, required this.body});

  final String title;
  final String body;

  @override
  bool operator ==(Object other) =>
      identical(this, other) ||
      other is ReminderMessage && other.title == title && other.body == body;

  @override
  int get hashCode => Object.hash(title, body);

  @override
  String toString() => 'ReminderMessage($title / $body)';
}

/// 提醒规划：把「提醒时间 + 当前待办」换算成具体触发点与通知文案。
///
/// 全部为纯函数，不接触数据库、时钟与平台通道，因此可以直接单测。
class ReminderPlanner {
  ReminderPlanner._();

  /// 默认提醒时间：上午 09:30 与下午 14:30。
  static const List<(int hour, int minute)> defaultTimes = [(9, 30), (14, 30)];

  /// 通知正文里列出的待办条数。
  static const int previewCount = 3;

  /// 从 [now] 起覆盖 [horizonDays] 天的全部触发点，按时间升序。
  ///
  /// 只保留严格晚于 [now] 的时刻，因此今天的已过期时间点不会重复触发。
  /// 默认额度 [limit] 与条目提醒的 40 条合计 56 条，仍低于 iOS 的 64 条上限。
  static List<ReminderOccurrence> upcoming({
    required DateTime now,
    required List<ReminderSchedule> schedules,
    int horizonDays = 2,
    int limit = 16,
  }) {
    final active =
        schedules
            .where((s) => s.enabled && !s.isDeleted)
            .toList(growable: false)
          ..sort((a, b) {
            final byHour = a.hour.compareTo(b.hour);
            return byHour != 0 ? byHour : a.minute.compareTo(b.minute);
          });

    final result = <ReminderOccurrence>[];
    for (var day = 0; day < horizonDays; day++) {
      final base = DateTime(now.year, now.month, now.day + day);
      for (final schedule in active) {
        final at = DateTime(
          base.year,
          base.month,
          base.day,
          schedule.hour,
          schedule.minute,
        );
        if (at.isAfter(now)) {
          result.add(ReminderOccurrence(at: at, scheduleId: schedule.id));
        }
      }
    }

    result.sort((a, b) {
      final byTime = a.at.compareTo(b.at);
      return byTime != 0 ? byTime : a.scheduleId.compareTo(b.scheduleId);
    });
    return result.take(limit).toList(growable: false);
  }

  /// 生成通知文案：标题给出待办总数，正文列出前 [previewCount] 条标题。
  static ReminderMessage compose({required List<TodoItem> active}) {
    if (active.isEmpty) {
      return const ReminderMessage(title: '待办清单已清空', body: '现在没有待办事项，享受当下。');
    }

    final titles = active
        .map((item) => item.title.trim())
        .where((title) => title.isNotEmpty)
        .take(previewCount)
        .toList(growable: false);

    final lines = titles.map((title) => '· $title').join('\n');
    final remaining = active.length - titles.length;
    final suffix = remaining > 0 ? '\n…还有 $remaining 项' : '';

    return ReminderMessage(
      title: '你有 ${active.length} 条待办',
      body: '$lines$suffix',
    );
  }
}

import 'package:flutter_test/flutter_test.dart';
import 'package:wtnotes/features/category/domain/category.dart';
import 'package:wtnotes/features/item_reminder/domain/item_reminder.dart';
import 'package:wtnotes/features/item_reminder/domain/item_reminder_planner.dart';
import 'package:wtnotes/features/todo/domain/todo_item.dart';
import 'package:wtnotes/features/todo/domain/todo_status.dart';

void main() {
  // 2026-12-23 是周三。
  final now = DateTime(2026, 12, 23, 10, 0);
  final createdAt = DateTime(2026, 12, 23, 9, 0);

  ItemReminder onceAt(String todoId, DateTime at, {String? id}) => ItemReminder(
    id: id ?? 'rem-$todoId',
    todoId: todoId,
    mode: ItemReminderMode.once,
    at: at,
    weekdays: 0,
    hour: at.hour,
    minute: at.minute,
    createdAt: createdAt,
    updatedAt: createdAt,
  );

  ItemReminder weeklyOn(
    String todoId,
    int weekdays, {
    int hour = 9,
    int minute = 30,
    DateTime? deletedAt,
    String? id,
  }) => ItemReminder(
    id: id ?? 'rem-$todoId',
    todoId: todoId,
    mode: ItemReminderMode.weekly,
    at: null,
    weekdays: weekdays,
    hour: hour,
    minute: minute,
    createdAt: createdAt,
    updatedAt: createdAt,
    deletedAt: deletedAt,
  );

  group('upcoming / once', () {
    test('已过期的时刻不产出', () {
      final result = ItemReminderPlanner.upcoming(
        now: now,
        reminders: [onceAt('t1', DateTime(2026, 12, 23, 9, 0))],
      );

      expect(result, isEmpty);
    });

    test('严格晚于 now 才产出', () {
      final at = DateTime(2026, 12, 23, 10, 0);
      final result = ItemReminderPlanner.upcoming(
        now: now,
        reminders: [onceAt('t1', at)],
      );

      expect(result, isEmpty, reason: '等于 now 的时刻不应触发');
    });

    test('未来的时刻产出一条', () {
      final at = DateTime(2026, 12, 25, 14, 0);
      final result = ItemReminderPlanner.upcoming(
        now: now,
        reminders: [onceAt('t1', at)],
      );

      expect(result.length, 1);
      expect(result.single.at, at);
      expect(result.single.todoId, 't1');
      expect(result.single.reminderId, 'rem-t1');
    });

    test('超出窗口的 once 仍然产出（窗口只约束 weekly）', () {
      final at = DateTime(2027, 3, 1, 9, 0);
      final result = ItemReminderPlanner.upcoming(
        now: now,
        reminders: [onceAt('t1', at)],
      );

      expect(result.single.at, at);
    });
  });

  group('upcoming / weekly', () {
    test('只在勾选的星期产出', () {
      // 周一与周三；今天周三但 09:30 已过，下一个周一是 12-28。
      final result = ItemReminderPlanner.upcoming(
        now: now,
        reminders: [
          weeklyOn(
            't1',
            ItemReminder.weekdayBit(1) | ItemReminder.weekdayBit(3),
          ),
        ],
      );

      expect(result.map((e) => e.at), [DateTime(2026, 12, 28, 9, 30)]);
    });

    test('今天尚未到点时当天也会产出', () {
      final result = ItemReminderPlanner.upcoming(
        now: now,
        reminders: [
          weeklyOn('t1', ItemReminder.weekdayBit(3), hour: 20, minute: 0),
        ],
      );

      expect(result.map((e) => e.at), [DateTime(2026, 12, 23, 20, 0)]);
    });

    test('窗口最后一天仍被覆盖', () {
      // 下一个周二是 12-29，即 day 6（horizonDays = 7 的最后一天）。
      final result = ItemReminderPlanner.upcoming(
        now: now,
        reminders: [weeklyOn('t1', ItemReminder.weekdayBit(2))],
      );

      expect(result.map((e) => e.at), [DateTime(2026, 12, 29, 9, 30)]);
    });

    test('每天勾选时窗口内产出全部未来时刻（今天已过点）', () {
      final result = ItemReminderPlanner.upcoming(
        now: now,
        reminders: [weeklyOn('t1', ItemReminder.allWeekdays)],
      );

      // 窗口含今天共 7 天；今天 09:30 已过，只剩未来 6 天。
      expect(result.length, 6);
      expect(result.first.at, DateTime(2026, 12, 24, 9, 30));
      expect(result.last.at, DateTime(2026, 12, 29, 9, 30));
    });

    test('自定义窗口只覆盖指定天数', () {
      final result = ItemReminderPlanner.upcoming(
        now: now,
        reminders: [weeklyOn('t1', ItemReminder.allWeekdays)],
        horizonDays: 2,
      );

      expect(result.map((e) => e.at), [DateTime(2026, 12, 24, 9, 30)]);
    });
  });

  group('upcoming / 过滤与排序', () {
    test('已软删除的提醒被过滤', () {
      final result = ItemReminderPlanner.upcoming(
        now: now,
        reminders: [
          weeklyOn('t1', ItemReminder.allWeekdays, deletedAt: createdAt),
          onceAt('t2', DateTime(2026, 12, 25, 9, 0)),
        ],
      );

      expect(result.map((e) => e.todoId), ['t2']);
    });

    test('按时间升序，同一时刻按 todoId 升序', () {
      final result = ItemReminderPlanner.upcoming(
        now: now,
        reminders: [
          onceAt('b', DateTime(2026, 12, 25, 9, 0)),
          onceAt('a', DateTime(2026, 12, 25, 9, 0)),
          onceAt('c', DateTime(2026, 12, 24, 9, 0)),
        ],
      );

      expect(result.map((e) => e.todoId), ['c', 'a', 'b']);
    });

    test('limit 截断保留最早的若干条', () {
      final result = ItemReminderPlanner.upcoming(
        now: now,
        reminders: [
          onceAt('a', DateTime(2026, 12, 26, 9, 0)),
          onceAt('b', DateTime(2026, 12, 24, 9, 0)),
          onceAt('c', DateTime(2026, 12, 25, 9, 0)),
        ],
        limit: 2,
      );

      expect(result.map((e) => e.todoId), ['b', 'c']);
    });

    test('默认窗口与上限为 7 天 40 条', () {
      expect(ItemReminderPlanner.horizonDays, 7);
      expect(ItemReminderPlanner.limit, 40);
    });
  });

  group('compose', () {
    TodoItem item({String? note, String? categoryId}) => TodoItem(
      id: 't1',
      title: '  写周报  ',
      note: note,
      status: TodoStatus.active,
      position: 1024,
      categoryId: categoryId,
      createdAt: createdAt,
      updatedAt: createdAt,
    );

    Category category() => Category(
      id: 'c1',
      name: '工作',
      color: 0xFF4F46E5,
      position: 1024,
      createdAt: createdAt,
      updatedAt: createdAt,
    );

    test('标题取事项标题，正文优先备注', () {
      final message = ItemReminderPlanner.compose(
        item: item(note: '周五前交'),
        category: category(),
      );

      expect(message.title, '写周报');
      expect(message.body, '周五前交');
    });

    test('无备注时用分类名', () {
      final message = ItemReminderPlanner.compose(
        item: item(),
        category: category(),
      );

      expect(message.body, '工作');
    });

    test('备注只有空白时视为无备注', () {
      final message = ItemReminderPlanner.compose(
        item: item(note: '   '),
        category: category(),
      );

      expect(message.body, '工作');
    });

    test('既无备注也无分类时用兜底文案', () {
      final message = ItemReminderPlanner.compose(item: item());

      expect(message.body, '待办提醒');
    });
  });
}

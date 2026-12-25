import 'package:flutter_test/flutter_test.dart';
import 'package:wtnotes/features/reminder/domain/reminder_planner.dart';
import 'package:wtnotes/features/reminder/domain/reminder_schedule.dart';
import 'package:wtnotes/features/todo/domain/todo_item.dart';
import 'package:wtnotes/features/todo/domain/todo_status.dart';

ReminderSchedule schedule({
  required String id,
  required int hour,
  required int minute,
  bool enabled = true,
  DateTime? deletedAt,
}) => ReminderSchedule(
  id: id,
  hour: hour,
  minute: minute,
  enabled: enabled,
  createdAt: DateTime(2026, 1, 1),
  updatedAt: DateTime(2026, 1, 1),
  deletedAt: deletedAt,
);

TodoItem todo(String title) => TodoItem(
  id: 't-$title',
  title: title,
  status: TodoStatus.active,
  position: 1024,
  createdAt: DateTime(2026, 1, 1),
  updatedAt: DateTime(2026, 1, 1),
);

void main() {
  group('ReminderSchedule', () {
    test('label 补零成 HH:mm', () {
      expect(schedule(id: 'a', hour: 9, minute: 5).label, '09:05');
      expect(schedule(id: 'b', hour: 23, minute: 59).label, '23:59');
      expect(schedule(id: 'c', hour: 0, minute: 0).label, '00:00');
    });

    test('isValidTime 拒绝越界时刻', () {
      expect(ReminderSchedule.isValidTime(0, 0), isTrue);
      expect(ReminderSchedule.isValidTime(23, 59), isTrue);
      expect(ReminderSchedule.isValidTime(24, 0), isFalse);
      expect(ReminderSchedule.isValidTime(-1, 0), isFalse);
      expect(ReminderSchedule.isValidTime(9, 60), isFalse);
      expect(ReminderSchedule.isValidTime(9, -1), isFalse);
    });

    test('copyWith 可显式清除 deletedAt', () {
      final deleted = schedule(
        id: 'a',
        hour: 9,
        minute: 30,
        deletedAt: DateTime(2026, 2, 2),
      );
      expect(deleted.isDeleted, isTrue);
      expect(deleted.copyWith(deletedAt: null).deletedAt, isNull);
      expect(deleted.copyWith(hour: 10).deletedAt, DateTime(2026, 2, 2));
    });
  });

  group('ReminderPlanner.upcoming', () {
    test('今天已过的时间点不会重复触发，只保留次日', () {
      final now = DateTime(2026, 12, 23, 10, 0);
      final result = ReminderPlanner.upcoming(
        now: now,
        schedules: [
          schedule(id: 'morning', hour: 9, minute: 30),
          schedule(id: 'afternoon', hour: 14, minute: 30),
        ],
      );

      expect(result.map((e) => e.at), [
        DateTime(2026, 12, 23, 14, 30),
        DateTime(2026, 12, 24, 9, 30),
        DateTime(2026, 12, 24, 14, 30),
      ]);
      expect(result.first.scheduleId, 'afternoon');
    });

    test('刚到点的时间点不算未来', () {
      final now = DateTime(2026, 12, 23, 9, 30);
      final result = ReminderPlanner.upcoming(
        now: now,
        schedules: [schedule(id: 'a', hour: 9, minute: 30)],
        horizonDays: 1,
      );
      expect(result, isEmpty);
    });

    test('跨月与跨年都能正确进位', () {
      final now = DateTime(2026, 12, 31, 20, 0);
      final schedules = [schedule(id: 'a', hour: 9, minute: 30)];

      // horizonDays 含今天，今天 09:30 已过，只剩次日。
      expect(
        ReminderPlanner.upcoming(
          now: now,
          schedules: schedules,
          horizonDays: 2,
        ).map((e) => e.at),
        [DateTime(2027, 1, 1, 9, 30)],
      );
      expect(
        ReminderPlanner.upcoming(
          now: now,
          schedules: schedules,
          horizonDays: 3,
        ).map((e) => e.at),
        [DateTime(2027, 1, 1, 9, 30), DateTime(2027, 1, 2, 9, 30)],
      );
    });

    test('跳过已关闭与已删除的提醒时间', () {
      final result = ReminderPlanner.upcoming(
        now: DateTime(2026, 12, 23, 8, 0),
        schedules: [
          schedule(id: 'on', hour: 9, minute: 30),
          schedule(id: 'off', hour: 10, minute: 0, enabled: false),
          schedule(
            id: 'gone',
            hour: 11,
            minute: 0,
            deletedAt: DateTime(2026, 12, 1),
          ),
        ],
        horizonDays: 1,
      );
      expect(result.map((e) => e.scheduleId), ['on']);
    });

    test('结果按时间升序且受 limit 截断', () {
      final schedules = [
        schedule(id: 'c', hour: 18, minute: 0),
        schedule(id: 'a', hour: 8, minute: 0),
        schedule(id: 'b', hour: 12, minute: 0),
      ];
      final result = ReminderPlanner.upcoming(
        now: DateTime(2026, 12, 23, 7, 0),
        schedules: schedules,
        limit: 2,
      );
      expect(result.map((e) => e.scheduleId), ['a', 'b']);
    });

    test('默认额度为 16 条，给条目提醒留出排期空间', () {
      final schedules = [
        for (var i = 0; i < 20; i++)
          schedule(id: 's$i', hour: i ~/ 2, minute: (i % 2) * 30),
      ];

      final result = ReminderPlanner.upcoming(
        now: DateTime(2026, 12, 23),
        schedules: schedules,
      );

      expect(result.length, 16);
    });

    test('没有可用提醒时间时返回空列表', () {
      expect(
        ReminderPlanner.upcoming(
          now: DateTime(2026, 12, 23),
          schedules: const [],
        ),
        isEmpty,
      );
    });

    test('默认提醒时间为 09:30 与 14:30', () {
      expect(ReminderPlanner.defaultTimes, [(9, 30), (14, 30)]);
    });
  });

  group('ReminderPlanner.compose', () {
    test('无待办时给出清空文案', () {
      final message = ReminderPlanner.compose(active: const []);
      expect(message.title, '待办清单已清空');
      expect(message.body, contains('没有待办'));
    });

    test('不超过三条时逐条列出且不追加省略提示', () {
      final message = ReminderPlanner.compose(
        active: [todo('写周报'), todo('买牛奶')],
      );
      expect(message.title, '你有 2 条待办');
      expect(message.body, '· 写周报\n· 买牛奶');
    });

    test('超过三条时只列前三条并提示剩余数量', () {
      final message = ReminderPlanner.compose(
        active: [todo('一'), todo('二'), todo('三'), todo('四'), todo('五')],
      );
      expect(message.title, '你有 5 条待办');
      expect(message.body, '· 一\n· 二\n· 三\n…还有 2 项');
    });

    test('空白标题不占用预览名额', () {
      final message = ReminderPlanner.compose(
        active: [todo('  '), todo('甲'), todo('乙'), todo('丙'), todo('丁')],
      );
      expect(message.body, '· 甲\n· 乙\n· 丙\n…还有 2 项');
    });
  });
}

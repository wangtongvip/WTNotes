import 'package:flutter_test/flutter_test.dart';
import 'package:wtnotes/features/item_reminder/domain/item_reminder.dart';

void main() {
  final createdAt = DateTime(2026, 12, 23, 9, 0);

  ItemReminder once({DateTime? at, int hour = 9, int minute = 30}) =>
      ItemReminder(
        id: 'r1',
        todoId: 't1',
        mode: ItemReminderMode.once,
        at: at,
        weekdays: 0,
        hour: hour,
        minute: minute,
        createdAt: createdAt,
        updatedAt: createdAt,
      );

  ItemReminder weekly({
    int weekdays = ItemReminder.allWeekdays,
    int hour = 9,
    int minute = 30,
  }) => ItemReminder(
    id: 'r2',
    todoId: 't2',
    mode: ItemReminderMode.weekly,
    at: null,
    weekdays: weekdays,
    hour: hour,
    minute: minute,
    createdAt: createdAt,
    updatedAt: createdAt,
  );

  group('常量与位运算', () {
    test('weekdayBit 覆盖周一至周日', () {
      expect(ItemReminder.weekdayBit(1), 1);
      expect(ItemReminder.weekdayBit(2), 2);
      expect(ItemReminder.weekdayBit(7), 64);
    });

    test('allWeekdays 与 workdays 掩码正确', () {
      expect(ItemReminder.allWeekdays, 127);
      expect(ItemReminder.workdays, 31);
      for (var weekday = 1; weekday <= 5; weekday++) {
        expect(
          ItemReminder.workdays & ItemReminder.weekdayBit(weekday),
          isNot(0),
        );
      }
      expect(ItemReminder.workdays & ItemReminder.weekdayBit(6), 0);
      expect(ItemReminder.workdays & ItemReminder.weekdayBit(7), 0);
    });
  });

  group('校验', () {
    test('isValidTime 接受一天内的任意时刻', () {
      expect(ItemReminder.isValidTime(0, 0), isTrue);
      expect(ItemReminder.isValidTime(23, 59), isTrue);
      expect(ItemReminder.isValidTime(24, 0), isFalse);
      expect(ItemReminder.isValidTime(0, 60), isFalse);
      expect(ItemReminder.isValidTime(-1, 0), isFalse);
    });

    test('isValidWeekdays 要求至少一天且不越界', () {
      expect(ItemReminder.isValidWeekdays(0), isFalse);
      expect(ItemReminder.isValidWeekdays(1), isTrue);
      expect(ItemReminder.isValidWeekdays(127), isTrue);
      expect(ItemReminder.isValidWeekdays(128), isFalse);
    });
  });

  group('occursOn', () {
    test('once 模式恒不命中', () {
      final reminder = once();
      for (var weekday = 1; weekday <= 7; weekday++) {
        expect(reminder.occursOn(DateTime(2026, 12, 22 + weekday)), isFalse);
      }
    });

    test('weekly 模式按掩码命中', () {
      // 2026-12-28 是周一，12-30 是周三。
      final reminder = weekly(
        weekdays: ItemReminder.weekdayBit(1) | ItemReminder.weekdayBit(3),
      );
      expect(reminder.occursOn(DateTime(2026, 12, 28)), isTrue);
      expect(reminder.occursOn(DateTime(2026, 12, 29)), isFalse);
      expect(reminder.occursOn(DateTime(2026, 12, 30)), isTrue);
    });
  });

  group('文案', () {
    test('timeLabel 补零', () {
      expect(weekly(hour: 9, minute: 5).timeLabel, '09:05');
      expect(weekly(hour: 0, minute: 0).timeLabel, '00:00');
    });

    test('once 的 label 用月日加时刻', () {
      expect(once(at: DateTime(2026, 12, 25, 9, 30)).label, '12月25日 09:30');
    });

    test('once 缺少时刻时退化为纯时间，不抛异常', () {
      expect(once(hour: 8, minute: 15).label, '08:15');
    });

    test('weekly 的 label 按掩码给出四种形态', () {
      expect(weekly(weekdays: ItemReminder.allWeekdays).label, '每天 09:30');
      expect(weekly(weekdays: ItemReminder.workdays).label, '工作日 09:30');
      expect(
        weekly(
          weekdays: ItemReminder.weekdayBit(1) | ItemReminder.weekdayBit(3),
        ).label,
        '每周一、三 09:30',
      );
      expect(weekly(weekdays: ItemReminder.weekdayBit(7)).label, '每周日 09:30');
    });

    test('fullLabel 对 once 给出完整日期，对 weekly 复用 label', () {
      expect(
        once(at: DateTime(2026, 12, 25, 9, 30)).fullLabel,
        '2026年12月25日 09:30',
      );
      expect(weekly(weekdays: ItemReminder.workdays).fullLabel, '工作日 09:30');
    });
  });

  group('copyWith', () {
    test('不传可空字段时保持原值', () {
      final original = once(at: DateTime(2026, 12, 25, 9, 30));
      final copied = original.copyWith(hour: 20);

      expect(copied.at, DateTime(2026, 12, 25, 9, 30));
      expect(copied.hour, 20);
      expect(copied.id, original.id);
      expect(copied.todoId, original.todoId);
    });

    test('显式传 null 时清空可空字段', () {
      final original = once(at: DateTime(2026, 12, 25, 9, 30));
      expect(original.copyWith(at: null).at, isNull);
      expect(original.copyWith(deletedAt: null).deletedAt, isNull);
    });

    test('deletedAt 非空即视为已删除', () {
      final deleted = once().copyWith(deletedAt: createdAt);
      expect(deleted.isDeleted, isTrue);
      expect(once().isDeleted, isFalse);
    });
  });

  group('相等性', () {
    test('全字段相同则相等', () {
      expect(
        once(at: DateTime(2026, 12, 25)),
        once(at: DateTime(2026, 12, 25)),
      );
      expect(
        once(at: DateTime(2026, 12, 25)).hashCode,
        once(at: DateTime(2026, 12, 25)).hashCode,
      );
    });

    test('任一字段不同则不等', () {
      expect(once(hour: 9), isNot(once(hour: 10)));
      expect(weekly(weekdays: 1), isNot(weekly(weekdays: 3)));
    });
  });

  group('ItemReminderMode.fromWire', () {
    test('解析已知取值', () {
      expect(ItemReminderMode.fromWire('once'), ItemReminderMode.once);
      expect(ItemReminderMode.fromWire('weekly'), ItemReminderMode.weekly);
    });

    test('未知取值抛出 StateError', () {
      expect(() => ItemReminderMode.fromWire('monthly'), throwsStateError);
    });
  });
}

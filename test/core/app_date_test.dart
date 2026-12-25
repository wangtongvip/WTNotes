import 'package:flutter_test/flutter_test.dart';
import 'package:wtnotes/core/app_date.dart';
import 'package:wtnotes/core/clock.dart';

void main() {
  group('Clock', () {
    test('FixedClock 返回固定时间', () {
      final clock = FixedClock(DateTime(2026, 12, 23, 9, 30));
      expect(clock.now(), DateTime(2026, 12, 23, 9, 30));
    });

    test('SystemClock 返回当前时间', () {
      
      final before = DateTime.now();
      final now = const SystemClock().now();
      final after = DateTime.now();
      expect(now.isBefore(before), isFalse);
      expect(now.isAfter(after), isFalse);
    });
  });

  group('AppDate.startOfDay', () {
    test('抹掉时分秒毫秒', () {
      expect(
        AppDate.startOfDay(DateTime(2026, 12, 23, 14, 35, 12, 345)),
        DateTime(2026, 12, 23),
      );
    });
  });

  group('AppDate.isSameDay', () {
    test('同一天不同时刻为 true', () {
      expect(
        AppDate.isSameDay(
          DateTime(2026, 12, 23, 1),
          DateTime(2026, 12, 23, 23, 59),
        ),
        isTrue,
      );
    });

    test('跨天为 false', () {
      expect(
        AppDate.isSameDay(DateTime(2026, 12, 23), DateTime(2026, 12, 24)),
        isFalse,
      );
    });
  });

  group('AppDate 逾期判断', () {
    final now = DateTime(2026, 12, 23, 10);

    test('无截止日期不算逾期也不算今天到期', () {
      expect(AppDate.isOverdue(null, now), isFalse);
      expect(AppDate.isDueToday(null, now), isFalse);
    });

    test('昨天到期算逾期', () {
      expect(AppDate.isOverdue(DateTime(2026, 12, 22), now), isTrue);
      expect(AppDate.isDueToday(DateTime(2026, 12, 22), now), isFalse);
    });

    test('今天到期不算逾期', () {
      expect(AppDate.isOverdue(DateTime(2026, 12, 23), now), isFalse);
      expect(AppDate.isDueToday(DateTime(2026, 12, 23), now), isTrue);
    });

    test('明天到期不算逾期也不算今天到期', () {
      expect(AppDate.isOverdue(DateTime(2026, 12, 24), now), isFalse);
      expect(AppDate.isDueToday(DateTime(2026, 12, 24), now), isFalse);
    });

    test('今天稍晚时刻的截止日期仍按天判断，不算逾期', () {
      expect(AppDate.isOverdue(DateTime(2026, 12, 23, 23, 59), now), isFalse);
    });
  });

  group('AppDate 格式化', () {
    test('formatShort 输出 M月d日', () {
      expect(AppDate.formatShort(DateTime(2026, 1, 5)), '1月5日');
      expect(AppDate.formatShort(DateTime(2026, 12, 23)), '12月23日');
    });

    test('formatFull 输出 yyyy年M月d日', () {
      expect(AppDate.formatFull(DateTime(2026, 1, 5)), '2026年1月5日');
    });
  });
}

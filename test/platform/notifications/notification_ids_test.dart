import 'package:flutter_test/flutter_test.dart';
import 'package:wtnotes/platform/notifications/local_notification_service.dart';
import 'package:wtnotes/platform/notifications/notification_service.dart';

ScheduledNotification at(DateTime when, {int slot = 0}) =>
    ScheduledNotification(at: when, title: 't', body: 'b', slot: slot);

void main() {
  group('idFor', () {
    test('同一时刻重复排期得到同一个 id', () {
      final first = at(DateTime(2026, 12, 24, 9, 30));
      final second = at(DateTime(2026, 12, 24, 9, 30));

      expect(
        LocalNotificationService.idFor(first),
        LocalNotificationService.idFor(second),
      );
    });

    test('同一天不同时刻的 id 互不相同', () {
      final ids = <int>{
        for (var minute = 0; minute < 24 * 60; minute++)
          LocalNotificationService.idFor(
            at(DateTime(2026, 12, 24).add(Duration(minutes: minute))),
          ),
      };

      expect(ids.length, 24 * 60);
    });

    test('连续四天内的任意时刻 id 互不相同', () {
      final start = DateTime(2026, 12, 24);
      final ids = <int>{
        for (var day = 0; day < 4; day++)
          for (var minute = 0; minute < 24 * 60; minute++)
            LocalNotificationService.idFor(
              at(start.add(Duration(days: day, minutes: minute))),
            ),
      };

      expect(ids.length, 4 * 24 * 60);
    });

    test('slot 0 的 id 与旧公式完全一致', () {
      final when = DateTime(2026, 12, 24, 9, 30);
      final day =
          DateTime.utc(
            when.year,
            when.month,
            when.day,
          ).millisecondsSinceEpoch ~/
          Duration.millisecondsPerDay;

      expect(
        LocalNotificationService.idFor(at(when)),
        LocalNotificationService.idBase + (day % 4) * 1440 + 9 * 60 + 30,
      );
    });

    test('同一时刻不同 slot 的 id 互不相同', () {
      final when = DateTime(2026, 12, 24, 9, 30);
      final ids = <int>{
        for (var slot = 0; slot < NotificationSlots.count; slot++)
          LocalNotificationService.idFor(at(when, slot: slot)),
      };

      expect(ids.length, NotificationSlots.count);
    });

    test('任意 slot 的 id 落在整个排期段内，且不与立即通知冲突', () {
      for (final slot in [0, 1, 500, NotificationSlots.count - 1]) {
        final id = LocalNotificationService.idFor(
          at(DateTime(2026, 12, 24, 9, 30), slot: slot),
        );

        expect(id, greaterThanOrEqualTo(LocalNotificationService.idBase));
        expect(
          id,
          lessThan(
            LocalNotificationService.idBase +
                LocalNotificationService.totalSpan,
          ),
        );
        expect(id, isNot(LocalNotificationService.immediateId));
      }
    });

    test('排期段总跨度等于 slot 数乘单 slot 跨度', () {
      expect(LocalNotificationService.idSpan, 4 * 24 * 60);
      expect(
        LocalNotificationService.totalSpan,
        NotificationSlots.count * LocalNotificationService.idSpan,
      );
      expect(
        LocalNotificationService.immediateId,
        LocalNotificationService.idBase + LocalNotificationService.totalSpan,
      );
    });
  });

  group('NotificationSlots', () {
    test('同一 todoId 恒等', () {
      const todoId = '01a2a069-8680-7005-b5ff-127081096817';

      expect(
        NotificationSlots.forTodo(todoId),
        NotificationSlots.forTodo(todoId),
      );
    });

    test('落在 1..1000，永不占用保留给全局提醒的 slot 0', () {
      expect(NotificationSlots.count, 1001);

      for (var i = 0; i < 2000; i++) {
        final slot = NotificationSlots.forTodo('todo-$i');
        expect(slot, greaterThanOrEqualTo(1));
        expect(slot, lessThanOrEqualTo(NotificationSlots.count - 1));
      }
    });
  });

  group('staleIds', () {
    test('只清理本应用段内、且不在本次排期里的 id', () {
      final keep = {9105, 9106};

      final stale = LocalNotificationService.staleIds([
        9105,
        9106,
        9107,
        3,
        LocalNotificationService.immediateId,
      ], keep);

      expect(stale, {9107});
    });

    test('全部命中时返回空集', () {
      final stale = LocalNotificationService.staleIds([9105], {9105});

      expect(stale, isEmpty);
    });

    test('清理其他 slot 段内不再需要的旧 id', () {
      final when = DateTime(2026, 12, 24, 9, 30);
      final keptGlobal = LocalNotificationService.idFor(at(when));
      final keptItem = LocalNotificationService.idFor(at(when, slot: 7));
      final droppedItem = LocalNotificationService.idFor(at(when, slot: 9));

      final stale = LocalNotificationService.staleIds(
        [keptGlobal, keptItem, droppedItem],
        {keptGlobal, keptItem},
      );

      expect(stale, {droppedItem});
    });

    test('立即通知的 id 永不被清理', () {
      final stale = LocalNotificationService.staleIds([
        LocalNotificationService.immediateId,
      ], const <int>{});

      expect(stale, isEmpty);
    });
  });
}

import 'package:flutter_test/flutter_test.dart';
import 'package:wtnotes/core/clock.dart';
import 'package:wtnotes/features/item_reminder/domain/item_reminder.dart';
import 'package:wtnotes/features/reminder/application/reminder_scheduler.dart';
import 'package:wtnotes/features/reminder/domain/reminder_schedule.dart';
import 'package:wtnotes/platform/notifications/notification_service.dart';

import '../../support/fake_item_reminder_repository.dart';
import '../../support/fake_reminder_services.dart';
import '../../support/fake_repositories.dart';

void main() {
  final clock = FixedClock(DateTime(2026, 12, 23, 10, 0));

  ReminderSchedule at(String id, int hour, int minute, {bool enabled = true}) =>
      ReminderSchedule(
        id: id,
        hour: hour,
        minute: minute,
        enabled: enabled,
        createdAt: clock.fixed,
        updatedAt: clock.fixed,
      );

  ReminderScheduler build({
    required FakeReminderRepository reminders,
    required FakeAppSettingsRepository settings,
    required FakeNotificationService notifications,
    required FakeTodoRepository todos,
    FakeCategoryRepository? categories,
    FakeItemReminderRepository? itemReminders,
  }) => ReminderScheduler(
    reminders: reminders,
    settings: settings,
    todos: todos,
    categories: categories ?? FakeCategoryRepository(),
    itemReminders: itemReminders ?? FakeItemReminderRepository(todos: todos),
    notifications: notifications,
    clock: clock,
  );

  Future<String> createTodo(
    FakeTodoRepository todos, {
    required String title,
    String? note,
    String? categoryId,
  }) async {
    final created = await todos.create(
      title: title,
      note: note,
      categoryId: categoryId,
    );
    return created.fold(onSuccess: (v) => v.id, onFailure: (e) => throw e);
  }

  Future<void> remindWeekly(
    FakeItemReminderRepository itemReminders,
    String todoId, {
    int weekdays = ItemReminder.allWeekdays,
    int hour = 11,
    int minute = 0,
  }) async {
    final result = await itemReminders.save(
      todoId: todoId,
      mode: ItemReminderMode.weekly,
      weekdays: weekdays,
      hour: hour,
      minute: minute,
    );
    result.fold(onSuccess: (_) => null, onFailure: (e) => throw e);
  }

  test('按提醒时间排期今天剩余与次日，文案取当前待办', () async {
    final todos = FakeTodoRepository();
    await todos.create(title: '写周报');
    await todos.create(title: '买牛奶');
    final notifications = FakeNotificationService();

    final scheduler = build(
      reminders: FakeReminderRepository(
        initial: [at('morning', 9, 30), at('afternoon', 14, 30)],
      ),
      settings: FakeAppSettingsRepository(),
      notifications: notifications,
      todos: todos,
    );

    final report = await scheduler.sync();
    final value = report.fold(onSuccess: (v) => v, onFailure: (e) => throw e);

    expect(value.reason, ReminderSyncReason.scheduled);
    expect(value.scheduled, 3);
    expect(notifications.scheduled.map((e) => e.at), [
      DateTime(2026, 12, 23, 14, 30),
      DateTime(2026, 12, 24, 9, 30),
      DateTime(2026, 12, 24, 14, 30),
    ]);
    expect(notifications.scheduled.first.title, '你有 2 条待办');
    expect(notifications.scheduled.first.body, '· 写周报\n· 买牛奶');
    expect(notifications.scheduled.first.payload, 'reminder:afternoon');
  });

  test('无通知权限时清空排期', () async {
    final notifications = FakeNotificationService(
      permission: NotificationPermission.denied,
    );
    final scheduler = build(
      reminders: FakeReminderRepository(initial: [at('a', 9, 30)]),
      settings: FakeAppSettingsRepository(),
      notifications: notifications,
      todos: FakeTodoRepository(),
    );

    final report = await scheduler.sync();
    final value = report.fold(onSuccess: (v) => v, onFailure: (e) => throw e);

    expect(value.reason, ReminderSyncReason.noPermission);
    expect(notifications.scheduled, isEmpty);
  });

  test('无需权限的平台照常排期', () async {
    final notifications = FakeNotificationService(
      permission: NotificationPermission.notRequired,
    );
    final scheduler = build(
      reminders: FakeReminderRepository(initial: [at('a', 14, 30)]),
      settings: FakeAppSettingsRepository(),
      notifications: notifications,
      todos: FakeTodoRepository(),
    );

    final report = await scheduler.sync();
    expect(
      report.fold(onSuccess: (v) => v.reason, onFailure: (e) => throw e),
      ReminderSyncReason.scheduled,
    );
    expect(notifications.scheduled.length, 2);
  });

  test('提醒时间全部关闭时清空排期', () async {
    final notifications = FakeNotificationService();
    final scheduler = build(
      reminders: FakeReminderRepository(
        initial: [at('a', 9, 30, enabled: false)],
      ),
      settings: FakeAppSettingsRepository(),
      notifications: notifications,
      todos: FakeTodoRepository(),
    );

    final report = await scheduler.sync();
    final value = report.fold(onSuccess: (v) => v, onFailure: (e) => throw e);

    expect(value.reason, ReminderSyncReason.noSchedules);
    expect(notifications.scheduled, isEmpty);
  });

  test('无待办时通知文案提示清单已清空', () async {
    final notifications = FakeNotificationService();
    final scheduler = build(
      reminders: FakeReminderRepository(initial: [at('a', 14, 30)]),
      settings: FakeAppSettingsRepository(),
      notifications: notifications,
      todos: FakeTodoRepository(),
    );

    await scheduler.sync();
    expect(notifications.scheduled.first.title, '待办清单已清空');
  });

  test('排期失败时返回 Failure 而不是抛出', () async {
    final scheduler = build(
      reminders: FakeReminderRepository(initial: [at('a', 14, 30)]),
      settings: FakeAppSettingsRepository(),
      notifications: FakeNotificationService(throwOnReplace: true),
      todos: FakeTodoRepository(),
    );

    final report = await scheduler.sync();
    expect(report.isSuccess, isFalse);
    expect(
      report.fold(onSuccess: (_) => null, onFailure: (e) => e),
      isA<StateError>(),
    );
  });

  test('重排会整体替换旧排期', () async {
    final reminders = FakeReminderRepository(initial: [at('a', 9, 30)]);
    final notifications = FakeNotificationService();
    final todos = FakeTodoRepository();
    final scheduler = build(
      reminders: reminders,
      settings: FakeAppSettingsRepository(),
      notifications: notifications,
      todos: todos,
    );

    await scheduler.sync();
    // 10:00 时 09:30 已过，只剩次日一条。
    expect(notifications.scheduled.map((e) => e.at), [
      DateTime(2026, 12, 24, 9, 30),
    ]);

    final created = await reminders.create(hour: 20, minute: 0);
    final schedule = created.fold(
      onSuccess: (v) => v,
      onFailure: (e) => throw e,
    );
    expect(schedule.hour, 20);

    await scheduler.sync();
    expect(notifications.scheduled.map((e) => e.at), [
      DateTime(2026, 12, 23, 20, 0),
      DateTime(2026, 12, 24, 9, 30),
      DateTime(2026, 12, 24, 20, 0),
    ]);
  });

  group('条目提醒', () {
    test('总开关关闭时仍排条目提醒，不排全局提醒', () async {
      final todos = FakeTodoRepository();
      final todoId = await createTodo(todos, title: '写周报');
      final itemReminders = FakeItemReminderRepository(todos: todos);
      await remindWeekly(itemReminders, todoId);

      final notifications = FakeNotificationService();
      final scheduler = build(
        reminders: FakeReminderRepository(initial: [at('a', 14, 30)]),
        settings: FakeAppSettingsRepository(remindersEnabled: false),
        notifications: notifications,
        todos: todos,
        itemReminders: itemReminders,
      );

      final report = await scheduler.sync();
      final value = report.fold(onSuccess: (v) => v, onFailure: (e) => throw e);

      expect(value.reason, ReminderSyncReason.disabled);
      expect(value.scheduled, 0);
      expect(value.itemScheduled, 7);
      expect(value.total, 7);
      expect(notifications.scheduled.length, 7);
      expect(notifications.scheduled.every((e) => e.slot > 0), isTrue);
      expect(notifications.initializeCalls, 1);
    });

    test('总开关关闭且没有条目提醒时排期为空', () async {
      final notifications = FakeNotificationService();
      final scheduler = build(
        reminders: FakeReminderRepository(initial: [at('a', 14, 30)]),
        settings: FakeAppSettingsRepository(remindersEnabled: false),
        notifications: notifications,
        todos: FakeTodoRepository(),
      );

      final report = await scheduler.sync();
      final value = report.fold(onSuccess: (v) => v, onFailure: (e) => throw e);

      expect(value.reason, ReminderSyncReason.disabled);
      expect(value.total, 0);
      expect(notifications.scheduled, isEmpty);
    });

    test('无通知权限时条目提醒同样不排期', () async {
      final todos = FakeTodoRepository();
      final todoId = await createTodo(todos, title: '写周报');
      final itemReminders = FakeItemReminderRepository(todos: todos);
      await remindWeekly(itemReminders, todoId);

      final notifications = FakeNotificationService(
        permission: NotificationPermission.denied,
      );
      final scheduler = build(
        reminders: FakeReminderRepository(initial: [at('a', 14, 30)]),
        settings: FakeAppSettingsRepository(),
        notifications: notifications,
        todos: todos,
        itemReminders: itemReminders,
      );

      final report = await scheduler.sync();
      final value = report.fold(onSuccess: (v) => v, onFailure: (e) => throw e);

      expect(value.reason, ReminderSyncReason.noPermission);
      expect(value.total, 0);
      expect(notifications.scheduled, isEmpty);
    });

    test('条目通知使用事项的固定 slot、专属 payload 与备注正文', () async {
      final todos = FakeTodoRepository();
      final todoId = await createTodo(todos, title: '写周报', note: '周五前提交');
      final itemReminders = FakeItemReminderRepository(todos: todos);
      // 只勾选周三：7 天窗口内只有今天命中。
      await remindWeekly(
        itemReminders,
        todoId,
        weekdays: ItemReminder.weekdayBit(3),
      );

      final notifications = FakeNotificationService();
      final scheduler = build(
        reminders: FakeReminderRepository(),
        settings: FakeAppSettingsRepository(),
        notifications: notifications,
        todos: todos,
        itemReminders: itemReminders,
      );

      final report = await scheduler.sync();
      final value = report.fold(onSuccess: (v) => v, onFailure: (e) => throw e);

      expect(value.reason, ReminderSyncReason.noSchedules);
      expect(value.itemScheduled, 1);
      final notification = notifications.scheduled.single;
      expect(notification.at, DateTime(2026, 12, 23, 11, 0));
      expect(notification.slot, NotificationSlots.forTodo(todoId));
      expect(notification.payload, 'item-reminder:$todoId');
      expect(notification.title, '写周报');
      expect(notification.body, '周五前提交');
    });

    test('没有备注时正文退化为分类名', () async {
      final todos = FakeTodoRepository();
      final categories = FakeCategoryRepository();
      final created = await categories.create(name: '工作', color: 0xFF2F6BFF);
      final categoryId = created.fold(
        onSuccess: (v) => v.id,
        onFailure: (e) => throw e,
      );
      final todoId = await createTodo(
        todos,
        title: '写周报',
        categoryId: categoryId,
      );
      final itemReminders = FakeItemReminderRepository(todos: todos);
      await remindWeekly(
        itemReminders,
        todoId,
        weekdays: ItemReminder.weekdayBit(3),
      );

      final notifications = FakeNotificationService();
      final scheduler = build(
        reminders: FakeReminderRepository(),
        settings: FakeAppSettingsRepository(),
        notifications: notifications,
        todos: todos,
        categories: categories,
        itemReminders: itemReminders,
      );

      await scheduler.sync();

      expect(notifications.scheduled.single.body, '工作');
    });

    test('已单独设提醒的事项不进全局文案', () async {
      final todos = FakeTodoRepository();
      final reminded = await createTodo(todos, title: '写周报');
      await createTodo(todos, title: '买牛奶');
      final itemReminders = FakeItemReminderRepository(todos: todos);
      await remindWeekly(itemReminders, reminded);

      final notifications = FakeNotificationService();
      final scheduler = build(
        reminders: FakeReminderRepository(initial: [at('a', 14, 30)]),
        settings: FakeAppSettingsRepository(),
        notifications: notifications,
        todos: todos,
        itemReminders: itemReminders,
      );

      await scheduler.sync();

      final global = notifications.scheduled.where((e) => e.slot == 0).toList();
      expect(global, isNotEmpty);
      expect(global.first.title, '你有 1 条待办');
      expect(global.first.body, '· 买牛奶');
    });

    test('全部待办都单独设了提醒时全局文案给出说明', () async {
      final todos = FakeTodoRepository();
      final a = await createTodo(todos, title: '写周报');
      final b = await createTodo(todos, title: '买牛奶');
      final itemReminders = FakeItemReminderRepository(todos: todos);
      await remindWeekly(itemReminders, a);
      await remindWeekly(itemReminders, b);

      final notifications = FakeNotificationService();
      final scheduler = build(
        reminders: FakeReminderRepository(initial: [at('a', 14, 30)]),
        settings: FakeAppSettingsRepository(),
        notifications: notifications,
        todos: todos,
        itemReminders: itemReminders,
      );

      await scheduler.sync();

      final global = notifications.scheduled.where((e) => e.slot == 0).toList();
      expect(global, isNotEmpty);
      expect(global.first.title, '待办都已单独提醒');
    });

    test('同一时刻全局提醒排在条目提醒之前', () async {
      final todos = FakeTodoRepository();
      final todoId = await createTodo(todos, title: '写周报');
      final itemReminders = FakeItemReminderRepository(todos: todos);
      await remindWeekly(
        itemReminders,
        todoId,
        weekdays: ItemReminder.weekdayBit(3),
      );

      final notifications = FakeNotificationService();
      final scheduler = build(
        reminders: FakeReminderRepository(initial: [at('a', 11, 0)]),
        settings: FakeAppSettingsRepository(),
        notifications: notifications,
        todos: todos,
        itemReminders: itemReminders,
      );

      await scheduler.sync();

      final sameMinute = notifications.scheduled
          .where((e) => e.at == DateTime(2026, 12, 23, 11, 0))
          .toList();
      expect(sameMinute.length, 2);
      expect(sameMinute.first.slot, 0);
      expect(sameMinute.last.slot, NotificationSlots.forTodo(todoId));
    });

    test('已完成事项的条目提醒不排期', () async {
      final todos = FakeTodoRepository();
      final todoId = await createTodo(todos, title: '写周报');
      final itemReminders = FakeItemReminderRepository(todos: todos);
      await remindWeekly(itemReminders, todoId);
      await todos.complete(todoId);

      final notifications = FakeNotificationService();
      final scheduler = build(
        reminders: FakeReminderRepository(initial: [at('a', 14, 30)]),
        settings: FakeAppSettingsRepository(),
        notifications: notifications,
        todos: todos,
        itemReminders: itemReminders,
      );

      final report = await scheduler.sync();
      final value = report.fold(onSuccess: (v) => v, onFailure: (e) => throw e);

      expect(value.itemScheduled, 0);
      expect(notifications.scheduled.where((e) => e.slot > 0), isEmpty);
    });
  });

  group('periodLabel', () {
    test('按时段给出自然描述', () {
      expect(at('a', 0, 30).periodLabel, '凌晨 00:30');
      expect(at('b', 9, 30).periodLabel, '上午 09:30');
      expect(at('c', 14, 30).periodLabel, '下午 14:30');
      expect(at('d', 20, 0).periodLabel, '晚上 20:00');
    });
  });
}

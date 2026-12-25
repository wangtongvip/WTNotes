import 'package:wtnotes/core/clock.dart';
import 'package:wtnotes/core/result.dart';
import 'package:wtnotes/features/category/domain/category.dart';
import 'package:wtnotes/features/category/domain/category_repository.dart';
import 'package:wtnotes/features/item_reminder/domain/item_reminder_planner.dart';
import 'package:wtnotes/features/item_reminder/domain/item_reminder_repository.dart';
import 'package:wtnotes/features/reminder/domain/reminder_planner.dart';
import 'package:wtnotes/features/reminder/domain/reminder_repository.dart';
import 'package:wtnotes/features/reminder/domain/reminder_schedule.dart';
import 'package:wtnotes/features/settings/domain/app_settings_repository.dart';
import 'package:wtnotes/features/todo/domain/todo_repository.dart';
import 'package:wtnotes/platform/notifications/notification_service.dart';

/// 一次重排为什么得到当前结果。
enum ReminderSyncReason {
  /// 已按计划排期。
  scheduled,

  /// 提醒总开关关闭。
  disabled,

  /// 系统通知权限未授予。
  noPermission,

  /// 没有启用中的提醒时间。
  noSchedules,
}

/// 一次重排的结果。
class ReminderSyncReport {
  const ReminderSyncReport({
    required this.reason,
    required this.scheduled,
    this.itemScheduled = 0,
  });

  final ReminderSyncReason reason;

  /// 全局提醒排入的条数。
  final int scheduled;

  /// 条目提醒排入的条数。
  final int itemScheduled;

  bool get isScheduled => reason == ReminderSyncReason.scheduled;

  /// 本次实际排入的全部通知条数。
  int get total => scheduled + itemScheduled;
}

/// 提醒调度：把「开关 + 提醒时间 + 当前待办 + 条目提醒」换算成系统通知排期。
///
/// 数据每次变更后整体重排近期触发点。全局提醒与条目提醒合计不超过 56 条，
/// 低于 iOS 64 条待发通知上限，因此通知文案可以按最新待办动态生成。
class ReminderScheduler {
  ReminderScheduler({
    required this.reminders,
    required this.settings,
    required this.todos,
    required this.categories,
    required this.itemReminders,
    required this.notifications,
    required this.clock,
  });

  final ReminderRepository reminders;
  final AppSettingsRepository settings;
  final TodoRepository todos;
  final CategoryRepository categories;
  final ItemReminderRepository itemReminders;
  final NotificationService notifications;
  final Clock clock;

  /// 重排近期提醒，返回实际排入的条数。
  ///
  /// 无权限时一律清空排期。提醒总开关只管全局提醒，条目提醒始终生效。
  Future<Result<ReminderSyncReport>> sync() async {
    try {
      await notifications.initialize();
      final permission = await notifications.permissionStatus();
      if (permission == NotificationPermission.denied) {
        await notifications.replaceAll(const []);
        return const Success(
          ReminderSyncReport(
            reason: ReminderSyncReason.noPermission,
            scheduled: 0,
          ),
        );
      }

      final now = clock.now();
      final active = _unwrap(await todos.listActive());
      final itemReminderList = _unwrap(
        await itemReminders.listForActiveTodos(),
      );

      final planned = <ScheduledNotification>[];
      if (itemReminderList.isNotEmpty) {
        final categoryById = <String, Category>{
          for (final category in _unwrap(await categories.list()))
            category.id: category,
        };
        final itemById = {for (final item in active) item.id: item};
        for (final occurrence in ItemReminderPlanner.upcoming(
          now: now,
          reminders: itemReminderList,
        )) {
          final item = itemById[occurrence.todoId];
          if (item == null) continue;
          final message = ItemReminderPlanner.compose(
            item: item,
            category: categoryById[item.categoryId],
          );
          planned.add(
            ScheduledNotification(
              at: occurrence.at,
              title: message.title,
              body: message.body,
              payload: 'item-reminder:${occurrence.todoId}',
              slot: NotificationSlots.forTodo(occurrence.todoId),
            ),
          );
        }
      }
      final itemScheduled = planned.length;

      var reason = ReminderSyncReason.disabled;
      var scheduled = 0;
      if (_unwrap(await settings.remindersEnabled())) {
        final schedules = _unwrap(await reminders.list());
        final occurrences = ReminderPlanner.upcoming(
          now: now,
          schedules: schedules,
        );
        if (occurrences.isEmpty) {
          reason = ReminderSyncReason.noSchedules;
        } else {
          reason = ReminderSyncReason.scheduled;
          final remindedIds = itemReminderList
              .map((reminder) => reminder.todoId)
              .toSet();
          final remaining = active
              .where((item) => !remindedIds.contains(item.id))
              .toList(growable: false);
          final message = remaining.isEmpty && active.isNotEmpty
              ? const ReminderMessage(title: '待办都已单独提醒', body: '今天没有需要统一提醒的事项。')
              : ReminderPlanner.compose(active: remaining);
          for (final occurrence in occurrences) {
            planned.add(
              ScheduledNotification(
                at: occurrence.at,
                title: message.title,
                body: message.body,
                payload: 'reminder:${occurrence.scheduleId}',
              ),
            );
            scheduled++;
          }
        }
      }

      planned.sort((a, b) {
        final byTime = a.at.compareTo(b.at);
        if (byTime != 0) return byTime;
        final bySlot = a.slot.compareTo(b.slot);
        if (bySlot != 0) return bySlot;
        return (a.payload ?? '').compareTo(b.payload ?? '');
      });
      await notifications.replaceAll(planned);

      return Success(
        ReminderSyncReport(
          reason: reason,
          scheduled: scheduled,
          itemScheduled: itemScheduled,
        ),
      );
    } catch (error) {
      return Failure(error);
    }
  }

  static T _unwrap<T>(Result<T> result) => result.fold(
    onSuccess: (value) => value,
    onFailure: (error) => throw error,
  );
}

/// 供 UI 展示的提醒时间行。
extension ReminderScheduleDisplay on ReminderSchedule {
  /// `上午 09:30` / `下午 02:30` 形式的自然描述。
  String get periodLabel {
    final period = hour < 6
        ? '凌晨'
        : hour < 12
        ? '上午'
        : hour < 18
        ? '下午'
        : '晚上';
    return '$period $label';
  }
}

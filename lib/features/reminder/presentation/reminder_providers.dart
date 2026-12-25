import 'dart:async';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:wtnotes/core/clock.dart';
import 'package:wtnotes/core/result.dart';
import 'package:wtnotes/data/providers.dart';
import 'package:wtnotes/features/reminder/application/reminder_scheduler.dart';
import 'package:wtnotes/features/reminder/domain/reminder_planner.dart';
import 'package:wtnotes/features/reminder/domain/reminder_repository.dart';
import 'package:wtnotes/features/reminder/domain/reminder_schedule.dart';
import 'package:wtnotes/platform/notifications/notification_provider.dart';
import 'package:wtnotes/platform/notifications/notification_service.dart';

/// 未删除的提醒时间，按一天内的先后升序。
final reminderSchedulesProvider = FutureProvider<List<ReminderSchedule>>((
  ref,
) async {
  final repo = await ref.watch(reminderRepositoryProvider.future);
  return _unwrap(await repo.list());
});

/// 提醒总开关。
final remindersEnabledProvider = FutureProvider<bool>((ref) async {
  final repo = await ref.watch(appSettingsRepositoryProvider.future);
  return _unwrap(await repo.remindersEnabled());
});

/// 系统通知权限现状。
final notificationPermissionProvider = FutureProvider<NotificationPermission>((
  ref,
) async {
  final service = ref.watch(notificationServiceProvider);
  return service.permissionStatus();
});

/// 是否需要首次启动的授权引导：提醒开着、还没引导过、且权限确实缺失。
final notificationPromptProvider = FutureProvider<bool>((ref) async {
  try {
    final settings = await ref.watch(appSettingsRepositoryProvider.future);
    if (!_unwrap(await settings.remindersEnabled())) return false;
    if (_unwrap(await settings.notificationPromptShown())) return false;
    final service = ref.watch(notificationServiceProvider);
    return await service.permissionStatus() == NotificationPermission.denied;
  } catch (_) {
    // 读不到状态就不打扰用户。
    return false;
  }
});

final reminderSchedulerProvider = FutureProvider<ReminderScheduler>((
  ref,
) async {
  final reminders = await ref.watch(reminderRepositoryProvider.future);
  final settings = await ref.watch(appSettingsRepositoryProvider.future);
  final todos = await ref.watch(todoRepositoryProvider.future);
  final categories = await ref.watch(categoryRepositoryProvider.future);
  final itemReminders = await ref.watch(itemReminderRepositoryProvider.future);
  return ReminderScheduler(
    reminders: reminders,
    settings: settings,
    todos: todos,
    categories: categories,
    itemReminders: itemReminders,
    notifications: ref.watch(notificationServiceProvider),
    clock: const SystemClock(),
  );
});

/// 最近一次重排的结果。
class ReminderSyncStatus {
  const ReminderSyncStatus({this.report, this.error, this.running = false});

  final ReminderSyncReport? report;
  final Object? error;
  final bool running;

  bool get hasError => error != null;
}

/// 把「数据变了」翻译成一次防抖后的整体重排。
class ReminderSyncNotifier extends Notifier<ReminderSyncStatus> {
  Timer? _timer;

  @override
  ReminderSyncStatus build() {
    ref.onDispose(() => _timer?.cancel());
    return const ReminderSyncStatus();
  }

  /// 防抖重排。连续多次数据变更只会真正排期一次。
  void request({Duration delay = const Duration(milliseconds: 400)}) {
    _timer?.cancel();
    _timer = Timer(delay, () => unawaited(syncNow()));
  }

  /// 立即重排并等待结果。
  Future<ReminderSyncStatus> syncNow() async {
    _timer?.cancel();
    _timer = null;
    if (!ref.mounted) return state;
    state = ReminderSyncStatus(
      report: state.report,
      error: state.error,
      running: true,
    );
    try {
      final scheduler = await ref.read(reminderSchedulerProvider.future);
      final result = await scheduler.sync();
      return _settle(
        result.fold(
          onSuccess: (report) => ReminderSyncStatus(report: report),
          onFailure: (error) => ReminderSyncStatus(error: error),
        ),
      );
    } catch (error) {
      return _settle(ReminderSyncStatus(error: error));
    }
  }

  ReminderSyncStatus _settle(ReminderSyncStatus next) {
    if (ref.mounted) state = next;
    return next;
  }
}

final reminderSyncProvider =
    NotifierProvider<ReminderSyncNotifier, ReminderSyncStatus>(
      ReminderSyncNotifier.new,
    );

/// 提醒相关写操作。成功后统一刷新并重排。
class ReminderActions {
  const ReminderActions(this.ref);

  final WidgetRef ref;

  Future<Result<ReminderSchedule>> create({
    required int hour,
    required int minute,
  }) => _run((repo) => repo.create(hour: hour, minute: minute));

  Future<Result<ReminderSchedule>> update(ReminderSchedule schedule) =>
      _run((repo) => repo.update(schedule));

  Future<Result<void>> remove(String id) => _run((repo) => repo.softDelete(id));

  /// 切换提醒总开关。
  Future<Result<void>> setEnabled(bool value) async {
    final repo = await ref.read(appSettingsRepositoryProvider.future);
    final result = await repo.setRemindersEnabled(value);
    if (result.isSuccess) {
      ref.invalidate(remindersEnabledProvider);
      ref.invalidate(notificationPromptProvider);
      _resync();
    }
    return result;
  }

  /// 申请通知权限并立即重排，返回申请后的权限状态。
  Future<NotificationPermission> requestPermission() async {
    final permission = await ref
        .read(notificationServiceProvider)
        .requestPermission();
    await dismissPrompt();
    ref.invalidate(notificationPermissionProvider);
    await ref.read(reminderSyncProvider.notifier).syncNow();
    return permission;
  }

  /// 记录「已引导过」，避免下次启动再弹一次。
  Future<void> dismissPrompt() async {
    final repo = await ref.read(appSettingsRepositoryProvider.future);
    await repo.setNotificationPromptShown();
    ref.invalidate(notificationPromptProvider);
  }

  Future<bool> openSystemSettings() async {
    final opened = await ref
        .read(notificationServiceProvider)
        .openSystemSettings();
    ref.invalidate(notificationPermissionProvider);
    return opened;
  }

  /// 立刻发一条通知，用于确认系统通道可用。
  Future<Result<void>> sendTestNotification() async {
    try {
      final todos = await ref.read(todoRepositoryProvider.future);
      final active = _unwrap(await todos.listActive());
      final message = ReminderPlanner.compose(active: active);
      await ref
          .read(notificationServiceProvider)
          .showNow(
            title: message.title,
            body: message.body,
            payload: 'reminder:test',
          );
      return const Success(null);
    } catch (error) {
      return Failure(error);
    }
  }

  Future<Result<T>> _run<T>(
    Future<Result<T>> Function(ReminderRepository) action,
  ) async {
    final repo = await ref.read(reminderRepositoryProvider.future);
    final result = await action(repo);
    if (result.isSuccess) {
      ref.invalidate(reminderSchedulesProvider);
      _resync();
    }
    return result;
  }

  void _resync() => ref.read(reminderSyncProvider.notifier).request();
}

T _unwrap<T>(Result<T> result) =>
    result.fold(onSuccess: (value) => value, onFailure: (error) => throw error);

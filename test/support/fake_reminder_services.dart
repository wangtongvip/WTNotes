import 'package:wtnotes/core/app_exception.dart';
import 'package:wtnotes/core/result.dart';
import 'package:wtnotes/features/reminder/domain/reminder_repository.dart';
import 'package:wtnotes/features/reminder/domain/reminder_schedule.dart';
import 'package:wtnotes/features/settings/domain/app_settings_repository.dart';
import 'package:wtnotes/platform/notifications/notification_service.dart';

/// 内存版提醒时间仓储。
class FakeReminderRepository implements ReminderRepository {
  FakeReminderRepository({List<ReminderSchedule> initial = const []})
    : _items = List<ReminderSchedule>.from(initial);

  final List<ReminderSchedule> _items;
  int _counter = 0;

  static final DateTime _now = DateTime(2026, 12, 23, 9, 0);

  @override
  Future<Result<List<ReminderSchedule>>> list() async => Success(
    _items.where((e) => !e.isDeleted).toList()..sort((a, b) {
      final byHour = a.hour.compareTo(b.hour);
      return byHour != 0 ? byHour : a.minute.compareTo(b.minute);
    }),
  );

  @override
  Future<Result<ReminderSchedule>> create({
    required int hour,
    required int minute,
  }) async {
    if (!ReminderSchedule.isValidTime(hour, minute)) {
      return const Failure(InvalidArgumentException('提醒时间不合法'));
    }
    if (_items.any(
      (e) => !e.isDeleted && e.hour == hour && e.minute == minute,
    )) {
      final label =
          '${hour.toString().padLeft(2, '0')}:${minute.toString().padLeft(2, '0')}';
      return Failure(InvalidArgumentException('提醒时间 $label 已存在'));
    }
    _counter++;
    final schedule = ReminderSchedule(
      id: 'rem-$_counter',
      hour: hour,
      minute: minute,
      enabled: true,
      createdAt: _now,
      updatedAt: _now,
    );
    _items.add(schedule);
    return Success(schedule);
  }

  @override
  Future<Result<ReminderSchedule>> update(ReminderSchedule schedule) async {
    final index = _items.indexWhere((e) => e.id == schedule.id);
    if (index < 0 || _items[index].isDeleted) {
      return Failure(NotFoundException('提醒时间不存在: ${schedule.id}'));
    }
    final updated = schedule.copyWith(updatedAt: _now);
    _items[index] = updated;
    return Success(updated);
  }

  @override
  Future<Result<void>> softDelete(String id) async {
    final index = _items.indexWhere((e) => e.id == id);
    if (index < 0 || _items[index].isDeleted) {
      return Failure(NotFoundException('提醒时间不存在: $id'));
    }
    _items[index] = _items[index].copyWith(deletedAt: _now);
    return const Success(null);
  }

  @override
  Future<Result<void>> seedDefaults() async {
    if (_items.any((e) => !e.isDeleted)) return const Success(null);
    for (final (hour, minute) in const [(9, 30), (14, 30)]) {
      await create(hour: hour, minute: minute);
    }
    return const Success(null);
  }
}

/// 内存版应用设置仓储。
class FakeAppSettingsRepository implements AppSettingsRepository {
  FakeAppSettingsRepository({bool remindersEnabled = true})
    : enabled = remindersEnabled;

  bool enabled;
  bool promptShown = false;

  @override
  Future<Result<bool>> remindersEnabled() async => Success(enabled);

  @override
  Future<Result<void>> setRemindersEnabled(bool value) async {
    enabled = value;
    return const Success(null);
  }

  @override
  Future<Result<bool>> notificationPromptShown() async => Success(promptShown);

  @override
  Future<Result<void>> setNotificationPromptShown() async {
    promptShown = true;
    return const Success(null);
  }
}

/// 记录调用的通知服务替身。
class FakeNotificationService implements NotificationService {
  FakeNotificationService({
    this.permission = NotificationPermission.granted,
    this.throwOnReplace = false,
  });

  NotificationPermission permission;
  bool throwOnReplace;

  int initializeCalls = 0;
  int requestPermissionCalls = 0;
  int openSettingsCalls = 0;
  List<ScheduledNotification> scheduled = const [];
  List<ScheduledNotification> shown = const [];

  @override
  Future<void> initialize() async => initializeCalls++;

  @override
  Future<NotificationPermission> permissionStatus() async => permission;

  @override
  Future<NotificationPermission> requestPermission() async {
    requestPermissionCalls++;
    return permission;
  }

  @override
  Future<bool> openSystemSettings() async {
    openSettingsCalls++;
    return true;
  }

  @override
  Future<void> replaceAll(List<ScheduledNotification> notifications) async {
    if (throwOnReplace) throw StateError('排期失败');
    scheduled = List<ScheduledNotification>.from(notifications);
  }

  @override
  Future<void> showNow({
    required String title,
    required String body,
    String? payload,
  }) async {
    shown = [
      ...shown,
      ScheduledNotification(
        at: DateTime(2026, 12, 23),
        title: title,
        body: body,
        payload: payload,
      ),
    ];
  }

  @override
  Future<int> pendingCount() async => scheduled.length;
}

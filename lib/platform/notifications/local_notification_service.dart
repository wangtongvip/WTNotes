import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';
import 'package:flutter_local_notifications/flutter_local_notifications.dart';
import 'package:flutter_timezone/flutter_timezone.dart';
import 'package:timezone/data/latest_all.dart' as tz;
import 'package:timezone/timezone.dart' as tz;
import 'package:wtnotes/platform/notifications/notification_service.dart';

/// 基于 flutter_local_notifications 的通知实现。
///
/// 覆盖 Android / iOS / macOS / Windows / Linux。鸿蒙端无官方适配，
/// 届时用同一接口另写一份实现即可，业务层不受影响。
class LocalNotificationService implements NotificationService {
  LocalNotificationService({FlutterLocalNotificationsPlugin? plugin})
    : _plugin = plugin ?? FlutterLocalNotificationsPlugin();

  final FlutterLocalNotificationsPlugin _plugin;

  /// 本应用占用的通知 id 段：[idBase, idBase + totalSpan)。
  ///
  /// id 由「slot + 日期 + 时刻」决定而不是由排期顺序决定：同一时刻在任何一次
  /// 重排里都拿到同一个 id，重排只需覆盖，不必先取消再添加。
  /// slot 0 的 id 与引入 slot 之前的公式完全一致，全局提醒不受影响。
  static const int idBase = 9100;
  static const int _daySlots = 4;
  static const int _minutesPerDay = 24 * 60;
  static const int idSpan = _daySlots * _minutesPerDay;

  /// 全部 slot 占用的总跨度。
  static const int totalSpan = NotificationSlots.count * idSpan;

  /// 立即通知专用 id，放在排期段之外，重排不会动它。
  static const int immediateId = idBase + totalSpan;

  /// 一条排期通知的稳定 id。同一 slot 内连续 [_daySlots] 天的任意时刻互不冲突。
  static int idFor(ScheduledNotification notification) {
    final at = notification.at;
    final day =
        DateTime.utc(at.year, at.month, at.day).millisecondsSinceEpoch ~/
        Duration.millisecondsPerDay;
    return idBase +
        notification.slot * idSpan +
        (day % _daySlots) * _minutesPerDay +
        at.hour * 60 +
        at.minute;
  }

  /// [existing] 里落在本应用 id 段、且不在 [keep] 中的 id：只有这些需要取消。
  static Set<int> staleIds(Iterable<int> existing, Set<int> keep) => existing
      .where(
        (id) => id >= idBase && id < idBase + totalSpan && !keep.contains(id),
      )
      .toSet();

  static const String _channelId = 'wtnotes_reminders';

  static const NotificationDetails _details = NotificationDetails(
    android: AndroidNotificationDetails(
      _channelId,
      '待办提醒',
      channelDescription: '每天在设定时间提醒检查待办清单',
      importance: Importance.high,
      priority: Priority.high,
    ),
    iOS: DarwinNotificationDetails(),
    macOS: DarwinNotificationDetails(),
    linux: LinuxNotificationDetails(urgency: LinuxNotificationUrgency.normal),
    windows: WindowsNotificationDetails(),
  );

  bool _initialized = false;
  bool _initializing = false;

  /// 精确闹钟能力缓存。null 表示还没探测过；查询权限时会强制刷新，
  /// 因为用户随时可能在系统设置里开关它。
  bool? _exactAlarms;

  @override
  Future<void> initialize() async {
    if (_initialized || _initializing) return;
    _initializing = true;
    try {
      tz.initializeTimeZones();
      await _resolveLocalTimezone();
      await _plugin.initialize(
        settings: const InitializationSettings(
          android: AndroidInitializationSettings('ic_notification'),
          // 权限统一由 requestPermission 申请，初始化阶段不弹窗。
          iOS: DarwinInitializationSettings(
            requestAlertPermission: false,
            requestBadgePermission: false,
            requestSoundPermission: false,
          ),
          macOS: DarwinInitializationSettings(
            requestAlertPermission: false,
            requestBadgePermission: false,
            requestSoundPermission: false,
          ),
          linux: LinuxInitializationSettings(defaultActionName: '打开'),
          windows: WindowsInitializationSettings(
            appName: 'WTNotes',
            appUserModelId: 'WTNotes.WTNotes.1',
            guid: '9d3f1c2a-6b47-4f58-9c31-2f7a5e0d8b64',
          ),
        ),
      );
      _initialized = true;
    } finally {
      _initializing = false;
    }
  }

  /// 把 timezone 包的本地时区对齐到设备时区。
  ///
  /// 拿不到 IANA 标识时按当前 UTC 偏移挑一个等效时区，避免提醒整体偏移。
  Future<void> _resolveLocalTimezone() async {
    try {
      final info = await FlutterTimezone.getLocalTimezone();
      tz.setLocalLocation(tz.getLocation(info.identifier));
      return;
    } catch (_) {
      // 继续走偏移兜底。
    }

    final offset = DateTime.now().timeZoneOffset;
    for (final location in tz.timeZoneDatabase.locations.values) {
      try {
        if (location.currentTimeZone.offset == offset) {
          tz.setLocalLocation(location);
          return;
        }
      } catch (_) {
        // 个别时区数据可能不完整，跳过。
      }
    }
  }

  @override
  Future<NotificationPermission> permissionStatus() async {
    await initialize();
    switch (defaultTargetPlatform) {
      case TargetPlatform.android:
        final android = _plugin
            .resolvePlatformSpecificImplementation<
              AndroidFlutterLocalNotificationsPlugin
            >();
        final enabled = await android?.areNotificationsEnabled() ?? false;
        await _refreshExactAlarms();
        return _fromEnabled(enabled);
      case TargetPlatform.iOS:
        final ios = _plugin
            .resolvePlatformSpecificImplementation<
              IOSFlutterLocalNotificationsPlugin
            >();
        final options = await ios?.checkPermissions();
        return _fromEnabled(options?.isEnabled ?? false);
      case TargetPlatform.macOS:
        final macos = _plugin
            .resolvePlatformSpecificImplementation<
              MacOSFlutterLocalNotificationsPlugin
            >();
        final options = await macos?.checkPermissions();
        return _fromEnabled(options?.isEnabled ?? false);
      case TargetPlatform.windows:
      case TargetPlatform.linux:
      case TargetPlatform.fuchsia:
        return NotificationPermission.notRequired;
    }
  }

  @override
  Future<NotificationPermission> requestPermission() async {
    await initialize();
    switch (defaultTargetPlatform) {
      case TargetPlatform.android:
        final android = _plugin
            .resolvePlatformSpecificImplementation<
              AndroidFlutterLocalNotificationsPlugin
            >();
        final granted =
            await android?.requestNotificationsPermission() ?? false;
        // 精确闹钟权限不主动弹窗申请：拿不到就用近似提醒，避免静默失效。
        await _refreshExactAlarms();
        return _fromEnabled(granted);
      case TargetPlatform.iOS:
        final ios = _plugin
            .resolvePlatformSpecificImplementation<
              IOSFlutterLocalNotificationsPlugin
            >();
        final granted = await ios?.requestPermissions(
          alert: true,
          badge: true,
          sound: true,
        );
        return _fromEnabled(granted ?? false);
      case TargetPlatform.macOS:
        final macos = _plugin
            .resolvePlatformSpecificImplementation<
              MacOSFlutterLocalNotificationsPlugin
            >();
        final granted = await macos?.requestPermissions(
          alert: true,
          badge: true,
          sound: true,
        );
        return _fromEnabled(granted ?? false);
      case TargetPlatform.windows:
      case TargetPlatform.linux:
      case TargetPlatform.fuchsia:
        return NotificationPermission.notRequired;
    }
  }

  @override
  Future<bool> openSystemSettings() async {
    await initialize();
    try {
      return await _plugin.openAppNotificationSettings() ?? false;
    } catch (_) {
      return false;
    }
  }

  @override
  Future<void> replaceAll(List<ScheduledNotification> notifications) async {
    await initialize();

    final keep = <int>{};
    final planned = <(int, ScheduledNotification)>[];
    for (final notification in notifications) {
      final id = idFor(notification);
      if (keep.add(id)) planned.add((id, notification));
    }

    // 只清掉不再需要的旧排期。仍在排期里的 id 不取消、只覆盖：
    // cancel() 会连带移除已投递的通知，macOS 随后会把它们重新弹一遍。
    try {
      final pending = await _plugin.pendingNotificationRequests();
      for (final id in staleIds(pending.map((request) => request.id), keep)) {
        await _plugin.cancel(id: id);
      }
    } catch (_) {
      // 平台不支持查询待发通知时跳过清理：旧排期会被同 id 的新排期覆盖。
    }

    for (final (id, notification) in planned) {
      await _schedule(id, notification);
    }
  }

  @override
  Future<void> showNow({
    required String title,
    required String body,
    String? payload,
  }) async {
    await initialize();
    await _plugin.show(
      id: immediateId,
      title: title,
      body: body,
      notificationDetails: _details,
      payload: payload,
    );
  }

  @override
  Future<int> pendingCount() async {
    await initialize();
    try {
      final pending = await _plugin.pendingNotificationRequests();
      return pending
          .where((p) => p.id >= idBase && p.id < idBase + totalSpan)
          .length;
    } catch (_) {
      return 0;
    }
  }

  /// 重新探测精确闹钟能力并写入缓存。非 Android 平台恒为 false。
  Future<bool> _refreshExactAlarms() async {
    if (defaultTargetPlatform != TargetPlatform.android) {
      return _exactAlarms = false;
    }
    final android = _plugin
        .resolvePlatformSpecificImplementation<
          AndroidFlutterLocalNotificationsPlugin
        >();
    return _exactAlarms =
        await android?.canScheduleExactNotifications() ?? false;
  }

  Future<void> _schedule(int id, ScheduledNotification notification) async {
    final at = tz.TZDateTime.from(notification.at, tz.local);
    final exact = _exactAlarms ?? await _refreshExactAlarms();
    final mode = exact
        ? AndroidScheduleMode.exactAllowWhileIdle
        : AndroidScheduleMode.inexactAllowWhileIdle;

    try {
      await _plugin.zonedSchedule(
        id: id,
        scheduledDate: at,
        notificationDetails: _details,
        androidScheduleMode: mode,
        title: notification.title,
        body: notification.body,
        payload: notification.payload,
      );
    } catch (error) {
      // 精确闹钟权限被回收时降级为近似提醒，而不是让这条提醒直接消失。
      final canDegrade =
          defaultTargetPlatform == TargetPlatform.android &&
          mode != AndroidScheduleMode.inexactAllowWhileIdle;
      if (!canDegrade || error is! PlatformException) rethrow;
      _exactAlarms = false;
      await _plugin.zonedSchedule(
        id: id,
        scheduledDate: at,
        notificationDetails: _details,
        androidScheduleMode: AndroidScheduleMode.inexactAllowWhileIdle,
        title: notification.title,
        body: notification.body,
        payload: notification.payload,
      );
    }
  }

  static NotificationPermission _fromEnabled(bool enabled) =>
      enabled ? NotificationPermission.granted : NotificationPermission.denied;
}

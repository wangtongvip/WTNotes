import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:wtnotes/platform/notifications/local_notification_service.dart';
import 'package:wtnotes/platform/notifications/notification_service.dart';

/// 系统通知服务。鸿蒙等无官方适配的平台只需换一份实现。
final notificationServiceProvider = Provider<NotificationService>(
  (ref) => LocalNotificationService(),
);

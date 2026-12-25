import 'package:wtnotes/core/result.dart';

/// 应用级设置仓储接口。
abstract interface class AppSettingsRepository {
  /// 提醒总开关。未设置过时返回默认值。
  Future<Result<bool>> remindersEnabled();

  Future<Result<void>> setRemindersEnabled(bool value);

  /// 是否已经向用户展示过通知授权引导。
  Future<Result<bool>> notificationPromptShown();

  Future<Result<void>> setNotificationPromptShown();
}

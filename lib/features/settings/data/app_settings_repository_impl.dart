import 'package:sqflite_common/sqlite_api.dart';
import 'package:wtnotes/core/result.dart';
import 'package:wtnotes/features/settings/data/app_settings_dao.dart';
import 'package:wtnotes/features/settings/domain/app_settings_repository.dart';

class AppSettingsRepositoryImpl implements AppSettingsRepository {
  AppSettingsRepositoryImpl({
    required this.db,
    this.dao = const AppSettingsDao(),
  });

  final Database db;
  final AppSettingsDao dao;

  static const String _remindersEnabledKey = 'reminders_enabled';
  static const String _promptShownKey = 'notification_prompt_shown';

  @override
  Future<Result<bool>> remindersEnabled() =>
      _readBool(_remindersEnabledKey, defaultValue: true);

  @override
  Future<Result<void>> setRemindersEnabled(bool value) => _guard(
    () => dao.write(db, _remindersEnabledKey, value ? 'true' : 'false'),
  );

  @override
  Future<Result<bool>> notificationPromptShown() =>
      _readBool(_promptShownKey, defaultValue: false);

  @override
  Future<Result<void>> setNotificationPromptShown() =>
      _guard(() => dao.write(db, _promptShownKey, 'true'));

  Future<Result<bool>> _readBool(String key, {required bool defaultValue}) =>
      _guard(() async {
        final raw = await dao.read(db, key);
        return raw == null ? defaultValue : raw == 'true';
      });

  Future<Result<T>> _guard<T>(Future<T> Function() action) async {
    try {
      return Success(await action());
    } catch (error) {
      return Failure(error);
    }
  }
}

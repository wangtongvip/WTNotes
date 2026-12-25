import 'package:wtnotes/core/app_exception.dart';
import 'package:wtnotes/features/backup/domain/backup_codec.dart';

/// 把异常翻译成可以直接展示给用户的文案。
///
/// 领域异常自带中文说明，直接用；其余异常只回退到 `toString()`，
/// 避免把栈信息或英文异常抛到界面上。
String describeError(Object error) => switch (error) {
  InvalidArgumentException(:final message) => message,
  NotFoundException(:final message) => message,
  BackupFormatException(:final message) => message,
  _ => '操作失败：$error',
};

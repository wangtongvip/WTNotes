/// 编辑器产出的提醒草稿。只描述用户想要什么，不携带持久化字段。
sealed class ReminderDraft {
  const ReminderDraft();
}

/// 指定日期时间，只提醒一次。
class OnceReminderDraft extends ReminderDraft {
  const OnceReminderDraft({required this.at});

  final DateTime at;
}

/// 每周的若干天循环提醒。[weekdays] 为周一至周日的位掩码。
class WeeklyReminderDraft extends ReminderDraft {
  const WeeklyReminderDraft({
    required this.weekdays,
    required this.hour,
    required this.minute,
  });

  final int weekdays;
  final int hour;
  final int minute;
}

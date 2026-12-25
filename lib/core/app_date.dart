/// 日期工具。约定：截止日期只精确到日，统一按本地零点处理。
class AppDate {
  AppDate._();

  static DateTime startOfDay(DateTime d) => DateTime(d.year, d.month, d.day);

  static bool isSameDay(DateTime a, DateTime b) =>
      a.year == b.year && a.month == b.month && a.day == b.day;

  /// 截止日期非空且早于今天。
  static bool isOverdue(DateTime? dueDate, DateTime now) {
    if (dueDate == null) return false;
    return startOfDay(dueDate).isBefore(startOfDay(now));
  }

  /// 截止日期非空且等于今天。
  static bool isDueToday(DateTime? dueDate, DateTime now) {
    if (dueDate == null) return false;
    return isSameDay(dueDate, now);
  }

  static String formatShort(DateTime d) => '${d.month}月${d.day}日';

  static String formatFull(DateTime d) => '${d.year}年${d.month}月${d.day}日';

  static String formatTime(DateTime d) =>
      '${d.hour.toString().padLeft(2, '0')}:${d.minute.toString().padLeft(2, '0')}';

  /// 完成时间展示：`12月23日 09:30`。
  static String formatCompleted(DateTime d) =>
      '${formatShort(d)} ${formatTime(d)}';
}

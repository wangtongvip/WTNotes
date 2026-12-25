import 'package:material_ui/material_ui.dart';
import 'package:wtnotes/features/item_reminder/domain/item_reminder.dart';
import 'package:wtnotes/ui/theme/app_theme.dart';

/// 条目提醒标签。版式与截止日期徽标一致；过期的一次性提醒降级为灰并标注「已过」。
class ReminderTag extends StatelessWidget {
  const ReminderTag({super.key, required this.reminder});

  final ItemReminder reminder;

  @override
  Widget build(BuildContext context) {
    final palette = context.palette;
    final at = reminder.at;
    final passed =
        reminder.mode == ItemReminderMode.once &&
        at != null &&
        at.isBefore(DateTime.now());

    final foreground = passed ? palette.textFaint : palette.accent;
    final label = passed ? '${reminder.label} · 已过' : reminder.label;

    return Container(
      height: 22,
      padding: const EdgeInsets.symmetric(horizontal: 7),
      decoration: BoxDecoration(
        color: passed ? palette.surfaceMuted : palette.accentSoft,
        borderRadius: BorderRadius.circular(AppTokens.rXs),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Icon(Icons.notifications_none_rounded, size: 12, color: foreground),
          const SizedBox(width: 4),
          Text(
            label,
            style: TextStyle(
              fontSize: 11.5,
              fontWeight: FontWeight.w600,
              color: foreground,
            ),
          ),
        ],
      ),
    );
  }
}

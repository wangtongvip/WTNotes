import 'package:material_ui/material_ui.dart';
import 'package:wtnotes/core/app_date.dart';
import 'package:wtnotes/ui/theme/app_theme.dart';

/// 截止日期徽标：逾期为红、今天为琥珀、未来为中性灰。
class DueBadge extends StatelessWidget {
  const DueBadge({super.key, required this.dueDate, required this.completed});

  final DateTime dueDate;
  final bool completed;

  @override
  Widget build(BuildContext context) {
    final palette = context.palette;
    final now = DateTime.now();
    final overdue = !completed && AppDate.isOverdue(dueDate, now);
    final today = !completed && AppDate.isDueToday(dueDate, now);

    final Color foreground;
    final Color background;
    final String label;
    final IconData icon;
    if (overdue) {
      foreground = palette.overdue;
      background = palette.overdueSoft;
      label = '逾期 · ${AppDate.formatShort(dueDate)}';
      icon = Icons.error_outline_rounded;
    } else if (today) {
      foreground = palette.today;
      background = palette.todaySoft;
      label = '今天';
      icon = Icons.today_rounded;
    } else {
      foreground = palette.textMuted;
      background = palette.surfaceMuted;
      label = AppDate.formatShort(dueDate);
      icon = Icons.event_outlined;
    }

    return Container(
      height: 22,
      padding: const EdgeInsets.symmetric(horizontal: 7),
      decoration: BoxDecoration(
        color: background,
        borderRadius: BorderRadius.circular(AppTokens.rXs),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Icon(icon, size: 12, color: foreground),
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

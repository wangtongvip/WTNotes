import 'package:material_ui/material_ui.dart';
import 'package:wtnotes/features/todo/presentation/providers.dart';
import 'package:wtnotes/ui/theme/app_theme.dart';

/// 待办概览：三个统计块，给页面一个明确的视觉重心。
class OverviewStrip extends StatelessWidget {
  const OverviewStrip({super.key, required this.stats});

  final TodoStats stats;

  @override
  Widget build(BuildContext context) => Row(
    children: [
      Expanded(
        child: _StatTile(
          icon: Icons.inbox_rounded,
          label: '待办',
          value: stats.total,
        ),
      ),
      const SizedBox(width: AppTokens.s3),
      Expanded(
        child: _StatTile(
          icon: Icons.today_rounded,
          label: '今日到期',
          value: stats.dueToday,
          tone: _StatTone.warning,
        ),
      ),
      const SizedBox(width: AppTokens.s3),
      Expanded(
        child: _StatTile(
          icon: Icons.error_outline_rounded,
          label: '逾期',
          value: stats.overdue,
          tone: _StatTone.danger,
        ),
      ),
    ],
  );
}

enum _StatTone { neutral, warning, danger }

class _StatTile extends StatelessWidget {
  const _StatTile({
    required this.icon,
    required this.label,
    required this.value,
    this.tone = _StatTone.neutral,
  });

  final IconData icon;
  final String label;
  final int value;
  final _StatTone tone;

  @override
  Widget build(BuildContext context) {
    final palette = context.palette;

    final Color foreground;
    final Color background;
    switch (tone) {
      case _StatTone.warning:
        foreground = palette.today;
        background = palette.todaySoft;
      case _StatTone.danger:
        foreground = palette.overdue;
        background = palette.overdueSoft;
      case _StatTone.neutral:
        foreground = palette.accent;
        background = palette.accentSoft;
    }

    final emphasised = tone != _StatTone.neutral && value > 0;

    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 12),
      decoration: BoxDecoration(
        color: palette.surface,
        borderRadius: BorderRadius.circular(AppTokens.rMd),
        border: Border.all(
          color: emphasised
              ? foreground.withValues(alpha: 0.35)
              : palette.border,
        ),
        boxShadow: [
          BoxShadow(
            color: palette.shadow.withValues(alpha: 0.04),
            blurRadius: 10,
            offset: const Offset(0, 2),
          ),
        ],
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        mainAxisSize: MainAxisSize.min,
        children: [
          Row(
            children: [
              Container(
                width: 26,
                height: 26,
                decoration: BoxDecoration(
                  color: background,
                  borderRadius: BorderRadius.circular(AppTokens.rXs),
                ),
                child: Icon(icon, size: 14, color: foreground),
              ),
              const SizedBox(width: AppTokens.s2),
              Expanded(
                child: Text(
                  '$value',
                  style: context.metric,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                ),
              ),
            ],
          ),
          const SizedBox(height: 6),
          Text(
            label,
            style: context.caption.copyWith(fontSize: 12),
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
          ),
        ],
      ),
    );
  }
}

import 'package:material_ui/material_ui.dart';
import 'package:wtnotes/ui/theme/app_theme.dart';

/// 页面头部：眉标（日期）、大标题、副标题统计与右侧操作。
class SectionHeader extends StatelessWidget {
  const SectionHeader({
    super.key,
    required this.title,
    this.eyebrow,
    this.subtitle,
    this.action,
  });

  final String title;
  final String? eyebrow;
  final String? subtitle;
  final Widget? action;

  @override
  Widget build(BuildContext context) => Row(
    crossAxisAlignment: CrossAxisAlignment.end,
    children: [
      Expanded(
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            if (eyebrow != null) ...[
              Text(eyebrow!, style: context.eyebrow),
              const SizedBox(height: 6),
            ],
            Text(title, style: context.headline),
            if (subtitle != null && subtitle!.isNotEmpty) ...[
              const SizedBox(height: 6),
              Text(subtitle!, style: context.caption),
            ],
          ],
        ),
      ),
      if (action != null)
        Padding(
          padding: const EdgeInsets.only(left: AppTokens.s4, bottom: 2),
          child: action,
        ),
    ],
  );
}

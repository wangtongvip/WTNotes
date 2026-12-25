import 'dart:math' as math;

import 'package:material_ui/material_ui.dart';
import 'package:wtnotes/ui/theme/app_theme.dart';

/// 空状态占位：图标 + 标题 + 说明 + 可选操作按钮。
class EmptyState extends StatelessWidget {
  const EmptyState({
    super.key,
    required this.icon,
    required this.title,
    this.description,
    this.action,
  });

  final IconData icon;
  final String title;
  final String? description;
  final Widget? action;

  @override
  Widget build(BuildContext context) {
    final palette = context.palette;
    return LayoutBuilder(
      builder: (context, constraints) => SingleChildScrollView(
        padding: const EdgeInsets.all(AppTokens.s6),
        child: ConstrainedBox(
          constraints: BoxConstraints(
            minHeight: constraints.maxHeight.isFinite
                ? math.max(0, constraints.maxHeight - AppTokens.s6 * 2)
                : 0,
          ),
          child: Column(
            mainAxisAlignment: MainAxisAlignment.center,
            mainAxisSize: MainAxisSize.min,
            children: [
              Container(
                width: 56,
                height: 56,
                decoration: BoxDecoration(
                  color: palette.accentSoft,
                  borderRadius: BorderRadius.circular(AppTokens.rLg),
                ),
                child: Icon(icon, size: 24, color: palette.accent),
              ),
              const SizedBox(height: AppTokens.s5),
              Text(title, style: context.title),
              if (description != null) ...[
                const SizedBox(height: AppTokens.s2),
                ConstrainedBox(
                  constraints: const BoxConstraints(maxWidth: 320),
                  child: Text(
                    description!,
                    style: context.caption,
                    textAlign: TextAlign.center,
                  ),
                ),
              ],
              if (action != null) ...[
                const SizedBox(height: AppTokens.s5),
                action!,
              ],
            ],
          ),
        ),
      ),
    );
  }
}

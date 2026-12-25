import 'package:material_ui/material_ui.dart';
import 'package:wtnotes/features/category/domain/category.dart';
import 'package:wtnotes/ui/theme/app_theme.dart';

/// 分类标签：色点 + 名称。待办卡片与回收站卡片共用。
class CategoryTag extends StatelessWidget {
  const CategoryTag({super.key, required this.category});

  final Category category;

  @override
  Widget build(BuildContext context) {
    final palette = context.palette;
    return Container(
      height: 22,
      padding: const EdgeInsets.symmetric(horizontal: 7),
      decoration: BoxDecoration(
        color: palette.surfaceMuted,
        borderRadius: BorderRadius.circular(AppTokens.rXs),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Container(
            width: 6,
            height: 6,
            decoration: BoxDecoration(
              color: Color(category.color),
              shape: BoxShape.circle,
            ),
          ),
          const SizedBox(width: 5),
          Text(
            category.name,
            style: TextStyle(
              fontSize: 11.5,
              fontWeight: FontWeight.w500,
              color: palette.textMuted,
            ),
          ),
        ],
      ),
    );
  }
}

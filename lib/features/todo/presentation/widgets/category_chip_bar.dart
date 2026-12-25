import 'package:material_ui/material_ui.dart';
import 'package:wtnotes/features/category/domain/category.dart';
import 'package:wtnotes/features/todo/presentation/widgets/app_chip.dart';
import 'package:wtnotes/ui/theme/app_theme.dart';

/// 分类筛选条。再次点击已选分类即取消筛选。
class CategoryChipBar extends StatelessWidget {
  const CategoryChipBar({
    super.key,
    required this.categories,
    required this.selectedId,
    required this.onSelected,
  });

  final List<Category> categories;
  final String? selectedId;
  final ValueChanged<String?> onSelected;

  @override
  Widget build(BuildContext context) => SingleChildScrollView(
    scrollDirection: Axis.horizontal,
    child: Row(
      children: [
        AppChip(
          label: '全部',
          selected: selectedId == null,
          onTap: () => onSelected(null),
        ),
        for (final category in categories) ...[
          const SizedBox(width: AppTokens.s2),
          AppChip(
            label: category.name,
            dotColor: Color(category.color),
            selected: selectedId == category.id,
            onTap: () =>
                onSelected(selectedId == category.id ? null : category.id),
          ),
        ],
      ],
    ),
  );
}

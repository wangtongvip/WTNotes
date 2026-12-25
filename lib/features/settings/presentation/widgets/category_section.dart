import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';
import 'package:wtnotes/features/category/domain/category.dart';
import 'package:wtnotes/features/settings/presentation/settings_providers.dart';
import 'package:wtnotes/features/settings/presentation/widgets/category_deletion_dialog.dart';
import 'package:wtnotes/features/settings/presentation/widgets/category_editor_dialog.dart';
import 'package:wtnotes/features/settings/presentation/widgets/settings_card.dart';
import 'package:wtnotes/features/todo/presentation/providers.dart';
import 'package:wtnotes/ui/confirm_dialog.dart';
import 'package:wtnotes/ui/error_text.dart';
import 'package:wtnotes/ui/theme/app_theme.dart';
import 'package:wtnotes/ui/toast.dart';

/// 分类分组：列表与增删改。
class CategorySection extends ConsumerWidget {
  const CategorySection({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final categories =
        ref.watch(categoriesProvider).value ?? const <Category>[];

    return SettingsCard(
      title: '分类',
      description: '给事项打标签，列表里可按分类筛选；点击分类可改名与改色',
      children: [
        for (final category in categories)
          SettingsRow(
            leading: Container(
              width: 10,
              height: 10,
              decoration: BoxDecoration(
                color: Color(category.color),
                shape: BoxShape.circle,
              ),
            ),
            label: category.name,
            onTap: () => _edit(context, ref, category: category),
            trailing: IconButton(
              tooltip: '删除',
              icon: const Icon(Icons.delete_outline_rounded, size: 17),
              color: context.palette.textFaint,
              onPressed: () => _delete(context, ref, category),
            ),
          ),
        if (categories.isEmpty)
          const SettingsRow(label: '还没有分类', description: '添加后可在新建事项时选择'),
        Padding(
          padding: const EdgeInsets.symmetric(
            horizontal: AppTokens.s5,
            vertical: AppTokens.s3,
          ),
          child: Align(
            alignment: Alignment.centerLeft,
            child: FilledButton.tonalIcon(
              onPressed: () => _edit(context, ref),
              icon: const Icon(Icons.add_rounded, size: 18),
              label: const Text('添加分类'),
            ),
          ),
        ),
      ],
    );
  }

  Future<void> _edit(
    BuildContext context,
    WidgetRef ref, {
    Category? category,
  }) async {
    final draft = await showCategoryEditor(context, category: category);
    if (draft == null || !context.mounted) return;

    final actions = CategoryActions(ref);
    final result = category == null
        ? await actions.create(name: draft.name, color: draft.color)
        : await actions.update(
            category.copyWith(name: draft.name, color: draft.color),
          );
    if (!context.mounted) return;

    showToast(
      context,
      result.fold(
        onSuccess: (_) => category == null ? '已添加分类' : '已保存分类',
        onFailure: describeError,
      ),
    );
  }

  /// 删除分类。没有事项占用时只需一次确认；有占用时必须先决定每条事项的去向。
  Future<void> _delete(
    BuildContext context,
    WidgetRef ref,
    Category category,
  ) async {
    final actions = CategoryActions(ref);
    final occupied = await actions.occupied(category.id);
    if (!context.mounted) return;

    final items = occupied.fold(
      onSuccess: (value) => value,
      onFailure: (error) {
        showToast(context, describeError(error));
        return null;
      },
    );
    if (items == null) return;

    final Map<String, String?> assignments;
    if (items.isEmpty) {
      final confirmed = await showConfirmDialog(
        context,
        title: '删除分类「${category.name}」？',
        message: '该分类下没有事项。删除后无法恢复。',
        confirmLabel: '删除',
      );
      if (!confirmed || !context.mounted) return;
      assignments = const <String, String?>{};
    } else {
      final plan = await showCategoryDeletionDialog(
        context,
        category: category,
        occupied: items,
      );
      if (plan == null || !context.mounted) return;
      assignments = plan.assignments;
    }

    final result = await actions.removeWithReassignment(
      categoryId: category.id,
      assignments: assignments,
    );
    if (!context.mounted) return;
    showToast(
      context,
      result.fold(onSuccess: (_) => '已删除分类', onFailure: describeError),
    );
  }
}

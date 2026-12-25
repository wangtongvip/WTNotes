import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';
import 'package:wtnotes/features/category/domain/category.dart';
import 'package:wtnotes/features/todo/domain/todo_item.dart';
import 'package:wtnotes/features/todo/presentation/providers.dart';
import 'package:wtnotes/features/todo/presentation/widgets/app_search_field.dart';
import 'package:wtnotes/features/todo/presentation/widgets/category_chip_bar.dart';
import 'package:wtnotes/features/todo/presentation/widgets/empty_state.dart';
import 'package:wtnotes/features/todo/presentation/widgets/section_header.dart';
import 'package:wtnotes/features/todo/presentation/widgets/trash_card.dart';
import 'package:wtnotes/ui/confirm_dialog.dart';
import 'package:wtnotes/ui/theme/app_theme.dart';

/// 回收站页：按删除时间倒序，可恢复或彻底删除。筛选条件与另外两页互相独立。
class TrashListView extends ConsumerStatefulWidget {
  const TrashListView({super.key});

  @override
  ConsumerState<TrashListView> createState() => _TrashListViewState();
}

class _TrashListViewState extends ConsumerState<TrashListView> {
  /// 必须在 initState 中立即创建：dispose 里不能再惰性读取 provider。
  late final TextEditingController _searchController;

  @override
  void initState() {
    super.initState();
    _searchController = TextEditingController(
      text: ref.read(trashFilterProvider).keyword,
    );
  }

  @override
  void dispose() {
    _searchController.dispose();
    super.dispose();
  }

  void _clearFilter() {
    _searchController.clear();
    ref.read(trashFilterProvider.notifier).clear();
  }

  Future<void> _restore(TodoItem item) async {
    final result = await TodoActions(ref).restore(item.id);
    if (!mounted) return;
    result.fold(
      onSuccess: (_) => _snack('已恢复「${item.title}」'),
      onFailure: (error) => _snack('恢复失败：$error'),
    );
  }

  Future<void> _purge(TodoItem item) async {
    final confirmed = await showConfirmDialog(
      context,
      title: '彻底删除「${item.title}」？',
      message: '此操作不可撤销。',
      confirmLabel: '彻底删除',
    );
    if (!confirmed || !mounted) return;

    final result = await TodoActions(ref).purge(item.id);
    if (!mounted) return;
    result.fold(
      onSuccess: (_) => _snack('已彻底删除「${item.title}」'),
      onFailure: (error) => _snack('彻底删除失败：$error'),
    );
  }

  Future<void> _purgeAll(int total) async {
    final confirmed = await showConfirmDialog(
      context,
      title: '清空回收站？',
      message: '全部 $total 项将被永久删除，不可撤销。',
      confirmLabel: '全部删除',
    );
    if (!confirmed || !mounted) return;

    final result = await TodoActions(ref).purgeAll();
    if (!mounted) return;
    result.fold(
      onSuccess: (_) => _snack('已清空回收站'),
      onFailure: (error) => _snack('清空失败：$error'),
    );
  }

  void _snack(String message) {
    ScaffoldMessenger.of(context)
      ..clearSnackBars()
      ..showSnackBar(SnackBar(content: Text(message), width: 360));
  }

  @override
  Widget build(BuildContext context) {
    final categories =
        ref.watch(categoriesProvider).value ?? const <Category>[];
    final trash = ref.watch(trashTodosProvider);
    final filter = ref.watch(trashFilterProvider);
    final total = ref.watch(trashCountProvider).value ?? 0;
    final showToolbar = total > 0 || !filter.isEmpty;

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        SectionHeader(
          eyebrow: '回收站',
          title: '已删除',
          subtitle: trash.value != null ? '${trash.value!.length} 项' : '',
          action: total > 0
              ? OutlinedButton.icon(
                  onPressed: () => _purgeAll(total),
                  icon: const Icon(Icons.delete_sweep_outlined, size: 18),
                  label: const Text('清空'),
                )
              : null,
        ),
        const SizedBox(height: AppTokens.s4),
        if (showToolbar) ...[
          AppSearchField(
            controller: _searchController,
            hint: '搜索已删除',
            onChanged: ref.read(trashFilterProvider.notifier).setKeyword,
          ),
          const SizedBox(height: AppTokens.s3),
          CategoryChipBar(
            categories: categories,
            selectedId: filter.categoryId,
            onSelected: ref.read(trashFilterProvider.notifier).setCategory,
          ),
          const SizedBox(height: AppTokens.s4),
        ],
        Expanded(
          child: trash.when(
            loading: () => const Center(
              child: SizedBox(
                width: 22,
                height: 22,
                child: CircularProgressIndicator(strokeWidth: 2.5),
              ),
            ),
            error: (error, _) => EmptyState(
              icon: Icons.error_outline_rounded,
              title: '加载失败',
              description: '$error',
              action: OutlinedButton.icon(
                onPressed: () => ref.invalidate(trashTodosProvider),
                icon: const Icon(Icons.refresh_rounded, size: 18),
                label: const Text('重试'),
              ),
            ),
            data: (items) {
              if (items.isEmpty) {
                return filter.isEmpty
                    ? const EmptyState(
                        icon: Icons.delete_outline_rounded,
                        title: '回收站是空的',
                        description: '删除的事项会保留在这里，可随时恢复或彻底删除',
                      )
                    : EmptyState(
                        icon: Icons.search_off_rounded,
                        title: '没有匹配的事项',
                        description: '试试调整关键字或切换分类',
                        action: OutlinedButton(
                          onPressed: _clearFilter,
                          child: const Text('清除筛选'),
                        ),
                      );
              }
              final categoryMap = {for (final c in categories) c.id: c};
              return ListView.builder(
                padding: const EdgeInsets.only(bottom: AppTokens.s6),
                itemCount: items.length,
                itemBuilder: (context, index) {
                  final item = items[index];
                  return Padding(
                    padding: const EdgeInsets.only(bottom: AppTokens.s2),
                    child: TrashCard(
                      item: item,
                      category: categoryMap[item.categoryId],
                      onRestore: () => _restore(item),
                      onPurge: () => _purge(item),
                    ),
                  );
                },
              );
            },
          ),
        ),
      ],
    );
  }
}

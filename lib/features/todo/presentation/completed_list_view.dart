import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';
import 'package:wtnotes/features/category/domain/category.dart';
import 'package:wtnotes/features/todo/domain/todo_item.dart';
import 'package:wtnotes/features/todo/presentation/providers.dart';
import 'package:wtnotes/features/todo/presentation/widgets/app_search_field.dart';
import 'package:wtnotes/features/todo/presentation/widgets/category_chip_bar.dart';
import 'package:wtnotes/features/todo/presentation/widgets/empty_state.dart';
import 'package:wtnotes/features/todo/presentation/widgets/reorder_drag_handle.dart';
import 'package:wtnotes/features/todo/presentation/widgets/section_header.dart';
import 'package:wtnotes/features/todo/presentation/widgets/todo_card.dart';
import 'package:wtnotes/ui/confirm_dialog.dart';
import 'package:wtnotes/ui/theme/app_theme.dart';

/// 已完成页：支持手动拖拽排序（默认按完成时间倒序），勾选可撤销完成。
/// 筛选条件与待办页互相独立。
class CompletedListView extends ConsumerStatefulWidget {
  const CompletedListView({super.key, required this.onEdit});

  final ValueChanged<TodoItem> onEdit;

  @override
  ConsumerState<CompletedListView> createState() => _CompletedListViewState();
}

class _CompletedListViewState extends ConsumerState<CompletedListView> {
  /// 必须在 initState 中立即创建：dispose 里不能再惰性读取 provider。
  late final TextEditingController _searchController;

  @override
  void initState() {
    super.initState();
    _searchController = TextEditingController(
      text: ref.read(completedFilterProvider).keyword,
    );
  }

  @override
  void dispose() {
    _searchController.dispose();
    super.dispose();
  }

  void _clearFilter() {
    _searchController.clear();
    ref.read(completedFilterProvider.notifier).clear();
  }

  Future<void> _reopen(TodoItem item) async {
    final confirmed = await showConfirmDialog(
      context,
      title: '撤销完成？',
      message: '「${item.title}」将回到待办列表原位置。',
      confirmLabel: '撤销完成',
    );
    if (!confirmed || !mounted) return;

    final result = await TodoActions(ref).reopen(item.id);
    if (!mounted) return;
    result.fold(
      onSuccess: (_) => _snack('已撤销完成'),
      onFailure: (error) => _snack('操作失败：$error'),
    );
  }

  Future<void> _delete(TodoItem item) async {
    final confirmed = await showConfirmDialog(
      context,
      title: '删除「${item.title}」？',
      message: '事项会移入回收站，可随时恢复。',
      confirmLabel: '移入回收站',
    );
    if (!confirmed || !mounted) return;

    final result = await TodoActions(ref).softDelete(item.id);
    if (!mounted) return;
    result.fold(
      onSuccess: (_) => _snack('已删除「${item.title}」'),
      onFailure: (error) => _snack('删除失败：$error'),
    );
  }

  Future<void> _clearAll(int total) async {
    final confirmed = await showConfirmDialog(
      context,
      title: '清空已完成？',
      message: '全部 $total 项将移入回收站，可随时恢复。',
      confirmLabel: '移入回收站',
    );
    if (!confirmed || !mounted) return;

    final result = await TodoActions(ref).clearCompleted();
    if (!mounted) return;
    result.fold(
      onSuccess: (_) => _snack('已清空已完成事项'),
      onFailure: (error) => _snack('清空失败：$error'),
    );
  }

  void _snack(String message) {
    ScaffoldMessenger.of(context)
      ..clearSnackBars()
      ..showSnackBar(SnackBar(content: Text(message), width: 360));
  }

  Future<void> _reorder(
    List<TodoItem> items,
    int oldIndex,
    int newIndex,
  ) async {
    final result = await TodoActions(ref)
        .moveCompleted(id: items[oldIndex].id, newIndex: newIndex);
    if (!mounted) return;
    result.fold(onSuccess: (_) {}, onFailure: (error) => _snack('移动失败：$error'));
  }

  @override
  Widget build(BuildContext context) {
    final categories =
        ref.watch(categoriesProvider).value ?? const <Category>[];
    final completed = ref.watch(completedTodosProvider);
    final filter = ref.watch(completedFilterProvider);
    final total = ref.watch(completedCountProvider).value ?? 0;
    final showToolbar = total > 0 || !filter.isEmpty;

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        SectionHeader(
          eyebrow: '归档',
          title: '已完成',
          subtitle: completed.value != null
              ? '${completed.value!.length} 项'
              : '',
          action: total > 0
              ? OutlinedButton.icon(
                  onPressed: () => _clearAll(total),
                  icon: const Icon(Icons.delete_sweep_outlined, size: 18),
                  label: const Text('清空'),
                )
              : null,
        ),
        const SizedBox(height: AppTokens.s4),
        if (showToolbar) ...[
          AppSearchField(
            controller: _searchController,
            hint: '搜索已完成',
            onChanged: ref.read(completedFilterProvider.notifier).setKeyword,
          ),
          const SizedBox(height: AppTokens.s3),
          CategoryChipBar(
            categories: categories,
            selectedId: filter.categoryId,
            onSelected: ref.read(completedFilterProvider.notifier).setCategory,
          ),
          const SizedBox(height: AppTokens.s4),
        ],
        Expanded(
          child: completed.when(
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
                onPressed: () => ref.invalidate(completedTodosProvider),
                icon: const Icon(Icons.refresh_rounded, size: 18),
                label: const Text('重试'),
              ),
            ),
            data: (items) {
              if (items.isEmpty) {
                return filter.isEmpty
                    ? const EmptyState(
                        icon: Icons.check_circle_outline_rounded,
                        title: '还没有完成的事项',
                        description: '在待办页勾选事项后，会自动归档到这里',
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
              if (!filter.isEmpty) {
                return ListView.builder(
                  padding: const EdgeInsets.only(bottom: AppTokens.s6),
                  itemCount: items.length,
                  itemBuilder: (context, index) {
                    final item = items[index];
                    return Padding(
                      padding: const EdgeInsets.only(bottom: AppTokens.s2),
                      child: TodoCard(
                        item: item,
                        category: categoryMap[item.categoryId],
                        onToggle: () => _reopen(item),
                        onDelete: () => _delete(item),
                        onEdit: () => widget.onEdit(item),
                      ),
                    );
                  },
                );
              }
              return ReorderableListView.builder(
                buildDefaultDragHandles: false,
                proxyDecorator: reorderProxyDecorator,
                padding: const EdgeInsets.only(bottom: AppTokens.s6),
                itemCount: items.length,
                onReorderItem: (oldIndex, newIndex) =>
                    _reorder(items, oldIndex, newIndex),
                itemBuilder: (context, index) {
                  final item = items[index];
                  return Padding(
                    key: ValueKey(item.id),
                    padding: const EdgeInsets.only(bottom: AppTokens.s2),
                    child: TodoCard(
                      item: item,
                      category: categoryMap[item.categoryId],
                      onToggle: () => _reopen(item),
                      onDelete: () => _delete(item),
                      onEdit: () => widget.onEdit(item),
                      dragHandle: ReorderDragHandle(index: index),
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

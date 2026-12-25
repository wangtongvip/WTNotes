import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';
import 'package:wtnotes/features/category/domain/category.dart';
import 'package:wtnotes/features/item_reminder/domain/item_reminder.dart';
import 'package:wtnotes/features/item_reminder/presentation/item_reminder_providers.dart';
import 'package:wtnotes/features/todo/domain/todo_item.dart';
import 'package:wtnotes/features/todo/presentation/providers.dart';
import 'package:wtnotes/features/todo/presentation/widgets/app_search_field.dart';
import 'package:wtnotes/features/todo/presentation/widgets/category_chip_bar.dart';
import 'package:wtnotes/features/todo/presentation/widgets/empty_state.dart';
import 'package:wtnotes/features/todo/presentation/widgets/overview_strip.dart';
import 'package:wtnotes/features/todo/presentation/widgets/section_header.dart';
import 'package:wtnotes/features/todo/presentation/widgets/todo_card.dart';
import 'package:wtnotes/ui/confirm_dialog.dart';
import 'package:wtnotes/ui/layout.dart';
import 'package:wtnotes/ui/theme/app_theme.dart';

const _weekdays = ['一', '二', '三', '四', '五', '六', '日'];

String todayLabel() {
  final now = DateTime.now();
  return '今天 · ${now.month}月${now.day}日 · 周${_weekdays[now.weekday - 1]}';
}

/// 高度低于该值时隐藏概览条，把空间让给列表。
const double _overviewMinHeight = 640;

/// 待办页：概览、搜索、分类筛选、拖拽排序。
class TodoListView extends ConsumerStatefulWidget {
  const TodoListView({super.key, required this.onCreate, required this.onEdit});

  final VoidCallback onCreate;
  final ValueChanged<TodoItem> onEdit;

  @override
  ConsumerState<TodoListView> createState() => _TodoListViewState();
}

class _TodoListViewState extends ConsumerState<TodoListView> {
  /// 必须在 initState 中立即创建：dispose 里不能再惰性读取 provider。
  late final TextEditingController _searchController;

  @override
  void initState() {
    super.initState();
    _searchController = TextEditingController(
      text: ref.read(todoFilterProvider).keyword,
    );
  }

  @override
  void dispose() {
    _searchController.dispose();
    super.dispose();
  }

  void _clearFilter() {
    _searchController.clear();
    ref.read(todoFilterProvider.notifier).clear();
  }

  void _snack(String message) {
    ScaffoldMessenger.of(context)
      ..clearSnackBars()
      ..showSnackBar(SnackBar(content: Text(message), width: 360));
  }

  Future<void> _toggle(TodoItem item) async {
    final actions = TodoActions(ref);
    if (item.isCompleted) {
      final confirmed = await showConfirmDialog(
        context,
        title: '撤销完成？',
        message: '「${item.title}」将回到待办列表原位置。',
        confirmLabel: '撤销完成',
      );
      if (!confirmed || !mounted) return;

      final result = await actions.reopen(item.id);
      if (!mounted) return;
      result.fold(
        onSuccess: (_) => _snack('已撤销完成'),
        onFailure: (error) => _snack('操作失败：$error'),
      );
      return;
    }

    final confirmed = await showConfirmDialog(
      context,
      title: '标记为已完成？',
      message: '「${item.title}」将移入已完成列表。',
      confirmLabel: '标记完成',
    );
    if (!confirmed || !mounted) return;

    final result = await actions.complete(item.id);
    if (!mounted) return;
    result.fold(
      onSuccess: (_) => _snack('已标记完成'),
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

  Future<void> _reorder(
    List<TodoItem> items,
    int oldIndex,
    int newIndex,
  ) async {
    final result = await TodoActions(ref)
        .moveActive(id: items[oldIndex].id, newIndex: newIndex);
    if (!mounted) return;
    result.fold(onSuccess: (_) {}, onFailure: (error) => _snack('移动失败：$error'));
  }

  @override
  Widget build(BuildContext context) {
    final filter = ref.watch(todoFilterProvider);
    final categories =
        ref.watch(categoriesProvider).value ?? const <Category>[];
    final todos = ref.watch(activeTodosProvider);
    final reminders =
        ref.watch(itemRemindersProvider).value ??
        const <String, ItemReminder>{};
    final stats = ref.watch(activeStatsProvider).value;
    final compact = AppLayout.isCompact(MediaQuery.sizeOf(context).width);
    final showToolbar = stats == null || stats.total > 0 || !filter.isEmpty;

    return LayoutBuilder(
      builder: (context, constraints) => Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          SectionHeader(
            eyebrow: todayLabel(),
            title: '待办',
            subtitle: _subtitle(todos.value, filter),
            action: compact
                ? null
                : FilledButton.icon(
                    onPressed: widget.onCreate,
                    icon: const Icon(Icons.add_rounded, size: 18),
                    label: const Text('新建'),
                  ),
          ),
          if (showToolbar) ...[
            if (stats != null &&
                constraints.maxHeight >= _overviewMinHeight) ...[
              const SizedBox(height: AppTokens.s5),
              OverviewStrip(stats: stats),
            ],
            const SizedBox(height: AppTokens.s4),
            AppSearchField(
              controller: _searchController,
              onChanged: ref.read(todoFilterProvider.notifier).setKeyword,
            ),
            const SizedBox(height: AppTokens.s3),
            CategoryChipBar(
              categories: categories,
              selectedId: filter.categoryId,
              onSelected: ref.read(todoFilterProvider.notifier).setCategory,
            ),
          ],
          const SizedBox(height: AppTokens.s4),
          Expanded(
            child: todos.when(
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
                  onPressed: () => ref.invalidate(activeTodosProvider),
                  icon: const Icon(Icons.refresh_rounded, size: 18),
                  label: const Text('重试'),
                ),
              ),
              data: (items) =>
                  _list(context, items, filter, categories, reminders, compact),
            ),
          ),
        ],
      ),
    );
  }

  Widget _list(
    BuildContext context,
    List<TodoItem> items,
    TodoFilter filter,
    List<Category> categories,
    Map<String, ItemReminder> reminders,
    bool compact,
  ) {
    final bottomPadding = compact ? 96.0 : AppTokens.s6;

    if (items.isEmpty) {
      return filter.isEmpty
          ? EmptyState(
              icon: Icons.inbox_outlined,
              title: '还没有待办',
              description: compact
                  ? '点击右下角按钮添加第一条事项'
                  : '点击右上角「新建」或按 ⌘N 添加第一条事项',
              action: compact
                  ? null
                  : FilledButton.icon(
                      onPressed: widget.onCreate,
                      icon: const Icon(Icons.add_rounded, size: 18),
                      label: const Text('新建事项'),
                    ),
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
        padding: EdgeInsets.only(bottom: bottomPadding),
        itemCount: items.length,
        itemBuilder: (context, index) {
          final item = items[index];
          return Padding(
            padding: const EdgeInsets.only(bottom: AppTokens.s2),
            child: TodoCard(
              item: item,
              category: categoryMap[item.categoryId],
              reminder: reminders[item.id],
              onToggle: () => _toggle(item),
              onDelete: () => _delete(item),
              onEdit: () => widget.onEdit(item),
            ),
          );
        },
      );
    }

    return ReorderableListView.builder(
      buildDefaultDragHandles: false,
      padding: EdgeInsets.only(bottom: bottomPadding),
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
            reminder: reminders[item.id],
            onToggle: () => _toggle(item),
            onDelete: () => _delete(item),
            onEdit: () => widget.onEdit(item),
            dragHandle: ReorderableDragStartListener(
              index: index,
              child: Padding(
                padding: const EdgeInsets.only(left: 2, top: 6),
                child: Icon(
                  Icons.drag_indicator_rounded,
                  size: 18,
                  color: context.palette.textFaint,
                ),
              ),
            ),
          ),
        );
      },
    );
  }

  String _subtitle(List<TodoItem>? items, TodoFilter filter) {
    if (items == null) return '';
    if (!filter.isEmpty) return '筛选出 ${items.length} 项';
    if (items.isEmpty) return '暂无事项';
    return '${items.length} 项';
  }
}

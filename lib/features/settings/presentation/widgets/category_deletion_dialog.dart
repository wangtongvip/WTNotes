import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';
import 'package:wtnotes/features/category/domain/category.dart';
import 'package:wtnotes/features/settings/presentation/settings_providers.dart';
import 'package:wtnotes/features/settings/presentation/widgets/category_editor_dialog.dart';
import 'package:wtnotes/features/todo/domain/todo_item.dart';
import 'package:wtnotes/features/todo/presentation/providers.dart';
import 'package:wtnotes/ui/blurred_dialog.dart';
import 'package:wtnotes/ui/error_text.dart';
import 'package:wtnotes/ui/theme/app_theme.dart';
import 'package:wtnotes/ui/toast.dart';

/// 分类删除方案：每条占用事项改派到哪里。
class CategoryDeletionPlan {
  const CategoryDeletionPlan(this.assignments);

  /// 键为事项 id，值为目标分类 id；`null` 表示改为无分类。
  final Map<String, String?> assignments;
}

/// 打开分类删除对话框，列出全部占用条目并让用户决定它们的去向。
///
/// 用户取消时返回 `null`，调用方必须放弃删除。
Future<CategoryDeletionPlan?> showCategoryDeletionDialog(
  BuildContext context, {
  required Category category,
  required List<TodoItem> occupied,
}) => showBlurredDialog<CategoryDeletionPlan>(
  context: context,
  builder: (_) =>
      _CategoryDeletionDialog(category: category, occupied: occupied),
);

enum _Mode { unified, perItem }

/// 「无分类」与「新建分类」在 `DropdownButton<String>` 里不能与真实 id 混淆，
/// 用两个哨兵值占位。
const String _noneValue = '__none__';
const String _newValue = '__new__';

class _CategoryDeletionDialog extends ConsumerStatefulWidget {
  const _CategoryDeletionDialog({
    required this.category,
    required this.occupied,
  });

  final Category category;
  final List<TodoItem> occupied;

  @override
  ConsumerState<_CategoryDeletionDialog> createState() =>
      _CategoryDeletionDialogState();
}

class _CategoryDeletionDialogState
    extends ConsumerState<_CategoryDeletionDialog> {
  _Mode _mode = _Mode.unified;
  String _unifiedTarget = _noneValue;
  late final Map<String, String> _perItem = {
    for (final item in widget.occupied) item.id: _noneValue,
  };

  /// 本次对话框里新建的分类。provider 刷新有延迟，
  /// 先本地记住才能立刻把新分类选进下拉。
  final List<Category> _created = [];

  /// 可选目标分类：排除待删除的分类，并按 id 去重。
  List<Category> _targets() {
    final fromProvider =
        ref.watch(categoriesProvider).value ?? const <Category>[];
    final byId = <String, Category>{};
    for (final category in fromProvider) {
      if (category.id == widget.category.id || category.isDeleted) continue;
      byId[category.id] = category;
    }
    for (final category in _created) {
      if (category.id == widget.category.id) continue;
      byId[category.id] = category;
    }
    return byId.values.toList();
  }

  /// 选中值必须能在 items 里找到，否则 `DropdownButton` 会断言失败。
  String _resolve(String value, List<Category> targets) =>
      value == _noneValue || targets.any((c) => c.id == value)
      ? value
      : _noneValue;

  String _label(String value, List<Category> targets) {
    if (value == _noneValue) return '无分类';
    for (final category in targets) {
      if (category.id == value) return category.name;
    }
    return '无分类';
  }

  Future<void> _createCategory({String? itemId}) async {
    final draft = await showCategoryEditor(context);
    if (draft == null || !mounted) return;

    final result = await CategoryActions(ref)
        .create(name: draft.name, color: draft.color);
    if (!mounted) return;

    result.fold(
      onSuccess: (created) => setState(() {
        _created.add(created);
        if (itemId == null) {
          _unifiedTarget = created.id;
        } else {
          _perItem[itemId] = created.id;
        }
      }),
      onFailure: (error) => showToast(context, describeError(error)),
    );
  }

  CategoryDeletionPlan _plan(List<Category> targets) {
    final assignments = <String, String?>{};
    if (_mode == _Mode.unified) {
      final value = _resolve(_unifiedTarget, targets);
      final target = value == _noneValue ? null : value;
      for (final item in widget.occupied) {
        assignments[item.id] = target;
      }
    } else {
      for (final item in widget.occupied) {
        final value = _resolve(_perItem[item.id] ?? _noneValue, targets);
        assignments[item.id] = value == _noneValue ? null : value;
      }
    }
    return CategoryDeletionPlan(assignments);
  }

  Widget _dropdown({
    required String value,
    required List<Category> targets,
    required ValueChanged<String> onChanged,
    String? itemId,
  }) {
    return DropdownButton<String>(
      value: value,
      isExpanded: true,
      isDense: true,
      underline: const SizedBox.shrink(),
      borderRadius: BorderRadius.circular(AppTokens.rSm),
      items: [
        const DropdownMenuItem<String>(value: _noneValue, child: Text('无分类')),
        for (final category in targets)
          DropdownMenuItem<String>(
            value: category.id,
            child: Text(category.name),
          ),
        const DropdownMenuItem<String>(
          value: _newValue,
          child: Text('＋ 新建分类…'),
        ),
      ],
      onChanged: (next) {
        if (next == null) return;
        // 先不写入状态：用户取消新建时按钮自动回到原来的选择。
        if (next == _newValue) {
          _createCategory(itemId: itemId);
          return;
        }
        onChanged(next);
      },
    );
  }

  @override
  Widget build(BuildContext context) {
    final palette = context.palette;
    final targets = _targets();
    final total = widget.occupied.length;
    final unifiedTarget = _resolve(_unifiedTarget, targets);

    return Dialog(
      insetPadding: const EdgeInsets.all(AppTokens.s4),
      child: ConstrainedBox(
        constraints: const BoxConstraints(maxWidth: 520),
        child: Padding(
          padding: const EdgeInsets.all(AppTokens.s6),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Text(
                '删除分类「${widget.category.name}」？',
                style: context.headline.copyWith(fontSize: 20),
              ),
              const SizedBox(height: AppTokens.s3),
              Text('有 $total 项事项正在使用这个分类，请选择如何处理', style: context.body),
              const SizedBox(height: AppTokens.s5),
              SegmentedButton<_Mode>(
                showSelectedIcon: false,
                segments: const [
                  ButtonSegment<_Mode>(
                    value: _Mode.unified,
                    label: Text('统一替换'),
                  ),
                  ButtonSegment<_Mode>(
                    value: _Mode.perItem,
                    label: Text('逐条指定'),
                  ),
                ],
                selected: {_mode},
                onSelectionChanged: (values) =>
                    setState(() => _mode = values.first),
              ),
              const SizedBox(height: AppTokens.s4),
              if (_mode == _Mode.unified) ...[
                _dropdown(
                  value: unifiedTarget,
                  targets: targets,
                  onChanged: (value) => setState(() => _unifiedTarget = value),
                ),
                const SizedBox(height: AppTokens.s3),
                Text(
                  '全部 $total 项将改为「${_label(unifiedTarget, targets)}」',
                  style: context.caption,
                ),
              ] else
                Text('逐条为每一项选择新的分类', style: context.caption),
              const SizedBox(height: AppTokens.s3),
              ConstrainedBox(
                constraints: const BoxConstraints(maxHeight: 240),
                child: ListView(
                  shrinkWrap: true,
                  children: [
                    for (final item in widget.occupied)
                      _OccupiedRow(
                        item: item,
                        trailing: _mode == _Mode.perItem
                            ? SizedBox(
                                width: 168,
                                child: _dropdown(
                                  value: _resolve(
                                    _perItem[item.id] ?? _noneValue,
                                    targets,
                                  ),
                                  targets: targets,
                                  itemId: item.id,
                                  onChanged: (value) =>
                                      setState(() => _perItem[item.id] = value),
                                ),
                              )
                            : null,
                      ),
                  ],
                ),
              ),
              const SizedBox(height: AppTokens.s6),
              Row(
                mainAxisAlignment: MainAxisAlignment.end,
                children: [
                  TextButton(
                    onPressed: () => Navigator.of(context).pop(),
                    child: const Text('取消'),
                  ),
                  const SizedBox(width: AppTokens.s2),
                  FilledButton(
                    style: FilledButton.styleFrom(
                      backgroundColor: palette.overdue,
                      foregroundColor: palette.onOverdue,
                    ),
                    onPressed: () => Navigator.of(context).pop(_plan(targets)),
                    child: const Text('删除分类'),
                  ),
                ],
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _OccupiedRow extends StatelessWidget {
  const _OccupiedRow({required this.item, this.trailing});

  final TodoItem item;
  final Widget? trailing;

  static String _status(TodoItem item) {
    if (item.isDeleted) return '回收站';
    if (item.isCompleted) return '已完成';
    return '待办';
  }

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: AppTokens.s2),
      child: Row(
        children: [
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  item.title,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: context.body,
                ),
                const SizedBox(height: 2),
                Text(_status(item), style: context.caption),
              ],
            ),
          ),
          if (trailing != null) ...[
            const SizedBox(width: AppTokens.s3),
            trailing!,
          ],
        ],
      ),
    );
  }
}

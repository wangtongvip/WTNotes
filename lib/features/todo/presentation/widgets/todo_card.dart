import 'package:material_ui/material_ui.dart';
import 'package:wtnotes/core/app_date.dart';
import 'package:wtnotes/features/category/domain/category.dart';
import 'package:wtnotes/features/item_reminder/domain/item_reminder.dart';
import 'package:wtnotes/features/item_reminder/presentation/widgets/reminder_tag.dart';
import 'package:wtnotes/features/todo/domain/todo_item.dart';
import 'package:wtnotes/features/todo/presentation/widgets/category_tag.dart';
import 'package:wtnotes/features/todo/presentation/widgets/due_badge.dart';
import 'package:wtnotes/ui/motion.dart';
import 'package:wtnotes/ui/theme/app_theme.dart';

/// 列表条目卡片。整行点击进入编辑；删除按钮常驻（触屏无 hover 也能操作）。
class TodoCard extends StatefulWidget {
  const TodoCard({
    super.key,
    required this.item,
    required this.category,
    required this.onToggle,
    required this.onDelete,
    required this.onEdit,
    this.dragHandle,
    this.reminder,
  });

  final TodoItem item;
  final Category? category;
  final VoidCallback onToggle;
  final VoidCallback onDelete;
  final VoidCallback onEdit;
  final Widget? dragHandle;

  /// 该事项的提醒；null 表示未设置。卡片保持纯展示，不自己读 provider。
  final ItemReminder? reminder;

  @override
  State<TodoCard> createState() => _TodoCardState();
}

class _TodoCardState extends State<TodoCard> {
  bool _hovered = false;

  @override
  Widget build(BuildContext context) {
    final palette = context.palette;
    final item = widget.item;
    final overdue =
        !item.isCompleted && AppDate.isOverdue(item.dueDate, DateTime.now());

    return MouseRegion(
      onEnter: (_) => setState(() => _hovered = true),
      onExit: (_) => setState(() => _hovered = false),
      child: AnimatedContainer(
        duration: kMotionDuration,
        curve: kSpring,
        decoration: BoxDecoration(
          color: palette.surface,
          borderRadius: BorderRadius.circular(AppTokens.rMd),
          border: Border.all(
            color: _hovered ? palette.borderStrong : palette.border,
          ),
          boxShadow: [
            BoxShadow(
              color: palette.shadow.withValues(alpha: _hovered ? 0.10 : 0.04),
              blurRadius: _hovered ? 22 : 10,
              offset: Offset(0, _hovered ? 6 : 2),
            ),
          ],
        ),
        child: ClipRRect(
          borderRadius: BorderRadius.circular(AppTokens.rMd - 1),
          child: Stack(
            children: [
              Material(
                color: Colors.transparent,
                child: InkWell(
                  onTap: widget.onEdit,
                  child: Padding(
                    padding: const EdgeInsets.fromLTRB(
                      AppTokens.s4,
                      14,
                      AppTokens.s3,
                      14,
                    ),
                    child: Row(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        _CheckCircle(
                          checked: item.isCompleted,
                          onTap: widget.onToggle,
                        ),
                        const SizedBox(width: AppTokens.s3),
                        Expanded(child: _body(context)),
                        const SizedBox(width: AppTokens.s1),
                        IconButton(
                          tooltip: '删除',
                          icon: const Icon(
                            Icons.delete_outline_rounded,
                            size: 17,
                          ),
                          color: _hovered ? palette.overdue : palette.textFaint,
                          onPressed: widget.onDelete,
                        ),
                        if (widget.dragHandle != null) widget.dragHandle!,
                      ],
                    ),
                  ),
                ),
              ),
              if (overdue)
                Positioned(
                  left: 0,
                  top: 0,
                  bottom: 0,
                  child: Container(width: 3, color: palette.overdue),
                ),
            ],
          ),
        ),
      ),
    );
  }

  Widget _body(BuildContext context) {
    final palette = context.palette;
    final item = widget.item;
    final category = widget.category;
    final completedAt = item.completedAt;
    final reminder = widget.reminder;
    final hasMeta =
        category != null ||
        item.dueDate != null ||
        completedAt != null ||
        reminder != null;
    final note = item.note;

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(
          item.title,
          maxLines: 2,
          overflow: TextOverflow.ellipsis,
          style: context.title.copyWith(
            color: item.isCompleted ? palette.textMuted : palette.text,
            decoration: item.isCompleted ? TextDecoration.lineThrough : null,
            decorationColor: palette.textFaint,
          ),
        ),
        if (hasMeta) ...[
          const SizedBox(height: AppTokens.s2),
          Wrap(
            spacing: 6,
            runSpacing: 6,
            crossAxisAlignment: WrapCrossAlignment.center,
            children: [
              if (category != null) CategoryTag(category: category),
              if (item.dueDate != null)
                DueBadge(dueDate: item.dueDate!, completed: item.isCompleted),
              if (completedAt != null) _CompletedTag(completedAt: completedAt),
              if (reminder != null) ReminderTag(reminder: reminder),
            ],
          ),
        ],
        if (note != null && note.isNotEmpty) ...[
          const SizedBox(height: AppTokens.s2),
          Text(
            note,
            maxLines: 2,
            overflow: TextOverflow.ellipsis,
            style: context.caption.copyWith(fontSize: 13),
          ),
        ],
      ],
    );
  }
}

class _CompletedTag extends StatelessWidget {
  const _CompletedTag({required this.completedAt});

  final DateTime completedAt;

  @override
  Widget build(BuildContext context) {
    final palette = context.palette;
    return Container(
      height: 22,
      padding: const EdgeInsets.symmetric(horizontal: 7),
      decoration: BoxDecoration(
        color: palette.successSoft,
        borderRadius: BorderRadius.circular(AppTokens.rXs),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Icon(Icons.check_rounded, size: 12, color: palette.success),
          const SizedBox(width: 4),
          Text(
            '完成于 ${AppDate.formatCompleted(completedAt)}',
            style: TextStyle(
              fontSize: 11.5,
              fontWeight: FontWeight.w500,
              color: palette.success,
            ),
          ),
        ],
      ),
    );
  }
}

class _CheckCircle extends StatefulWidget {
  const _CheckCircle({required this.checked, required this.onTap});

  final bool checked;
  final VoidCallback onTap;

  @override
  State<_CheckCircle> createState() => _CheckCircleState();
}

class _CheckCircleState extends State<_CheckCircle> {
  bool _hovered = false;

  @override
  Widget build(BuildContext context) {
    final palette = context.palette;
    final checked = widget.checked;

    return Padding(
      padding: const EdgeInsets.only(top: 1),
      child: MouseRegion(
        cursor: SystemMouseCursors.click,
        onEnter: (_) => setState(() => _hovered = true),
        onExit: (_) => setState(() => _hovered = false),
        child: InkResponse(
          onTap: widget.onTap,
          radius: 18,
          child: AnimatedContainer(
            duration: kMotionDuration,
            curve: kSpring,
            width: 22,
            height: 22,
            decoration: BoxDecoration(
              shape: BoxShape.circle,
              color: checked
                  ? palette.accent
                  : fadeColor(palette.accentSoft, visible: _hovered),
              border: Border.all(
                color: checked || _hovered ? palette.accent : palette.textFaint,
                width: 1.8,
              ),
            ),
            child: checked
                ? Icon(Icons.check_rounded, size: 14, color: palette.onAccent)
                : null,
          ),
        ),
      ),
    );
  }
}

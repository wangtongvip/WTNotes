import 'package:material_ui/material_ui.dart';
import 'package:wtnotes/core/app_date.dart';
import 'package:wtnotes/features/category/domain/category.dart';
import 'package:wtnotes/features/todo/domain/todo_item.dart';
import 'package:wtnotes/features/todo/presentation/widgets/category_tag.dart';
import 'package:wtnotes/ui/motion.dart';
import 'package:wtnotes/ui/theme/app_theme.dart';

/// 回收站条目卡片。
///
/// 只读展示：不可勾选、不可拖拽、整行不可点击进入编辑，只提供恢复与彻底删除。
class TrashCard extends StatefulWidget {
  const TrashCard({
    super.key,
    required this.item,
    required this.category,
    required this.onRestore,
    required this.onPurge,
  });

  final TodoItem item;
  final Category? category;
  final VoidCallback onRestore;
  final VoidCallback onPurge;

  @override
  State<TrashCard> createState() => _TrashCardState();
}

class _TrashCardState extends State<TrashCard> {
  bool _hovered = false;

  @override
  Widget build(BuildContext context) {
    final palette = context.palette;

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
              Expanded(child: _body(context)),
              const SizedBox(width: AppTokens.s1),
              IconButton(
                tooltip: '恢复',
                icon: const Icon(Icons.restore_rounded, size: 17),
                color: _hovered ? palette.accent : palette.textFaint,
                onPressed: widget.onRestore,
              ),
              IconButton(
                tooltip: '彻底删除',
                icon: const Icon(Icons.delete_forever_outlined, size: 17),
                color: _hovered ? palette.overdue : palette.textFaint,
                onPressed: widget.onPurge,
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
    final deletedAt = item.deletedAt;
    final note = item.note;

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(
          item.title,
          maxLines: 2,
          overflow: TextOverflow.ellipsis,
          style: context.title.copyWith(
            color: palette.textMuted,
            decoration: TextDecoration.lineThrough,
            decorationColor: palette.textFaint,
          ),
        ),
        const SizedBox(height: AppTokens.s2),
        Wrap(
          spacing: 6,
          runSpacing: 6,
          crossAxisAlignment: WrapCrossAlignment.center,
          children: [
            if (category != null) CategoryTag(category: category),
            if (deletedAt != null) _DeletedTag(deletedAt: deletedAt),
          ],
        ),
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

class _DeletedTag extends StatelessWidget {
  const _DeletedTag({required this.deletedAt});

  final DateTime deletedAt;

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
          Icon(Icons.schedule_rounded, size: 12, color: palette.textFaint),
          const SizedBox(width: 4),
          Text(
            '删除于 ${AppDate.formatCompleted(deletedAt)}',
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

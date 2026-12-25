import 'package:material_ui/material_ui.dart';
import 'package:wtnotes/features/category/domain/category.dart';
import 'package:wtnotes/ui/blurred_dialog.dart';
import 'package:wtnotes/ui/motion.dart';
import 'package:wtnotes/ui/theme/app_theme.dart';

/// 分类编辑结果。
class CategoryDraft {
  const CategoryDraft({required this.name, required this.color});

  final String name;
  final int color;
}

/// 可选颜色。前三个与预设分类一致。
const List<int> kCategorySwatches = [
  0xFF4A90D9,
  0xFF7ED321,
  0xFFF5A623,
  0xFFE5484D,
  0xFF8B5CF6,
  0xFF14B8A6,
  0xFFEC4899,
  0xFF64748B,
];

/// 打开分类新建/编辑对话框。用户取消时返回 null。
Future<CategoryDraft?> showCategoryEditor(
  BuildContext context, {
  Category? category,
}) => showBlurredDialog<CategoryDraft>(
  context: context,
  builder: (_) => _CategoryEditorDialog(category: category),
);

class _CategoryEditorDialog extends StatefulWidget {
  const _CategoryEditorDialog({this.category});

  final Category? category;

  @override
  State<_CategoryEditorDialog> createState() => _CategoryEditorDialogState();
}

class _CategoryEditorDialogState extends State<_CategoryEditorDialog> {
  late final TextEditingController _name = TextEditingController(
    text: widget.category?.name ?? '',
  );
  late int _color = widget.category?.color ?? kCategorySwatches.first;
  String? _nameError;

  @override
  void dispose() {
    _name.dispose();
    super.dispose();
  }

  void _submit() {
    final trimmed = _name.text.trim();
    if (trimmed.isEmpty) {
      setState(() => _nameError = '请输入分类名称');
      return;
    }
    Navigator.of(context).pop(CategoryDraft(name: trimmed, color: _color));
  }

  @override
  Widget build(BuildContext context) {
    final palette = context.palette;
    final isEditing = widget.category != null;

    return Dialog(
      insetPadding: const EdgeInsets.all(AppTokens.s4),
      child: ConstrainedBox(
        constraints: const BoxConstraints(maxWidth: 420),
        child: Padding(
          padding: const EdgeInsets.all(AppTokens.s6),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Text(
                isEditing ? '编辑分类' : '新建分类',
                style: context.headline.copyWith(fontSize: 20),
              ),
              const SizedBox(height: AppTokens.s5),
              TextField(
                controller: _name,
                autofocus: true,
                style: context.body,
                onChanged: (_) {
                  if (_nameError != null) setState(() => _nameError = null);
                },
                onSubmitted: (_) => _submit(),
                decoration: InputDecoration(
                  hintText: '分类名称',
                  hintStyle: context.caption.copyWith(color: palette.textMuted),
                  errorText: _nameError,
                  contentPadding: const EdgeInsets.symmetric(
                    horizontal: AppTokens.s3,
                    vertical: 14,
                  ),
                ),
              ),
              const SizedBox(height: AppTokens.s5),
              Text(
                '颜色',
                style: context.caption.copyWith(fontWeight: FontWeight.w600),
              ),
              const SizedBox(height: AppTokens.s2),
              Wrap(
                spacing: AppTokens.s2,
                runSpacing: AppTokens.s2,
                children: [
                  for (final value in kCategorySwatches)
                    _Swatch(
                      color: Color(value),
                      selected: _color == value,
                      onTap: () => setState(() => _color = value),
                    ),
                ],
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
                  FilledButton(onPressed: _submit, child: const Text('保存')),
                ],
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _Swatch extends StatelessWidget {
  const _Swatch({
    required this.color,
    required this.selected,
    required this.onTap,
  });

  final Color color;
  final bool selected;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final palette = context.palette;

    return MouseRegion(
      cursor: SystemMouseCursors.click,
      child: GestureDetector(
        onTap: onTap,
        child: AnimatedContainer(
          duration: kMotionDuration,
          curve: kSpring,
          width: 30,
          height: 30,
          decoration: BoxDecoration(
            color: color,
            shape: BoxShape.circle,
            border: Border.all(
              color: fadeColor(palette.text, visible: selected),
              width: 2,
            ),
          ),
          child: selected
              ? const Icon(Icons.check_rounded, size: 16, color: Colors.white)
              : null,
        ),
      ),
    );
  }
}

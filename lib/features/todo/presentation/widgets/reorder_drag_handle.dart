import 'package:material_ui/material_ui.dart';
import 'package:wtnotes/ui/theme/app_theme.dart';

/// 列表拖拽手柄：按住拖动可手动调整事项顺序。
class ReorderDragHandle extends StatelessWidget {
  const ReorderDragHandle({super.key, required this.index});

  final int index;

  @override
  Widget build(BuildContext context) {
    return ReorderableDragStartListener(
      index: index,
      child: Padding(
        padding: const EdgeInsets.only(left: 2, top: 6),
        child: Icon(
          Icons.drag_indicator_rounded,
          size: 18,
          color: context.palette.textFaint,
        ),
      ),
    );
  }
}

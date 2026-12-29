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

/// 拖拽中条目的浮起样式。
///
/// [ReorderableListView] 默认用带 elevation 的 [Material] 包裹代理条目，而
/// Material 默认背景是直角矩形，会在圆角卡片四周露出超出边框的底色。这里不
/// 额外添加 Material，只做轻微缩放，保留卡片自身的圆角背景与阴影。
Widget reorderProxyDecorator(
  Widget child,
  int index,
  Animation<double> animation,
) {
  return AnimatedBuilder(
    animation: animation,
    builder: (context, child) => Transform.scale(
      scale: 1 + 0.015 * Curves.easeOut.transform(animation.value),
      child: child,
    ),
    child: child,
  );
}

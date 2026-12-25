import 'dart:ui' show ImageFilter;

import 'package:material_ui/material_ui.dart';
import 'package:wtnotes/ui/motion.dart';

/// 弹窗背景的模糊强度（逻辑像素 sigma）。
///
/// 只取轻微值：够把背景推远、让弹窗从界面里分离出来，
/// 又不至于糊成一片、看不出原本内容。
const double kDialogBackdropBlurSigma = 2.5;

/// 弹窗遮罩颜色：与 Material 3 的 [showDialog] 默认值保持一致。
///
/// 弹窗本身没有阴影（`dialogTheme.elevation` 为 0），全靠这层压暗把白色面板
/// 从浅色界面里托出来；去掉它，弹窗就会和背景融为一体。
///
/// 32% 的透明度按 8 位 alpha 量化成 82，与框架默认值的舍入结果逐像素一致。
Color _defaultBarrierColor(BuildContext context) =>
    DialogTheme.of(context).barrierColor ??
    Theme.of(context).colorScheme.scrim.withAlpha(82);

/// 打开弹窗，并把弹窗背后的界面轻微模糊，让注意力落在弹窗上。
///
/// 入场与退场都走弹簧：模糊随弹簧渐入，弹窗淡入并带回弹缩放。
/// 其余行为与 [showDialog] 一致：点击遮罩、按 Esc 关闭并返回 `null`，
/// 弹窗内部用 `Navigator.pop` 带回结果。
Future<T?> showBlurredDialog<T>({
  required BuildContext context,
  required WidgetBuilder builder,
  bool barrierDismissible = true,
  String? barrierLabel,
  Color? barrierColor,
  bool useRootNavigator = true,
  RouteSettings? routeSettings,
}) => showGeneralDialog<T>(
  context: context,
  barrierDismissible: barrierDismissible,
  barrierLabel:
      barrierLabel ??
      MaterialLocalizations.of(context).modalBarrierDismissLabel,
  // 遮罩沿用 showDialog 的默认压暗，调用方仍可自己传 barrierColor 覆盖。
  barrierColor: barrierColor ?? _defaultBarrierColor(context),
  transitionDuration: kMotionDuration,
  useRootNavigator: useRootNavigator,
  routeSettings: routeSettings,
  pageBuilder: (dialogContext, animation, _) =>
      _BlurredDialogPage(animation: animation, builder: builder),
);

class _BlurredDialogPage extends StatelessWidget {
  const _BlurredDialogPage({required this.animation, required this.builder});

  final Animation<double> animation;
  final WidgetBuilder builder;

  @override
  Widget build(BuildContext context) {
    final settle = CurvedAnimation(parent: animation, curve: kSpring);
    final bounce = CurvedAnimation(parent: animation, curve: kSpringBounce);

    return SizedBox.expand(
      child: Stack(
        fit: StackFit.expand,
        children: [
          // 模糊层不参与缩放，只随弹簧渐入，所以边缘不会露出未模糊的背景。
          AnimatedBuilder(
            animation: settle,
            builder: (context, _) => BackdropFilter(
              filter: ImageFilter.blur(
                sigmaX: kDialogBackdropBlurSigma * settle.value,
                sigmaY: kDialogBackdropBlurSigma * settle.value,
              ),
              child: const SizedBox.expand(),
            ),
          ),
          FadeTransition(
            opacity: settle,
            child: ScaleTransition(
              scale: Tween<double>(
                begin: kSpringScaleFrom,
                end: 1,
              ).animate(bounce),
              child: Center(child: builder(context)),
            ),
          ),
        ],
      ),
    );
  }
}

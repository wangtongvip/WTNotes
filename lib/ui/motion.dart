import 'package:flutter/physics.dart';
import 'package:material_ui/material_ui.dart';

/// 全局统一的快速弹簧：起步立刻加速、收尾柔和回落。
///
/// 阻尼比约 0.74，过冲约 3%，约 220ms 稳定。
const SpringDescription kAppSpring = SpringDescription(
  mass: 1,
  stiffness: 600,
  damping: 36,
);

/// 弹簧走完 0 → 1 的时长。
///
/// 用弹簧曲线的动画必须拿它当 duration，否则曲线里的物理时间会被拉长或压缩。
const Duration kMotionDuration = Duration(milliseconds: 230);

/// 不越界的弹簧曲线：值始终夹在 0~1。
///
/// 颜色、阴影、透明度这类越界会出错的插值用它。
final Curve kSpring = _SpringCurve(kAppSpring, overshoot: false);

/// 带轻微回弹的弹簧曲线：会略高于 1 再回落。
///
/// 位移、缩放这类越界无碍的插值用它。
final Curve kSpringBounce = _SpringCurve(kAppSpring, overshoot: true);

/// 弹簧入场时的起始缩放，略小于 1，到位后回到原尺寸。
const double kSpringScaleFrom = 0.94;

/// 状态切换（悬停、选中、聚焦）时的颜色：RGB 保持不变，只让 alpha 在 0 与 1 之间过渡。
///
/// 不能用 [Colors.transparent]：它是不透明的黑，与目标色插值时 RGB 会一起从 0 爬升，
/// 中途变成「半透明深色」；两个相邻元素同时淡入淡出时就会一起闪一下黑。
Color fadeColor(Color color, {required bool visible}) =>
    color.withValues(alpha: visible ? 1 : 0);

/// 给内容加一层弹簧缩放入场（[kSpringScaleFrom] → 1）。
///
/// 签名与 [TransitionBuilder] 一致，可直接当作 `showDatePicker` /
/// `showTimePicker` 的 `builder`：这两个框架弹窗的路由过渡无法接管，
/// 只能在内容外包一层，让手感与 `showBlurredDialog` 保持一致。
Widget springScaleIn(BuildContext context, Widget? child) {
  if (child == null) return const SizedBox.shrink();

  return TweenAnimationBuilder<double>(
    tween: Tween<double>(begin: kSpringScaleFrom, end: 1),
    duration: kMotionDuration,
    curve: kSpringBounce,
    builder: (context, scale, child) =>
        Transform.scale(scale: scale, child: child),
    child: child,
  );
}

class _SpringCurve extends Curve {
  _SpringCurve(SpringDescription spring, {required this.overshoot})
    : _simulation = SpringSimulation(spring, 0, 1, 0);

  final SpringSimulation _simulation;
  final bool overshoot;

  static final double _seconds = kMotionDuration.inMicroseconds / 1e6;

  @override
  double transformInternal(double t) {
    if (t <= 0) return 0;
    if (t >= 1) return 1;
    final value = _simulation.x(t * _seconds);
    return overshoot ? value : value.clamp(0.0, 1.0);
  }
}

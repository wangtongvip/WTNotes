import 'package:flutter/foundation.dart';
import 'package:wtnotes/ui/theme/app_theme.dart';

/// 布局断点。桌面端始终优先侧边栏布局，移动端才使用底部导航与 FAB。
class AppLayout {
  AppLayout._();

  /// 是否桌面平台。桌面窗口再窄也有鼠标与窗口边框，不应退化成手机布局。
  static bool get isDesktop => switch (defaultTargetPlatform) {
    TargetPlatform.macOS ||
    TargetPlatform.windows ||
    TargetPlatform.linux => true,
    _ => false,
  };

  /// 是否使用侧边栏布局。
  static bool isWide(double width) =>
      width >=
      (isDesktop ? AppTokens.desktopWideBreakpoint : AppTokens.wideBreakpoint);

  /// 是否为移动端窄屏。只有此状态下才显示 FAB 并收起头部操作。
  static bool isCompact(double width) =>
      !isDesktop && width < AppTokens.compactBreakpoint;
}

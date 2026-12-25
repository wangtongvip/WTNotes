import 'package:material_ui/material_ui.dart';

/// 全局设计令牌：间距、圆角与尺寸。组件内禁止出现裸数字间距。
class AppTokens {
  AppTokens._();

  static const double s1 = 4;
  static const double s2 = 8;
  static const double s3 = 12;
  static const double s4 = 16;
  static const double s5 = 20;
  static const double s6 = 24;
  static const double s8 = 32;
  static const double s10 = 40;

  static const double rXs = 6;
  static const double rSm = 10;
  static const double rMd = 14;
  static const double rLg = 18;
  static const double rPill = 999;

  static const double sidebarWidth = 252;
  static const double contentMaxWidth = 820;

  /// 移动端切到侧边栏布局的宽度阈值。
  static const double wideBreakpoint = 900;

  /// 桌面端切到侧边栏布局的宽度阈值。桌面窗口再窄也有鼠标与窗口边框，
  /// 不应该退化成手机布局。
  static const double desktopWideBreakpoint = 720;

  static const double compactBreakpoint = 600;

  static const double controlHeight = 40;
  static const double actionIconSize = 30;
}

/// 语义色板。浅色与深色各一套，组件只引用语义名，不直接写色值。
@immutable
class AppPalette extends ThemeExtension<AppPalette> {
  const AppPalette({
    required this.background,
    required this.surface,
    required this.surfaceMuted,
    required this.border,
    required this.borderStrong,
    required this.text,
    required this.textMuted,
    required this.textFaint,
    required this.accent,
    required this.accentSoft,
    required this.onAccent,
    required this.overdue,
    required this.onOverdue,
    required this.overdueSoft,
    required this.today,
    required this.todaySoft,
    required this.success,
    required this.successSoft,
    required this.shadow,
    required this.snackBackground,
  });

  final Color background;
  final Color surface;
  final Color surfaceMuted;
  final Color border;
  final Color borderStrong;
  final Color text;
  final Color textMuted;
  final Color textFaint;
  final Color accent;
  final Color accentSoft;

  /// 叠在 [accent] 上的前景色。深色模式下强调色偏亮，必须用深色前景。
  final Color onAccent;
  final Color overdue;

  /// 叠在 [overdue] 上的前景色。深色模式的逾期红偏亮，必须用深色前景。
  final Color onOverdue;
  final Color overdueSoft;
  final Color today;
  final Color todaySoft;
  final Color success;
  final Color successSoft;
  final Color shadow;
  final Color snackBackground;

  static const AppPalette light = AppPalette(
    background: Color(0xFFF5F6F8),
    surface: Color(0xFFFFFFFF),
    surfaceMuted: Color(0xFFF0F2F5),
    border: Color(0x140F172A),
    borderStrong: Color(0xFFD6DAE1),
    text: Color(0xFF111827),
    textMuted: Color(0xFF636B78),
    textFaint: Color(0xFF8A93A1),
    accent: Color(0xFF4F46E5),
    accentSoft: Color(0xFFEEF0FF),
    onAccent: Color(0xFFFFFFFF),
    overdue: Color(0xFFB91C1C),
    onOverdue: Color(0xFFFFFFFF),
    overdueSoft: Color(0xFFFEE2E2),
    today: Color(0xFF9A4A08),
    todaySoft: Color(0xFFFEF3C7),
    success: Color(0xFF047857),
    successSoft: Color(0xFFD1FAE5),
    shadow: Color(0xFF0F172A),
    snackBackground: Color(0xFF1F2430),
  );

  static const AppPalette dark = AppPalette(
    background: Color(0xFF0B0D11),
    surface: Color(0xFF15181E),
    surfaceMuted: Color(0xFF1D2129),
    border: Color(0x16FFFFFF),
    borderStrong: Color(0xFF30353F),
    text: Color(0xFFF3F4F6),
    textMuted: Color(0xFF9CA3AF),
    textFaint: Color(0xFF6B7280),
    accent: Color(0xFF818CF8),
    accentSoft: Color(0xFF1E2138),
    onAccent: Color(0xFF0B0D11),
    overdue: Color(0xFFF87171),
    onOverdue: Color(0xFF0B0D11),
    overdueSoft: Color(0xFF3A1A1E),
    today: Color(0xFFFBBF24),
    todaySoft: Color(0xFF3A2E12),
    success: Color(0xFF34D399),
    successSoft: Color(0xFF12352A),
    shadow: Color(0xFF000000),
    snackBackground: Color(0xFF2B313C),
  );

  @override
  AppPalette copyWith({
    Color? background,
    Color? surface,
    Color? surfaceMuted,
    Color? border,
    Color? borderStrong,
    Color? text,
    Color? textMuted,
    Color? textFaint,
    Color? accent,
    Color? accentSoft,
    Color? onAccent,
    Color? overdue,
    Color? onOverdue,
    Color? overdueSoft,
    Color? today,
    Color? todaySoft,
    Color? success,
    Color? successSoft,
    Color? shadow,
    Color? snackBackground,
  }) => AppPalette(
    background: background ?? this.background,
    surface: surface ?? this.surface,
    surfaceMuted: surfaceMuted ?? this.surfaceMuted,
    border: border ?? this.border,
    borderStrong: borderStrong ?? this.borderStrong,
    text: text ?? this.text,
    textMuted: textMuted ?? this.textMuted,
    textFaint: textFaint ?? this.textFaint,
    accent: accent ?? this.accent,
    accentSoft: accentSoft ?? this.accentSoft,
    onAccent: onAccent ?? this.onAccent,
    overdue: overdue ?? this.overdue,
    onOverdue: onOverdue ?? this.onOverdue,
    overdueSoft: overdueSoft ?? this.overdueSoft,
    today: today ?? this.today,
    todaySoft: todaySoft ?? this.todaySoft,
    success: success ?? this.success,
    successSoft: successSoft ?? this.successSoft,
    shadow: shadow ?? this.shadow,
    snackBackground: snackBackground ?? this.snackBackground,
  );

  @override
  AppPalette lerp(covariant ThemeExtension<AppPalette>? other, double t) {
    if (other is! AppPalette) return this;
    return AppPalette(
      background: Color.lerp(background, other.background, t)!,
      surface: Color.lerp(surface, other.surface, t)!,
      surfaceMuted: Color.lerp(surfaceMuted, other.surfaceMuted, t)!,
      border: Color.lerp(border, other.border, t)!,
      borderStrong: Color.lerp(borderStrong, other.borderStrong, t)!,
      text: Color.lerp(text, other.text, t)!,
      textMuted: Color.lerp(textMuted, other.textMuted, t)!,
      textFaint: Color.lerp(textFaint, other.textFaint, t)!,
      accent: Color.lerp(accent, other.accent, t)!,
      accentSoft: Color.lerp(accentSoft, other.accentSoft, t)!,
      onAccent: Color.lerp(onAccent, other.onAccent, t)!,
      overdue: Color.lerp(overdue, other.overdue, t)!,
      onOverdue: Color.lerp(onOverdue, other.onOverdue, t)!,
      overdueSoft: Color.lerp(overdueSoft, other.overdueSoft, t)!,
      today: Color.lerp(today, other.today, t)!,
      todaySoft: Color.lerp(todaySoft, other.todaySoft, t)!,
      success: Color.lerp(success, other.success, t)!,
      successSoft: Color.lerp(successSoft, other.successSoft, t)!,
      shadow: Color.lerp(shadow, other.shadow, t)!,
      snackBackground: Color.lerp(snackBackground, other.snackBackground, t)!,
    );
  }
}

/// 应用主题。浅色与深色共用同一套令牌，只替换亮度相关颜色。
class AppTheme {
  AppTheme._();

  /// Snackbar 底色在两种亮度下都偏暗，统一的浅色强调色才能保证对比度。
  static const Color _snackAction = Color(0xFFA5B4FC);

  static ThemeData light() => _build(Brightness.light);

  static ThemeData dark() => _build(Brightness.dark);

  static ThemeData _build(Brightness brightness) {
    final palette = brightness == Brightness.light
        ? AppPalette.light
        : AppPalette.dark;

    final scheme =
        ColorScheme.fromSeed(
          seedColor: palette.accent,
          brightness: brightness,
        ).copyWith(
          primary: palette.accent,
          onPrimary: palette.onAccent,
          primaryContainer: palette.accentSoft,
          onPrimaryContainer: palette.accent,
          surface: palette.surface,
          onSurface: palette.text,
          error: palette.overdue,
          outlineVariant: palette.border,
        );

    return ThemeData(
      useMaterial3: true,
      brightness: brightness,
      colorScheme: scheme,
      scaffoldBackgroundColor: palette.background,
      extensions: <ThemeExtension<dynamic>>[palette],
      dividerTheme: DividerThemeData(
        color: palette.border,
        thickness: 1,
        space: 1,
      ),
      appBarTheme: AppBarTheme(
        backgroundColor: palette.background,
        foregroundColor: palette.text,
        surfaceTintColor: Colors.transparent,
        elevation: 0,
        scrolledUnderElevation: 0,
        centerTitle: false,
        titleTextStyle: TextStyle(
          fontSize: 16,
          fontWeight: FontWeight.w700,
          color: palette.text,
        ),
      ),
      cardTheme: CardThemeData(
        color: palette.surface,
        surfaceTintColor: Colors.transparent,
        elevation: 0,
        margin: EdgeInsets.zero,
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(AppTokens.rMd),
        ),
      ),
      dialogTheme: DialogThemeData(
        backgroundColor: palette.surface,
        surfaceTintColor: Colors.transparent,
        elevation: 0,
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(AppTokens.rLg),
        ),
      ),
      inputDecorationTheme: InputDecorationTheme(
        filled: true,
        fillColor: palette.surfaceMuted,
        isDense: true,
        contentPadding: const EdgeInsets.symmetric(
          horizontal: AppTokens.s3,
          vertical: AppTokens.s3,
        ),
        border: OutlineInputBorder(
          borderRadius: BorderRadius.circular(AppTokens.rSm),
          borderSide: BorderSide.none,
        ),
        enabledBorder: OutlineInputBorder(
          borderRadius: BorderRadius.circular(AppTokens.rSm),
          borderSide: BorderSide.none,
        ),
        focusedBorder: OutlineInputBorder(
          borderRadius: BorderRadius.circular(AppTokens.rSm),
          borderSide: BorderSide(color: palette.accent, width: 1.5),
        ),
      ),
      filledButtonTheme: FilledButtonThemeData(
        style: FilledButton.styleFrom(
          backgroundColor: palette.accent,
          foregroundColor: palette.onAccent,
          minimumSize: const Size(0, AppTokens.controlHeight),
          padding: const EdgeInsets.symmetric(horizontal: 18),
          elevation: 0,
          textStyle: const TextStyle(fontSize: 14, fontWeight: FontWeight.w600),
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(AppTokens.rSm),
          ),
        ),
      ),
      outlinedButtonTheme: OutlinedButtonThemeData(
        style: OutlinedButton.styleFrom(
          foregroundColor: palette.text,
          minimumSize: const Size(0, AppTokens.controlHeight),
          padding: const EdgeInsets.symmetric(horizontal: 18),
          side: BorderSide(color: palette.borderStrong),
          textStyle: const TextStyle(fontSize: 14, fontWeight: FontWeight.w600),
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(AppTokens.rSm),
          ),
        ),
      ),
      textButtonTheme: TextButtonThemeData(
        style: TextButton.styleFrom(
          foregroundColor: palette.textMuted,
          minimumSize: const Size(0, AppTokens.controlHeight),
          padding: const EdgeInsets.symmetric(horizontal: 14),
          textStyle: const TextStyle(fontSize: 14, fontWeight: FontWeight.w600),
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(AppTokens.rSm),
          ),
        ),
      ),
      iconButtonTheme: IconButtonThemeData(
        style: IconButton.styleFrom(
          foregroundColor: palette.textMuted,
          minimumSize: const Size(
            AppTokens.actionIconSize,
            AppTokens.actionIconSize,
          ),
          padding: const EdgeInsets.all(6),
        ),
      ),
      navigationBarTheme: NavigationBarThemeData(
        backgroundColor: palette.surface,
        indicatorColor: palette.accentSoft,
        surfaceTintColor: Colors.transparent,
        height: 64,
        labelTextStyle: WidgetStateProperty.resolveWith(
          (states) => TextStyle(
            fontSize: 12,
            fontWeight: states.contains(WidgetState.selected)
                ? FontWeight.w600
                : FontWeight.w500,
            color: states.contains(WidgetState.selected)
                ? palette.accent
                : palette.textMuted,
          ),
        ),
        iconTheme: WidgetStateProperty.resolveWith(
          (states) => IconThemeData(
            size: 22,
            color: states.contains(WidgetState.selected)
                ? palette.accent
                : palette.textMuted,
          ),
        ),
      ),
      floatingActionButtonTheme: FloatingActionButtonThemeData(
        backgroundColor: palette.accent,
        foregroundColor: palette.onAccent,
        elevation: 2,
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(AppTokens.rLg),
        ),
      ),
      snackBarTheme: SnackBarThemeData(
        behavior: SnackBarBehavior.floating,
        backgroundColor: palette.snackBackground,
        contentTextStyle: const TextStyle(
          color: Colors.white,
          fontSize: 13,
          fontWeight: FontWeight.w500,
        ),
        actionTextColor: _snackAction,
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(AppTokens.rSm),
        ),
      ),
    );
  }
}

/// 常用文本样式与语义色，避免在组件里重复拼装。
extension AppTextStyles on BuildContext {
  AppPalette get palette =>
      Theme.of(this).extension<AppPalette>() ?? AppPalette.light;

  TextStyle get headline => TextStyle(
    fontSize: 30,
    fontWeight: FontWeight.w700,
    letterSpacing: -0.6,
    height: 1.2,
    color: palette.text,
  );

  TextStyle get title => TextStyle(
    fontSize: 15,
    fontWeight: FontWeight.w600,
    height: 1.35,
    color: palette.text,
  );

  TextStyle get body =>
      TextStyle(fontSize: 14, height: 1.5, color: palette.text);

  TextStyle get caption =>
      TextStyle(fontSize: 12.5, height: 1.4, color: palette.textMuted);

  TextStyle get eyebrow => TextStyle(
    fontSize: 12,
    fontWeight: FontWeight.w600,
    letterSpacing: 0.4,
    color: palette.textMuted,
  );

  TextStyle get metric => TextStyle(
    fontSize: 22,
    fontWeight: FontWeight.w700,
    letterSpacing: -0.4,
    height: 1.1,
    color: palette.text,
  );

  Color get mutedColor => palette.textMuted;

  Color get borderColor => palette.border;
}

import 'package:flutter/material.dart';

abstract final class AppColors {
  static const lightBg = Color(0xFFF2F6F7);
  static const lightSurface = Color(0xFFFFFFFF);
  static const lightInk = Color(0xFF152329);
  static const lightMuted = Color(0xFF6D8088);
  static const lightBorder = Color(0xFFDCE7E9);

  static const darkBg = Color(0xFF0D171A);
  static const darkSurface = Color(0xFF14252A);
  static const darkInk = Color(0xFFEAF2F2);
  static const darkMuted = Color(0xFF8FA4A8);
  static const darkBorder = Color(0xFF274046);

  static const accent = Color(0xFF168D7B);
  static const privateAccent = Color(0xFFD9624A);
  static const success = Color(0xFF1F9D6B);
  static const darkAccent = Color(0xFF4FD1B8);

  /// 状态主卡渐变（2026-12-19 起调浅，避免深色压迫；白字与次级字保持可读）。
  static const heroGradientStart = Color(0xFF357687);
  static const heroGradientEnd = Color(0xFF285B6A);
  static const heroShadow = Color(0x261A4750);
  static const heroSecondary = Color(0xFFE5F3F4);
  static const heroDivider = Color(0x2EFFFFFF);
  static const heroChipBg = Color(0xFFDDF3EE);
  static const heroChipFg = Color(0xFF1D3E4E);

  /// 待办分组状态色。
  static const todoToday = Color(0xFF168D7B);
  static const todoTodayDark = Color(0xFF6AD7C6);
  static const todoDone = success;
  static const todoDoneDark = Color(0xFF63D6A2);

  /// 日历项目排期标记色。
  static const projectMark = Color(0xFF8D7BCB);
  static const projectMarkDark = Color(0xFFB8ABEA);
}

Color todoTodayColor(Brightness brightness) => brightness == Brightness.dark
    ? AppColors.todoTodayDark
    : AppColors.todoToday;

Color todoDoneColor(Brightness brightness) => brightness == Brightness.dark
    ? AppColors.todoDoneDark
    : AppColors.todoDone;

Color projectMarkColor(Brightness brightness) => brightness == Brightness.dark
    ? AppColors.projectMarkDark
    : AppColors.projectMark;

abstract final class AppRadius {
  static const card = 16.0;
  static const field = 14.0;
  static const button = 14.0;
}

/// 间距阶梯：页面统一只用这几档。
abstract final class AppSpacing {
  static const xs = 4.0;
  static const sm = 8.0;
  static const md = 12.0;
  static const lg = 16.0;
  static const xl = 20.0;
  static const xxl = 24.0;
}

/// 字号阶梯：辅助 11 / 说明 12 / 正文 15 / 标题 19 / 大数字 34。
abstract final class AppType {
  static const label = 11.0;
  static const caption = 12.0;
  static const body = 15.0;
  static const title = 19.0;
  static const display = 34.0;
}

abstract final class AppShadows {
  static const soft = [
    BoxShadow(
      color: Color(0x100C2D33),
      blurRadius: 16,
      offset: Offset(0, 4),
    ),
  ];

  static const softDark = [
    BoxShadow(
      color: Color(0x4D041216),
      blurRadius: 20,
      offset: Offset(0, 6),
    ),
  ];
}

/// 页面转场：300ms 淡入 + 轻微上移，旧页面快速淡出。
class _FadeUpPageTransitionsBuilder extends PageTransitionsBuilder {
  const _FadeUpPageTransitionsBuilder();

  @override
  Widget buildTransitions<T>(
    PageRoute<T> route,
    BuildContext context,
    Animation<double> animation,
    Animation<double> secondaryAnimation,
    Widget child,
  ) {
    if (route.isFirst) return child;

    final curved = CurvedAnimation(
      parent: animation,
      curve: Curves.easeOutQuart,
      reverseCurve: Curves.easeInCubic,
    );

    return FadeTransition(
      opacity: curved,
      child: SlideTransition(
        position: Tween<Offset>(
          begin: const Offset(0, 0.02),
          end: Offset.zero,
        ).animate(curved),
        child: child,
      ),
    );
  }
}

ThemeData buildLightTheme() {
  final scheme = ColorScheme.fromSeed(
    seedColor: AppColors.accent,
    brightness: Brightness.light,
  ).copyWith(
    primary: AppColors.accent,
    onPrimary: Colors.white,
    primaryContainer: const Color(0xFFDDF3EE),
    onPrimaryContainer: const Color(0xFF12423C),
    secondary: const Color(0xFF1D3E4E),
    onSecondary: Colors.white,
    secondaryContainer: const Color(0xFFE5F3F0),
    onSecondaryContainer: const Color(0xFF1D3E4E),
    tertiary: AppColors.success,
    onTertiary: Colors.white,
    tertiaryContainer: const Color(0xFFDEF5E9),
    onTertiaryContainer: const Color(0xFF0F4D32),
    error: AppColors.privateAccent,
    onError: Colors.white,
    errorContainer: const Color(0xFFFBE9E4),
    onErrorContainer: const Color(0xFF7E2B1D),
    surface: AppColors.lightSurface,
    onSurface: AppColors.lightInk,
    onSurfaceVariant: AppColors.lightMuted,
    surfaceContainerHighest: const Color(0xFFEAF2F2),
    outline: AppColors.lightBorder,
    outlineVariant: const Color(0xFFEAF2F2),
    inverseSurface: AppColors.lightInk,
    onInverseSurface: AppColors.lightBg,
  );

  return _buildTheme(
    scheme: scheme,
    scaffold: AppColors.lightBg,
    border: AppColors.lightBorder,
  );
}

ThemeData buildDarkTheme() {
  final scheme = ColorScheme.fromSeed(
    seedColor: AppColors.darkAccent,
    brightness: Brightness.dark,
  ).copyWith(
    primary: AppColors.darkAccent,
    onPrimary: const Color(0xFF06231E),
    primaryContainer: const Color(0xFF123D37),
    onPrimaryContainer: const Color(0xFFBDEFE4),
    secondary: const Color(0xFF9ADBD0),
    onSecondary: const Color(0xFF0B2A2E),
    secondaryContainer: const Color(0xFF183D3E),
    onSecondaryContainer: const Color(0xFFBFEDE5),
    tertiary: const Color(0xFF63D6A2),
    onTertiary: const Color(0xFF062819),
    tertiaryContainer: const Color(0xFF173D2D),
    onTertiaryContainer: const Color(0xFFBDEFD4),
    error: const Color(0xFFFF9A84),
    onError: const Color(0xFF3D0E06),
    errorContainer: const Color(0xFF47231C),
    onErrorContainer: const Color(0xFFFFD9D0),
    surface: AppColors.darkSurface,
    onSurface: AppColors.darkInk,
    onSurfaceVariant: AppColors.darkMuted,
    surfaceContainerHighest: const Color(0xFF213B40),
    outline: AppColors.darkBorder,
    outlineVariant: const Color(0xFF1F3338),
    inverseSurface: const Color(0xFFE6F1F0),
    onInverseSurface: const Color(0xFF12252A),
  );

  return _buildTheme(
    scheme: scheme,
    scaffold: AppColors.darkBg,
    border: AppColors.darkBorder,
  );
}

ThemeData _buildTheme({
  required ColorScheme scheme,
  required Color scaffold,
  required Color border,
}) {
  final base = ThemeData(colorScheme: scheme, useMaterial3: true);
  final textTheme = base.textTheme.copyWith(
    headlineMedium: base.textTheme.headlineMedium?.copyWith(
      fontWeight: FontWeight.w500,
      letterSpacing: -0.6,
    ),
    titleLarge: base.textTheme.titleLarge?.copyWith(
      fontWeight: FontWeight.w500,
      letterSpacing: -0.3,
    ),
    titleMedium: base.textTheme.titleMedium?.copyWith(
      fontWeight: FontWeight.w500,
    ),
  );
  final labelLarge = textTheme.labelLarge;
  final bodyLarge = textTheme.bodyLarge;

  OutlineInputBorder fieldBorder(Color color, [double width = 1]) =>
      OutlineInputBorder(
        borderRadius: BorderRadius.circular(AppRadius.field),
        borderSide: BorderSide(color: color, width: width),
      );

  return base.copyWith(
    scaffoldBackgroundColor: scaffold,
    textTheme: textTheme,
    pageTransitionsTheme: const PageTransitionsTheme(
      builders: {
        TargetPlatform.android: _FadeUpPageTransitionsBuilder(),
        TargetPlatform.iOS: _FadeUpPageTransitionsBuilder(),
      },
    ),
    appBarTheme: AppBarTheme(
      backgroundColor: scaffold,
      foregroundColor: scheme.onSurface,
      surfaceTintColor: Colors.transparent,
      elevation: 0,
      scrolledUnderElevation: 0,
      centerTitle: false,
      titleTextStyle: textTheme.titleLarge?.copyWith(
        fontSize: 20,
        fontWeight: FontWeight.w500,
        letterSpacing: -0.2,
        color: scheme.onSurface,
      ),
    ),
    dividerTheme: DividerThemeData(color: border, thickness: 1, space: 1),
    textButtonTheme: TextButtonThemeData(
      style: TextButton.styleFrom(
        foregroundColor: scheme.secondary,
        minimumSize: const Size(0, 40),
        padding: const EdgeInsets.symmetric(horizontal: 12),
        textStyle: labelLarge?.copyWith(
          fontSize: 14,
          fontWeight: FontWeight.w500,
        ),
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(12),
        ),
      ),
    ),
    tooltipTheme: TooltipThemeData(
      decoration: BoxDecoration(
        color: scheme.inverseSurface,
        borderRadius: BorderRadius.circular(8),
      ),
      textStyle: TextStyle(fontSize: 12, color: scheme.onInverseSurface),
      waitDuration: const Duration(milliseconds: 500),
    ),
    progressIndicatorTheme: ProgressIndicatorThemeData(
      color: scheme.primary,
      linearTrackColor: scheme.primaryContainer,
    ),
    inputDecorationTheme: InputDecorationTheme(
      filled: true,
      fillColor: scheme.surface,
      contentPadding: const EdgeInsets.symmetric(horizontal: 14, vertical: 14),
      border: fieldBorder(border),
      enabledBorder: fieldBorder(border),
      focusedBorder: fieldBorder(scheme.primary, 1.2),
      labelStyle: bodyLarge?.copyWith(color: scheme.onSurfaceVariant),
      hintStyle: bodyLarge?.copyWith(color: scheme.onSurfaceVariant),
    ),
    filledButtonTheme: FilledButtonThemeData(
      style: FilledButton.styleFrom(
        minimumSize: const Size(0, 48),
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(AppRadius.button),
        ),
        textStyle: labelLarge?.copyWith(
          fontSize: 15,
          fontWeight: FontWeight.w500,
        ),
      ),
    ),
    outlinedButtonTheme: OutlinedButtonThemeData(
      style: OutlinedButton.styleFrom(
        minimumSize: const Size(0, 48),
        side: BorderSide(color: border),
        foregroundColor: scheme.onSurface,
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(AppRadius.button),
        ),
        textStyle: labelLarge?.copyWith(
          fontSize: 15,
          fontWeight: FontWeight.w500,
        ),
      ),
    ),
    segmentedButtonTheme: SegmentedButtonThemeData(
      style: ButtonStyle(
        shape: WidgetStatePropertyAll(
          RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
        ),
        side: WidgetStatePropertyAll(BorderSide(color: border)),
        textStyle: WidgetStatePropertyAll(
          labelLarge?.copyWith(fontSize: 13, fontWeight: FontWeight.w500),
        ),
      ),
    ),
    bottomSheetTheme: BottomSheetThemeData(
      backgroundColor: scheme.surface,
      surfaceTintColor: Colors.transparent,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(24)),
      ),
    ),
    floatingActionButtonTheme: FloatingActionButtonThemeData(
      backgroundColor: scheme.primary,
      foregroundColor: scheme.onPrimary,
      elevation: 0,
      focusElevation: 0,
      hoverElevation: 0,
      highlightElevation: 0,
      shape: const StadiumBorder(),
      extendedTextStyle: labelLarge?.copyWith(
        fontSize: 14,
        fontWeight: FontWeight.w500,
        color: scheme.onPrimary,
      ),
    ),
  );
}

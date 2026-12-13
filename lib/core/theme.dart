import 'package:flutter/material.dart';

abstract final class AppColors {
  static const lightBg = Color(0xFFF7F7F5);
  static const lightSurface = Color(0xFFFFFFFF);
  static const lightInk = Color(0xFF17181C);
  static const lightMuted = Color(0xFF8A8A8F);
  static const lightBorder = Color(0xFFE8E6E3);

  static const darkBg = Color(0xFF121316);
  static const darkSurface = Color(0xFF1B1D22);
  static const darkInk = Color(0xFFF2F0EA);
  static const darkMuted = Color(0xFF8B8F98);
  static const darkBorder = Color(0xFF2A2D34);

  static const accent = Color(0xFF3B5BDB);
  static const privateAccent = Color(0xFFB45309);
  static const darkAccent = Color(0xFFF5B84B);

  /// 待办分组状态色。
  static const todoToday = Color(0xFFB7791F);
  static const todoTodayDark = Color(0xFFF5B84B);
  static const todoDone = Color(0xFF15803D);
  static const todoDoneDark = Color(0xFF4ADE80);

  /// 日历项目排期标记色。
  static const projectMark = Color(0xFF6D28D9);
  static const projectMarkDark = Color(0xFFC4B5FD);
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
      color: Color(0x0A000000),
      blurRadius: 16,
      offset: Offset(0, 4),
    ),
  ];

  static const softDark = [
    BoxShadow(
      color: Color(0x33000000),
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
    primary: AppColors.lightInk,
    onPrimary: Colors.white,
    primaryContainer: const Color(0xFFECECEA),
    onPrimaryContainer: AppColors.lightInk,
    secondary: AppColors.accent,
    onSecondary: Colors.white,
    secondaryContainer: const Color(0xFFEEF2FF),
    onSecondaryContainer: const Color(0xFF243A8F),
    tertiary: AppColors.privateAccent,
    onTertiary: Colors.white,
    tertiaryContainer: const Color(0xFFFFF4E5),
    onTertiaryContainer: const Color(0xFF7A3A05),
    surface: AppColors.lightSurface,
    onSurface: AppColors.lightInk,
    onSurfaceVariant: AppColors.lightMuted,
    outline: AppColors.lightBorder,
    outlineVariant: const Color(0xFFF0EEEB),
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
    onPrimary: const Color(0xFF17181C),
    primaryContainer: const Color(0xFF2B2519),
    onPrimaryContainer: const Color(0xFFF5D9A0),
    secondary: const Color(0xFF9DB2FF),
    onSecondary: const Color(0xFF11151F),
    secondaryContainer: const Color(0xFF232A3D),
    onSecondaryContainer: const Color(0xFFCBD7FF),
    tertiary: AppColors.darkAccent,
    onTertiary: const Color(0xFF17181C),
    tertiaryContainer: const Color(0xFF2B2519),
    onTertiaryContainer: const Color(0xFFF5D9A0),
    surface: AppColors.darkSurface,
    onSurface: AppColors.darkInk,
    onSurfaceVariant: AppColors.darkMuted,
    outline: AppColors.darkBorder,
    outlineVariant: const Color(0xFF262931),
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

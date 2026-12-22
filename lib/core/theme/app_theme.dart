import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import 'app_colors.dart';
import 'app_spacing.dart';
import 'app_typography.dart';

/// Builds the light and dark [ThemeData]. Dark is the primary experience.
class AppTheme {
  AppTheme._();

  static ThemeData get dark {
    final text = AppTypography.textTheme(AppColors.textHigh, AppColors.textMid);
    const scheme = ColorScheme.dark(
      primary: AppColors.accent,
      onPrimary: AppColors.bg,
      secondary: AppColors.speed,
      surface: AppColors.surface,
      onSurface: AppColors.textHigh,
      error: AppColors.danger,
    );
    return _base(scheme, text, AppColors.bg, AppColors.surface,
        AppColors.surfaceLine, Brightness.dark);
  }

  static ThemeData get light {
    final text =
        AppTypography.textTheme(AppColors.lightTextHigh, AppColors.lightTextMid);
    const scheme = ColorScheme.light(
      primary: AppColors.lightTextHigh,
      onPrimary: Colors.white,
      secondary: AppColors.success,
      surface: AppColors.lightSurface,
      onSurface: AppColors.lightTextHigh,
      error: AppColors.danger,
    );
    return _base(scheme, text, AppColors.lightBg, AppColors.lightSurface,
        AppColors.lightLine, Brightness.light);
  }

  static ThemeData _base(ColorScheme scheme, TextTheme text, Color bg,
      Color surface, Color line, Brightness brightness) {
    return ThemeData(
      useMaterial3: true,
      brightness: brightness,
      colorScheme: scheme,
      scaffoldBackgroundColor: bg,
      textTheme: text,
      splashFactory: InkSparkle.splashFactory,
      appBarTheme: AppBarTheme(
        backgroundColor: bg,
        elevation: 0,
        scrolledUnderElevation: 0,
        centerTitle: false,
        systemOverlayStyle: brightness == Brightness.dark
            ? SystemUiOverlayStyle.light
            : SystemUiOverlayStyle.dark,
        titleTextStyle: text.titleLarge,
      ),
      cardTheme: CardThemeData(
        color: surface,
        elevation: 0,
        margin: EdgeInsets.zero,
        shape: RoundedRectangleBorder(
          borderRadius: AppSpacing.brXl,
          // White cards need an edge on a white page; dark ones don't.
          side: brightness == Brightness.dark
              ? BorderSide.none
              : BorderSide(color: line),
        ),
      ),
      dividerTheme: DividerThemeData(color: line, thickness: 1, space: 1),
      filledButtonTheme: FilledButtonThemeData(
        style: FilledButton.styleFrom(
          minimumSize: const Size.fromHeight(54),
          shape: const StadiumBorder(),
          textStyle: text.labelLarge?.copyWith(fontSize: 15),
        ),
      ),
      outlinedButtonTheme: OutlinedButtonThemeData(
        style: OutlinedButton.styleFrom(
          minimumSize: const Size.fromHeight(54),
          side: BorderSide(color: line),
          foregroundColor: scheme.onSurface,
          shape: const StadiumBorder(),
        ),
      ),
      navigationBarTheme: NavigationBarThemeData(
        backgroundColor: surface,
        indicatorColor: AppColors.accentGlow,
        labelTextStyle: WidgetStatePropertyAll(text.labelSmall),
        iconTheme: WidgetStateProperty.resolveWith((states) {
          final selected = states.contains(WidgetState.selected);
          return IconThemeData(
              color: selected ? AppColors.accent : AppColors.textLow, size: 24);
        }),
        height: 72,
      ),
      snackBarTheme: SnackBarThemeData(
        behavior: SnackBarBehavior.floating,
        backgroundColor: AppColors.surfaceHigh,
        contentTextStyle: text.bodyMedium?.copyWith(color: AppColors.textHigh),
        shape: const RoundedRectangleBorder(borderRadius: AppSpacing.brMd),
      ),
    );
  }
}

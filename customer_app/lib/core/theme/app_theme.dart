import 'package:flutter/material.dart';

import 'app_colors.dart';
import 'app_typography.dart';

abstract final class AppTheme {
  static const String fontFamily = 'PlusJakartaSans';

  /// Myoon Material 3 colour roles, mapped from [AppColors].
  static const ColorScheme colorScheme = ColorScheme(
    brightness: Brightness.light,
    primary: AppColors.primary,
    onPrimary: AppColors.onPrimary,
    primaryContainer: AppColors.lavenderTint,
    onPrimaryContainer: AppColors.primaryDeep,
    // AA turquoise: white on it 5.7:1 (the swatch itself is accent-only).
    secondary: AppColors.secondaryDark,
    onSecondary: AppColors.onPrimary,
    secondaryContainer: AppColors.lavenderTint,
    onSecondaryContainer: AppColors.textPrimary,
    tertiary: AppColors.primaryDeep,
    onTertiary: AppColors.onPrimary,
    error: AppColors.error,
    onError: AppColors.onPrimary,
    errorContainer: AppColors.errorLight,
    onErrorContainer: AppColors.error,
    surface: AppColors.surface,
    onSurface: AppColors.textPrimary,
    onSurfaceVariant: AppColors.textBody,
    surfaceContainerLowest: AppColors.surface,
    surfaceContainerLow: AppColors.surface,
    surfaceContainer: AppColors.surface,
    surfaceContainerHigh: AppColors.surface,
    surfaceContainerHighest: AppColors.surfaceMuted,
    outline: AppColors.borderStrong,
    outlineVariant: AppColors.border,
    shadow: AppColors.primaryDeep,
    scrim: AppColors.primaryDeep,
    inverseSurface: AppColors.textPrimary,
    onInverseSurface: AppColors.surface,
    inversePrimary: AppColors.primarySoft,
    surfaceTint: Colors.transparent,
  );

  // Colour roles and the type scale; shapes and spacing stay screen-owned.
  static ThemeData get light {
    final theme = ThemeData(
      useMaterial3: true,
      fontFamily: fontFamily,
      colorScheme: colorScheme,
      scaffoldBackgroundColor: AppColors.background,
      canvasColor: AppColors.surface,
      dividerColor: AppColors.divider,
      iconTheme: const IconThemeData(color: AppColors.secondary),
      appBarTheme: const AppBarTheme(
        backgroundColor: AppColors.background,
        foregroundColor: AppColors.textPrimary,
        iconTheme: IconThemeData(color: AppColors.secondary),
        surfaceTintColor: Colors.transparent,
      ),
      cardTheme: const CardThemeData(
        color: AppColors.surface,
        surfaceTintColor: Colors.transparent,
      ),
      dialogTheme: const DialogThemeData(
        backgroundColor: AppColors.surface,
        surfaceTintColor: Colors.transparent,
      ),
      bottomSheetTheme: const BottomSheetThemeData(
        backgroundColor: AppColors.surface,
        modalBackgroundColor: AppColors.surface,
        surfaceTintColor: Colors.transparent,
      ),
      dividerTheme: const DividerThemeData(color: AppColors.divider),
      inputDecorationTheme: const InputDecorationTheme(
        fillColor: AppColors.surface,
        hintStyle: TextStyle(color: AppColors.textMuted),
      ),
      textSelectionTheme: const TextSelectionThemeData(
        cursorColor: AppColors.primary,
        selectionColor: AppColors.lavenderTint,
        selectionHandleColor: AppColors.primary,
      ),
      // Default text buttons are links: AA-safe turquoise at normal sizes.
      textButtonTheme: TextButtonThemeData(
        style: TextButton.styleFrom(foregroundColor: AppColors.secondaryDark),
      ),
      progressIndicatorTheme: const ProgressIndicatorThemeData(
        color: AppColors.primary,
        linearTrackColor: AppColors.surfaceMuted,
        circularTrackColor: Colors.transparent,
      ),
    );
    return theme.copyWith(textTheme: AppTypography.textTheme(theme.textTheme));
  }

  static ThemeData get development => light;
}

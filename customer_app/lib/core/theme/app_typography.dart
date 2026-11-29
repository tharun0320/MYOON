import 'package:flutter/material.dart';

import 'app_colors.dart';

/// Myoon type scale in bundled Plus Jakarta Sans. Baseline roles for new and
/// updated widgets; copy with `copyWith(color: ...)` for other colours.
abstract final class AppTypography {
  static const String fontFamily = 'PlusJakartaSans';

  /// 28 / 700: large promotional titles.
  static const display = TextStyle(
    fontFamily: fontFamily,
    fontSize: 28,
    fontWeight: FontWeight.w700,
    height: 1.2,
    letterSpacing: -0.4,
    color: AppColors.textPrimary,
  );

  /// 24 / 700: main page titles.
  static const pageHeading = TextStyle(
    fontFamily: fontFamily,
    fontSize: 24,
    fontWeight: FontWeight.w700,
    height: 1.25,
    letterSpacing: -0.3,
    color: AppColors.textPrimary,
  );

  /// 20 / 700: major section titles.
  static const sectionHeading = TextStyle(
    fontFamily: fontFamily,
    fontSize: 20,
    fontWeight: FontWeight.w700,
    height: 1.3,
    letterSpacing: -0.2,
    color: AppColors.textPrimary,
  );

  /// 16 / 600: card and list titles.
  static const cardHeading = TextStyle(
    fontFamily: fontFamily,
    fontSize: 16,
    fontWeight: FontWeight.w600,
    height: 1.35,
    color: AppColors.textPrimary,
  );

  /// 14 / 400: descriptions and content.
  static const body = TextStyle(
    fontFamily: fontFamily,
    fontSize: 14,
    fontWeight: FontWeight.w400,
    height: 1.45,
    color: AppColors.textPrimary,
  );

  /// 14 / 600: prices, actions and important values.
  static const bodyEmphasized = TextStyle(
    fontFamily: fontFamily,
    fontSize: 14,
    fontWeight: FontWeight.w600,
    height: 1.4,
    color: AppColors.textPrimary,
  );

  /// 12 / 400: secondary information.
  static const caption = TextStyle(
    fontFamily: fontFamily,
    fontSize: 12,
    fontWeight: FontWeight.w400,
    height: 1.4,
    color: AppColors.textBody,
  );

  /// 12 / 400: ratings, tags and details.
  static const metadata = caption;

  /// 11 / 500 (600 when selected): bottom navigation labels.
  static const navLabel = TextStyle(
    fontFamily: fontFamily,
    fontSize: 11,
    fontWeight: FontWeight.w500,
    height: 1.2,
    color: AppColors.textPrimary,
  );

  /// Heading roles mapped to the scale for theme-styled widgets (dialogs,
  /// default app bars). Material's body/label metrics already match 14/12/11
  /// and stay untouched so existing approved text layouts do not shift.
  static TextTheme textTheme(TextTheme base) => base
      .apply(
        fontFamily: fontFamily,
        bodyColor: AppColors.textPrimary,
        displayColor: AppColors.textPrimary,
      )
      .copyWith(
        headlineSmall: pageHeading,
        titleLarge: sectionHeading,
        titleMedium: cardHeading,
      );
}

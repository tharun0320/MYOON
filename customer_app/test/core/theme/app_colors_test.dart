import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:wearnow_customer/core/theme/app_colors.dart';
import 'package:wearnow_customer/core/theme/app_theme.dart';

double contrast(Color a, Color b) {
  final la = a.computeLuminance(), lb = b.computeLuminance();
  final (hi, lo) = la > lb ? (la, lb) : (lb, la);
  return (hi + .05) / (lo + .05);
}

void main() {
  test('approved Myoon palette is used exactly (5 November 2026)', () {
    expect(AppColors.primary, const Color(0xFF433B88)); // Blueberry Purple
    expect(AppColors.secondary, const Color(0xFF00A8A8)); // Turquoise Blue
    expect(AppColors.textPrimary, const Color(0xFF462A20)); // Chocolate Brown
    expect(AppColors.background, const Color(0xFFE9EDF8)); // Icy Glaze
    expect(AppColors.surface, const Color(0xFFF8F8FC)); // Pearl White
    expect(AppColors.slate, const Color(0xFF788397)); // Slate Gray
    expect(AppColors.border, const Color(0xFFDDE3EF)); // Silver
    expect(AppColors.lavender, const Color(0xFFB7B9E6)); // Soft Lavender
  });

  test('theme maps the brand roles', () {
    final theme = AppTheme.light;
    expect(theme.colorScheme.primary, AppColors.primary);
    expect(theme.colorScheme.secondary, AppColors.secondaryDark);
    expect(theme.colorScheme.surface, AppColors.surface);
    expect(theme.colorScheme.onSurface, AppColors.textPrimary);
    expect(theme.colorScheme.outlineVariant, AppColors.border);
    expect(theme.scaffoldBackgroundColor, AppColors.background);
  });

  test('text tokens meet WCAG AA on Pearl White and Icy Glaze', () {
    for (final (name, color) in [
      ('textPrimary', AppColors.textPrimary),
      ('textSecondary', AppColors.textSecondary),
      ('textBody', AppColors.textBody),
      ('textMuted', AppColors.textMuted),
      ('primary', AppColors.primary),
      ('primaryDark', AppColors.primaryDark),
      ('secondaryDark', AppColors.secondaryDark),
      ('error', AppColors.error),
      ('success', AppColors.success),
      ('warning', AppColors.warning),
      ('statusOpen', AppColors.statusOpen),
      ('statusClosed', AppColors.statusClosed),
    ]) {
      for (final bg in [AppColors.surface, AppColors.background]) {
        expect(
          contrast(color, bg),
          greaterThanOrEqualTo(4.5),
          reason: '$name on $bg',
        );
      }
    }
  });

  test('store status pills meet AA on their own tints', () {
    for (final (fg, bg) in [
      (AppColors.statusOpen, AppColors.statusOpenBg),
      (AppColors.statusClosed, AppColors.statusClosedBg),
      (AppColors.statusUnknown, AppColors.statusUnknownBg),
    ]) {
      expect(contrast(fg, bg), greaterThanOrEqualTo(4.5), reason: '$fg on $bg');
    }
  });

  test('filled controls and selections are readable', () {
    expect(contrast(AppColors.onPrimary, AppColors.primary), greaterThan(9));
    expect(
      contrast(AppColors.onPrimary, AppColors.secondaryDark),
      greaterThanOrEqualTo(4.5),
    );
    // Selected navigation: purple icon and label on the lavender pill.
    expect(
      contrast(AppColors.primary, AppColors.lavender),
      greaterThanOrEqualTo(4.5),
    );
    // Control outlines need 3:1 as non-text indicators.
    expect(
      contrast(AppColors.borderStrong, AppColors.surface),
      greaterThanOrEqualTo(3),
    );
  });

  test('approved swatches too light for small text are documented as such', () {
    // Turquoise and Slate Gray stay exact; text uses the AA-derived tokens.
    expect(contrast(AppColors.secondary, AppColors.surface), lessThan(4.5));
    expect(contrast(AppColors.slate, AppColors.surface), lessThan(4.5));
  });
}

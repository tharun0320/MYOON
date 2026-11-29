/// Myoon layout tokens: an 8-point scale with 4-point intermediate steps.
///
/// Use these instead of literal spacing, radius and icon sizes in new or
/// updated widgets. Locked components keep their approved literal metrics.
abstract final class AppSpacing {
  static const double xxs = 4;
  static const double xs = 8;
  static const double sm = 12;
  static const double md = 16;
  static const double lg = 24;
  static const double xl = 32;
  static const double xxl = 40;

  /// Horizontal page padding.
  static const double screen = md;

  /// Gap between major page sections.
  static const double section = lg;

  /// Gap between a section heading and its content.
  static const double heading = sm;

  /// Gap between cards in grids and carousels.
  static const double grid = sm;

  /// Minimum interactive target (Material and WCAG guidance).
  static const double minTapTarget = 48;
}

abstract final class AppRadius {
  static const double sm = 8;
  static const double md = 12;
  static const double lg = 16;
  static const double xl = 24;
  static const double pill = 999;
}

/// One icon family (Lucide) at these sizes keeps stroke weight consistent.
abstract final class AppIconSize {
  static const double sm = 16;
  static const double md = 20;
  static const double nav = 22;
  static const double lg = 24;
}

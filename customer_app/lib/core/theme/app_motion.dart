import 'package:flutter/widgets.dart';

/// MYOON motion tokens for ordinary interface transitions (number changes,
/// selection, skeleton-to-content). Approved signature animations (Add to
/// Cart, Buy Now) keep their own durations.
abstract final class AppMotion {
  /// Standard transition: 200 ms.
  static const standard = Duration(milliseconds: 200);

  /// Standard easing for transitions.
  static const curve = Curves.easeInOutCubic;

  /// Calm skeleton pulse half-period (one fade in or out), not a fast shimmer.
  static const skeletonPulse = Duration(milliseconds: 1100);

  /// [duration], or zero when the platform asks for reduced motion.
  static Duration of(BuildContext context, [Duration duration = standard]) =>
      MediaQuery.disableAnimationsOf(context) ? Duration.zero : duration;
}

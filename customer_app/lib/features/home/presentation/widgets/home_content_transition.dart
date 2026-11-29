import 'package:flutter/material.dart';

/// Animates a filter/loading change without replaying on wishlist updates.
class HomeContentTransition extends StatelessWidget {
  final Object identity;
  final Widget child;

  const HomeContentTransition({
    super.key,
    required this.identity,
    required this.child,
  });

  @override
  Widget build(BuildContext context) {
    final reduceMotion = MediaQuery.disableAnimationsOf(context);
    if (reduceMotion) return child;
    return AnimatedSize(
      duration: const Duration(milliseconds: 260),
      curve: Curves.easeOutCubic,
      alignment: Alignment.topCenter,
      child: AnimatedSwitcher(
        duration: const Duration(milliseconds: 200),
        switchInCurve: Curves.easeInOut,
        switchOutCurve: Curves.easeInOut,
        // The incoming section determines height, so shrinking starts at once.
        layoutBuilder: (current, previous) => Stack(
          alignment: Alignment.topCenter,
          clipBehavior: Clip.none,
          children: [
            for (final old in previous)
              Positioned(top: 0, left: 0, right: 0, child: old),
            ?current,
          ],
        ),
        transitionBuilder: (child, animation) => AnimatedBuilder(
          animation: animation,
          child: child,
          builder: (context, child) {
            final leaving = animation.status == AnimationStatus.reverse;
            return IgnorePointer(
              ignoring: leaving,
              child: ExcludeSemantics(
                excluding: leaving,
                child: FadeTransition(opacity: animation, child: child),
              ),
            );
          },
        ),
        child: KeyedSubtree(key: ValueKey(identity), child: child),
      ),
    );
  }
}

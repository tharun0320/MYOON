import 'package:flutter/material.dart';

/// Keeps each tab's navigator mounted while fading between tab pages.
class HomeBranchTransition extends StatelessWidget {
  final int currentIndex;
  final List<Widget> children;

  const HomeBranchTransition({
    super.key,
    required this.currentIndex,
    required this.children,
  });

  @override
  Widget build(BuildContext context) {
    final duration = MediaQuery.disableAnimationsOf(context)
        ? Duration.zero
        : const Duration(milliseconds: 220);
    return Stack(
      fit: StackFit.expand,
      children: [
        for (var index = 0; index < children.length; index++)
          TweenAnimationBuilder<double>(
            key: ValueKey('home-branch-$index'),
            tween: Tween(
              begin: index == currentIndex ? 1 : 0,
              end: index == currentIndex ? 1 : 0,
            ),
            duration: duration,
            curve: Curves.easeOutCubic,
            child: children[index],
            builder: (context, opacity, child) => Offstage(
              offstage: index != currentIndex && opacity == 0,
              child: TickerMode(
                enabled: index == currentIndex,
                child: IgnorePointer(
                  ignoring: index != currentIndex,
                  child: ExcludeSemantics(
                    excluding: index != currentIndex,
                    child: Opacity(
                      opacity: opacity,
                      child: Transform.translate(
                        offset: Offset(0, (1 - opacity) * 8),
                        child: child,
                      ),
                    ),
                  ),
                ),
              ),
            ),
          ),
      ],
    );
  }
}

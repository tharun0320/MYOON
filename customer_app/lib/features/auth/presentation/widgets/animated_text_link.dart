import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

class AnimatedTextLink extends StatefulWidget {
  final Widget child;
  final VoidCallback? onPressed;

  const AnimatedTextLink({
    super.key,
    required this.child,
    required this.onPressed,
  });

  @override
  State<AnimatedTextLink> createState() => _AnimatedTextLinkState();
}

class _AnimatedTextLinkState extends State<AnimatedTextLink>
    with SingleTickerProviderStateMixin {
  late AnimationController _controller;
  late Animation<double> _scaleAnimation;
  late Animation<double> _opacityAnimation;

  @override
  void initState() {
    super.initState();
    _controller = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 100),
    );
    _scaleAnimation = Tween<double>(
      begin: 1.0,
      end: 0.98,
    ).animate(CurvedAnimation(parent: _controller, curve: Curves.easeInOut));
    _opacityAnimation = Tween<double>(
      begin: 1.0,
      end: 0.7,
    ).animate(CurvedAnimation(parent: _controller, curve: Curves.easeInOut));
  }

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  void _onPointerDown(PointerDownEvent event) {
    if (widget.onPressed != null) {
      _controller.forward();
    }
  }

  void _onPointerUp(PointerUpEvent event) {
    _controller.reverse();
  }

  @override
  Widget build(BuildContext context) {
    final disableAnimations = MediaQuery.disableAnimationsOf(context);

    return FocusableActionDetector(
      enabled: widget.onPressed != null,
      shortcuts: const {
        SingleActivator(LogicalKeyboardKey.enter): ActivateIntent(),
        SingleActivator(LogicalKeyboardKey.space): ActivateIntent(),
      },
      actions: {
        ActivateIntent: CallbackAction<ActivateIntent>(
          onInvoke: (intent) {
            widget.onPressed?.call();
            return null;
          },
        ),
      },
      child: Semantics(
        link: true,
        onTap: widget.onPressed,
        child: GestureDetector(
          onTap: widget.onPressed,
          excludeFromSemantics: true,
          child: MouseRegion(
            cursor: widget.onPressed != null
                ? SystemMouseCursors.click
                : SystemMouseCursors.basic,
            child: Listener(
              onPointerDown: _onPointerDown,
              onPointerUp: _onPointerUp,
              onPointerCancel: (_) => _controller.reverse(),
              child: AnimatedBuilder(
                animation: _controller,
                builder: (context, child) {
                  final scale = disableAnimations ? 1.0 : _scaleAnimation.value;
                  final opacity = disableAnimations
                      ? 1.0
                      : _opacityAnimation.value;
                  return Transform.scale(
                    scale: scale,
                    child: Opacity(opacity: opacity, child: child),
                  );
                },
                child: DefaultTextStyle.merge(child: widget.child),
              ),
            ),
          ),
        ),
      ),
    );
  }
}

import 'package:flutter/material.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';

import '../../../../core/theme/app_colors.dart';
import 'product_details_style.dart';

/// "Buy Now →" with a small forward microinteraction, for the development
/// preview only (real checkout does not exist yet).
///
/// On tap, if [validate] accepts the selection, the button dips to 0.98 and
/// the Turquoise arrow nudges 7 dp right, then both settle back: 360 ms with
/// easeInOutCubic. The label never changes and stays visible; nothing
/// implies a purchase. [validate] is where the caller explains that checkout
/// is coming soon. Taps during the motion are ignored; reduced motion skips
/// the movement.
class AnimatedBuyNowButton extends StatefulWidget {
  const AnimatedBuyNowButton({super.key, required this.validate});

  /// Checks the selection and shows the caller's message; true lets the
  /// microinteraction play.
  final bool Function() validate;

  static const duration = Duration(milliseconds: 360);
  static const pressedScale = .98;
  static const arrowTravel = 7.0;

  @override
  State<AnimatedBuyNowButton> createState() => _AnimatedBuyNowButtonState();
}

class _AnimatedBuyNowButtonState extends State<AnimatedBuyNowButton>
    with SingleTickerProviderStateMixin {
  late final _motion = AnimationController(
    vsync: this,
    duration: AnimatedBuyNowButton.duration,
  );
  late final _scale = TweenSequence<double>([
    TweenSequenceItem(
      tween: Tween(
        begin: 1.0,
        end: AnimatedBuyNowButton.pressedScale,
      ).chain(CurveTween(curve: Curves.easeInOutCubic)),
      weight: 40,
    ),
    TweenSequenceItem(
      tween: Tween(
        begin: AnimatedBuyNowButton.pressedScale,
        end: 1.0,
      ).chain(CurveTween(curve: Curves.easeInOutCubic)),
      weight: 60,
    ),
  ]).animate(_motion);
  late final _arrow = TweenSequence<double>([
    TweenSequenceItem(
      tween: Tween(
        begin: 0.0,
        end: AnimatedBuyNowButton.arrowTravel,
      ).chain(CurveTween(curve: Curves.easeInOutCubic)),
      weight: 45,
    ),
    TweenSequenceItem(
      tween: Tween(
        begin: AnimatedBuyNowButton.arrowTravel,
        end: 0.0,
      ).chain(CurveTween(curve: Curves.easeInOutCubic)),
      weight: 55,
    ),
  ]).animate(_motion);

  void _tap() {
    // One action per tap: ignored while the previous one is still moving.
    if (_motion.isAnimating) return;
    if (!widget.validate()) return;
    if (MediaQuery.disableAnimationsOf(context)) return;
    _motion.forward(from: 0);
  }

  @override
  void dispose() {
    _motion.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => Semantics(
    button: true,
    label: 'Buy Now, checkout coming soon',
    excludeSemantics: true,
    child: AnimatedBuilder(
      animation: _motion,
      builder: (context, child) => Transform.scale(
        key: const ValueKey('buy-now-press'),
        scale: _scale.value,
        child: child,
      ),
      child: FilledButton(
        key: const ValueKey('product-buy-now'),
        onPressed: _tap,
        style: FilledButton.styleFrom(
          minimumSize: const Size(0, 48),
          padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 12),
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(14),
          ),
          backgroundColor: AppColors.primary,
          foregroundColor: AppColors.onPrimary,
        ),
        child: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            Flexible(
              child: Text(
                'Buy Now',
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: ProductDetailsStyle.text(
                  14,
                  weight: FontWeight.w600,
                  color: AppColors.onPrimary,
                ),
              ),
            ),
            const SizedBox(width: 6),
            AnimatedBuilder(
              animation: _arrow,
              builder: (context, child) => Transform.translate(
                offset: Offset(_arrow.value, 0),
                child: child,
              ),
              child: const Icon(
                LucideIcons.arrowRight,
                key: ValueKey('buy-now-arrow'),
                size: 18,
                color: AppColors.secondary,
              ),
            ),
          ],
        ),
      ),
    ),
  );
}

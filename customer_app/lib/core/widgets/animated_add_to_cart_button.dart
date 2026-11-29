import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';

import '../theme/app_colors.dart';

enum _CartButtonPhase { idle, pending, animating }

/// MYOON Add to Cart button with a confirmed-success animation.
///
/// [onAdd] performs validation and the real cart addition and returns true
/// only when an item was actually added. While it runs, the button shows a
/// subtle pending state; on false nothing celebrates (the caller explains
/// why). On true the success sequence plays inside the button's own clipped
/// bounds, then the button returns to its normal state. Taps are ignored
/// while busy, and reduced-motion settings skip the movement.
///
/// Timeline ([movement] = 1100 ms, then a 700 ms "Added!" hold):
///   0–300 ms     label fades out, the cart slides in from the left
///   300–700 ms   a package drops into the cart (soft easeOutBack)
///   700–1100 ms  cart and package leave to the right together
///   ~1050 ms     check mark and "Added!" scale in, held until 1800 ms
class AnimatedAddToCartButton extends StatefulWidget {
  const AnimatedAddToCartButton({
    super.key,
    required this.onAdd,
    this.buttonKey,
    this.label = 'Add to Cart',
    this.addedLabel = 'Added!',
  });

  /// Null disables the button.
  final Future<bool> Function()? onAdd;

  /// Key for the underlying [FilledButton] (tests and analytics).
  final Key? buttonKey;
  final String label;
  final String addedLabel;

  static const movement = Duration(milliseconds: 1100);
  static const hold = Duration(milliseconds: 700);
  static const total = Duration(milliseconds: 1800);

  @override
  State<AnimatedAddToCartButton> createState() =>
      _AnimatedAddToCartButtonState();
}

class _AnimatedAddToCartButtonState extends State<AnimatedAddToCartButton>
    with SingleTickerProviderStateMixin {
  late final AnimationController _controller = AnimationController(
    vsync: this,
    duration: AnimatedAddToCartButton.total,
  );
  _CartButtonPhase _phase = _CartButtonPhase.idle;
  bool _reducedMotion = false;

  // Fractions of the 1800 ms timeline.
  static const double _ms = 1 / 1800;
  late final Animation<double> _labelOut = CurvedAnimation(
    parent: _controller,
    curve: const Interval(0, 180 * _ms, curve: Curves.easeOut),
  );
  late final Animation<double> _cartIn = CurvedAnimation(
    parent: _controller,
    curve: const Interval(0, 300 * _ms, curve: Curves.easeInOutCubic),
  );
  late final Animation<double> _drop = CurvedAnimation(
    parent: _controller,
    curve: const Interval(300 * _ms, 700 * _ms, curve: Curves.easeOutBack),
  );
  late final Animation<double> _cartOut = CurvedAnimation(
    parent: _controller,
    curve: const Interval(700 * _ms, 1100 * _ms, curve: Curves.easeInOutCubic),
  );
  late final Animation<double> _added = CurvedAnimation(
    parent: _controller,
    curve: const Interval(1000 * _ms, 1250 * _ms, curve: Curves.easeOutBack),
  );
  late final Animation<double> _addedFade = CurvedAnimation(
    parent: _controller,
    curve: const Interval(1000 * _ms, 1150 * _ms, curve: Curves.easeOut),
  );

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    _reducedMotion = MediaQuery.disableAnimationsOf(context);
  }

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  Future<void> _tap() async {
    final onAdd = widget.onAdd;
    if (onAdd == null || _phase != _CartButtonPhase.idle) return;
    setState(() => _phase = _CartButtonPhase.pending);
    bool added;
    try {
      added = await onAdd();
    } catch (_) {
      added = false;
    }
    if (!mounted) return;
    if (!added) {
      setState(() => _phase = _CartButtonPhase.idle);
      return;
    }
    HapticFeedback.lightImpact();
    setState(() => _phase = _CartButtonPhase.animating);
    try {
      if (_reducedMotion) {
        // No movement: show the confirmation for the hold, then reset.
        _controller.value = 1100 * _ms;
        await _controller.animateTo(1, duration: AnimatedAddToCartButton.hold);
      } else {
        await _controller.forward(from: 0).orCancel;
      }
    } on TickerCanceled {
      return; // Disposed (navigated away) mid-animation.
    }
    if (!mounted) return;
    _controller.reset();
    setState(() => _phase = _CartButtonPhase.idle);
  }

  @override
  Widget build(BuildContext context) {
    final enabled = widget.onAdd != null;
    final pending = _phase == _CartButtonPhase.pending;
    final animating = _phase == _CartButtonPhase.animating;
    return Semantics(
      button: true,
      enabled: enabled,
      liveRegion: animating,
      label: animating
          ? 'Added to cart'
          : pending
          ? 'Adding to cart'
          : widget.label,
      excludeSemantics: true,
      child: FilledButton(
        key: widget.buttonKey,
        // Busy taps are ignored rather than disabling (no colour flash).
        onPressed: enabled ? _tap : null,
        style: FilledButton.styleFrom(
          backgroundColor: AppColors.primary,
          foregroundColor: AppColors.onPrimary,
          disabledBackgroundColor: AppColors.surfaceMuted,
          disabledForegroundColor: AppColors.textMuted,
          minimumSize: const Size(0, 48),
          padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 12),
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(14),
          ),
        ),
        child: SizedBox(
          width: double.infinity,
          child: Stack(
            alignment: Alignment.center,
            children: [
              AnimatedBuilder(
                animation: _controller,
                builder: (context, child) => Opacity(
                  opacity: animating ? 1 - _labelOut.value : 1,
                  child: child,
                ),
                child: _idleLabel(enabled, pending),
              ),
              if (animating)
                Positioned.fill(
                  child: ClipRect(
                    child: LayoutBuilder(
                      builder: (context, box) => AnimatedBuilder(
                        animation: _controller,
                        builder: (context, _) => _sequence(box),
                      ),
                    ),
                  ),
                ),
            ],
          ),
        ),
      ),
    );
  }

  Widget _idleLabel(bool enabled, bool pending) => Wrap(
    alignment: WrapAlignment.center,
    crossAxisAlignment: WrapCrossAlignment.center,
    spacing: 6,
    runSpacing: 4,
    children: [
      SizedBox(
        width: 18,
        height: 18,
        child: pending
            ? const Padding(
                key: ValueKey('add-to-cart-pending'),
                padding: EdgeInsets.all(2),
                child: CircularProgressIndicator(
                  strokeWidth: 2,
                  color: AppColors.secondary,
                ),
              )
            : Icon(
                LucideIcons.shoppingCart,
                size: 18,
                color: enabled ? AppColors.secondary : AppColors.textMuted,
              ),
      ),
      Text(
        widget.label,
        textAlign: TextAlign.center,
        style: TextStyle(
          fontFamily: 'PlusJakartaSans',
          fontSize: 14,
          fontWeight: FontWeight.w600,
          color: enabled ? AppColors.onPrimary : AppColors.textMuted,
        ),
      ),
    ],
  );

  /// Cart, package and confirmation, positioned from the button's centre.
  Widget _sequence(BoxConstraints box) {
    final width = box.maxWidth;
    const cartSize = 22.0;
    // Cart x: from just outside the left edge to the centre, then out right.
    final startX = -width / 2 - cartSize;
    final endX = width / 2 + cartSize * 1.5;
    final cartX = _controller.value < 700 * _ms
        ? Tween(begin: startX, end: 0.0).transform(_cartIn.value)
        : Tween(begin: 0.0, end: endX).transform(_cartOut.value);
    // Package: falls from above the button into the basket, then rides.
    final dropY = Tween(
      begin: -box.maxHeight / 2 - 12,
      end: -3.0,
    ).transform(_drop.value);
    final showPackage = _controller.value >= 300 * _ms;
    final showCart = _controller.value < 1100 * _ms;

    return Stack(
      alignment: Alignment.center,
      clipBehavior: Clip.hardEdge,
      children: [
        if (showCart)
          Transform.translate(
            offset: Offset(cartX, 1),
            child: const Icon(
              LucideIcons.shoppingCart,
              key: ValueKey('add-to-cart-moving-cart'),
              size: cartSize,
              color: AppColors.secondary,
            ),
          ),
        if (showCart && showPackage)
          Transform.translate(
            offset: Offset(cartX + 2, dropY),
            child: const _Package(),
          ),
        if (_controller.value >= 1000 * _ms)
          FadeTransition(
            opacity: _addedFade,
            child: ScaleTransition(
              scale: Tween(begin: .85, end: 1.0).animate(_added),
              child: Row(
                key: const ValueKey('add-to-cart-added'),
                mainAxisSize: MainAxisSize.min,
                children: [
                  Container(
                    width: 18,
                    height: 18,
                    decoration: const BoxDecoration(
                      shape: BoxShape.circle,
                      color: AppColors.secondary,
                    ),
                    child: const Icon(
                      Icons.check_rounded,
                      size: 14,
                      color: AppColors.onPrimary,
                    ),
                  ),
                  const SizedBox(width: 6),
                  Flexible(
                    child: Text(
                      widget.addedLabel,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: const TextStyle(
                        fontFamily: 'PlusJakartaSans',
                        fontSize: 14,
                        fontWeight: FontWeight.w700,
                        color: AppColors.onPrimary,
                      ),
                    ),
                  ),
                ],
              ),
            ),
          ),
      ],
    );
  }
}

/// A small Pearl White parcel with a Turquoise band.
class _Package extends StatelessWidget {
  const _Package();

  @override
  Widget build(BuildContext context) => Container(
    key: const ValueKey('add-to-cart-package'),
    width: 10,
    height: 9,
    decoration: BoxDecoration(
      color: AppColors.surface,
      borderRadius: BorderRadius.circular(2),
    ),
    alignment: Alignment.center,
    child: Container(width: 2, height: 9, color: AppColors.secondary),
  );
}

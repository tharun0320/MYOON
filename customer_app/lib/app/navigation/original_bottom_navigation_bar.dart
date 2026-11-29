// Directly transferred from frontend/lib/features/home/presentation/screens/main_screen.dart.
// See docs/BOTTOM_NAVIGATION_MIGRATION.md for the limited integration changes.
import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:google_fonts/google_fonts.dart';

import '../../core/theme/app_colors.dart';
import 'customer_tabs.dart';

class OriginalBottomNavigationBar extends StatefulWidget {
  final int currentIndex;
  final ValueChanged<int> onTap;

  const OriginalBottomNavigationBar({
    super.key,
    required this.currentIndex,
    required this.onTap,
    this.activeOrdersCount = 0,
  });
  final int activeOrdersCount;

  @override
  State<OriginalBottomNavigationBar> createState() =>
      _OriginalBottomNavigationBarState();
}

class _OriginalBottomNavigationBarState
    extends State<OriginalBottomNavigationBar>
    with TickerProviderStateMixin {
  late AnimationController _iconPopController;
  late AnimationController _ringController;

  int get activeOrdersCount => widget.activeOrdersCount;
  List<CustomerTab> get tabs => customerTabs;

  @override
  void initState() {
    super.initState();

    _iconPopController = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 180),
    );
    _iconPopController.forward(from: 1.0); // Start fully populated
    _ringController = AnimationController(
      vsync: this,
      duration: const Duration(seconds: 4),
    );
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    if (MediaQuery.disableAnimationsOf(context)) {
      _ringController.stop();
      _ringController.value = 0;
    } else if (!_ringController.isAnimating) {
      _ringController.repeat();
    }
  }

  @override
  void didUpdateWidget(OriginalBottomNavigationBar oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.currentIndex != widget.currentIndex) {
      if (MediaQuery.disableAnimationsOf(context)) {
        _iconPopController.value = 1;
      } else {
        _iconPopController.forward(from: 0.0);
      }
    }
  }

  @override
  void dispose() {
    _iconPopController.dispose();
    _ringController.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final reduceMotion = MediaQuery.disableAnimationsOf(context);
    final scaleAnimSimple = Tween<double>(begin: 0.92, end: 1.0).animate(
      CurvedAnimation(parent: _iconPopController, curve: Curves.easeOutCubic),
    );

    final opacityAnim = Tween<double>(begin: 0.0, end: 1.0).animate(
      CurvedAnimation(parent: _iconPopController, curve: Curves.easeOut),
    );

    return LayoutBuilder(
      builder: (context, constraints) {
        final tabWidth = (constraints.maxWidth - 2) / tabs.length;
        final targetX = tabWidth * widget.currentIndex + tabWidth / 2 - 20;
        return Container(
          height: 70,
          decoration: BoxDecoration(
            color: AppColors.surface,
            borderRadius: BorderRadius.circular(28),
            border: Border.all(color: AppColors.border),
            boxShadow: const [
              BoxShadow(
                color: AppColors.shadowLg,
                blurRadius: 24,
                offset: Offset(0, 8),
              ),
            ],
          ),
          child: Stack(
            clipBehavior: Clip.none,
            children: [
              Row(
                children: List.generate(tabs.length, (index) {
                  final isSelected = index == widget.currentIndex;
                  final isOrders = tabs[index].id == 'orders';

                  return Expanded(
                    child: _TabButton(
                      key: ValueKey('nav-tab-${tabs[index].id}'),
                      label: tabs[index].label,
                      icon: tabs[index].icon,
                      isSelected: isSelected,
                      hasBadge: isOrders && activeOrdersCount > 0,
                      badgeCount: activeOrdersCount,
                      onTap: () => widget.onTap(index),
                    ),
                  );
                }),
              ),

              // Floating Active Indicator
              TweenAnimationBuilder<double>(
                tween: Tween(begin: targetX, end: targetX),
                duration: reduceMotion
                    ? Duration.zero
                    : const Duration(milliseconds: 320),
                curve: Curves.easeOutCubic,
                builder: (context, left, child) =>
                    PositionedDirectional(top: 14, start: left, child: child!),
                child: IgnorePointer(
                  child: Container(
                    key: const ValueKey('active-nav-indicator'),
                    width: 40,
                    height: 40,
                    decoration: const BoxDecoration(
                      shape: BoxShape.circle,
                      boxShadow: [
                        BoxShadow(
                          color: AppColors.primaryShadowMd,
                          blurRadius: 12,
                          offset: Offset(0, 4),
                        ),
                      ],
                    ),
                    child: Stack(
                      clipBehavior: Clip.none,
                      children: [
                        // Gradient Ring
                        Positioned(
                          top: -2,
                          left: -2,
                          right: -2,
                          bottom: -2,
                          child: RotationTransition(
                            key: const ValueKey('active-nav-ring'),
                            turns: _ringController,
                            child: Container(
                              decoration: const BoxDecoration(
                                shape: BoxShape.circle,
                                gradient: SweepGradient(
                                  colors: [
                                    AppColors.primary,
                                    AppColors.primarySoft,
                                    AppColors.secondary,
                                    AppColors.primarySoft,
                                    AppColors.primary,
                                  ],
                                  stops: [0.0, 0.42, 0.58, 0.72, 1.0],
                                  transform: GradientRotation(-math.pi / 2),
                                ),
                              ),
                            ),
                          ),
                        ),

                        // Inner White Surface
                        Positioned.fill(
                          child: Container(
                            decoration: const BoxDecoration(
                              shape: BoxShape.circle,
                              color: AppColors.surface,
                            ),
                          ),
                        ),

                        // Active Icon
                        Positioned.fill(
                          child: Center(
                            child: AnimatedBuilder(
                              animation: _iconPopController,
                              builder: (context, child) {
                                return Opacity(
                                  opacity: opacityAnim.value,
                                  child: Transform.scale(
                                    scale: scaleAnimSimple.value,
                                    child: Icon(
                                      tabs[widget.currentIndex].icon,
                                      key: const ValueKey('active-nav-icon'),
                                      size: 20,
                                      color: AppColors.primary,
                                    ),
                                  ),
                                );
                              },
                            ),
                          ),
                        ),

                        // Active Badge
                        if (tabs[widget.currentIndex].id == 'orders' &&
                            activeOrdersCount > 0)
                          Positioned(
                            top: -2,
                            right: -2,
                            child: _Badge(
                              count: activeOrdersCount,
                              shadowColor: AppColors.primaryShadowLg,
                              blurRadius: 6,
                            ),
                          ),
                      ],
                    ),
                  ),
                ),
              ),
            ],
          ),
        );
      },
    );
  }
}

class _TabButton extends StatefulWidget {
  final String label;
  final IconData icon;
  final bool isSelected;
  final bool hasBadge;
  final int badgeCount;
  final VoidCallback onTap;

  const _TabButton({
    super.key,
    required this.label,
    required this.icon,
    required this.isSelected,
    required this.hasBadge,
    required this.badgeCount,
    required this.onTap,
  });

  @override
  State<_TabButton> createState() => _TabButtonState();
}

class _TabButtonState extends State<_TabButton> {
  bool _isPressed = false;

  @override
  Widget build(BuildContext context) {
    final reduceMotion = MediaQuery.disableAnimationsOf(context);
    return Semantics(
      label: widget.label,
      button: true,
      selected: widget.isSelected,
      onTap: widget.onTap,
      child: ExcludeSemantics(
        child: GestureDetector(
          onTapDown: (_) => setState(() => _isPressed = true),
          onTapUp: (_) {
            setState(() => _isPressed = false);
            widget.onTap();
          },
          onTapCancel: () => setState(() => _isPressed = false),
          behavior: HitTestBehavior.opaque,
          child: AnimatedScale(
            scale: _isPressed && !reduceMotion ? 0.97 : 1.0,
            duration: reduceMotion
                ? Duration.zero
                : const Duration(milliseconds: 160),
            curve: Curves.easeOutCubic,
            child: Container(
              height: 70,
              padding: const EdgeInsets.only(top: 6, bottom: 8),
              child: Column(
                mainAxisAlignment: MainAxisAlignment.center,
                children: [
                  Container(
                    height: 24,
                    margin: const EdgeInsets.only(bottom: 5),
                    child: Stack(
                      clipBehavior: Clip.none,
                      alignment: Alignment.center,
                      children: [
                        AnimatedOpacity(
                          opacity: widget.isSelected ? 0.0 : 1.0,
                          duration: reduceMotion
                              ? Duration.zero
                              : const Duration(milliseconds: 180),
                          curve: Curves.easeOutCubic,
                          child: Icon(
                            widget.icon,
                            size: 20,
                            color: AppColors.textPrimary,
                          ),
                        ),

                        if (!widget.isSelected && widget.hasBadge)
                          Positioned(
                            top: -2,
                            right: -4,
                            child: _Badge(
                              count: widget.badgeCount,
                              shadowColor: AppColors.primaryShadowLg,
                              blurRadius: 4,
                            ),
                          ),
                      ],
                    ),
                  ),

                  AnimatedOpacity(
                    opacity: widget.isSelected ? 0.0 : 1.0,
                    duration: reduceMotion
                        ? Duration.zero
                        : const Duration(milliseconds: 180),
                    curve: Curves.easeOutCubic,
                    child: MediaQuery.withClampedTextScaling(
                      maxScaleFactor: 1.3,
                      child: Text(
                        widget.label,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        textAlign: TextAlign.center,
                        style: GoogleFonts.plusJakartaSans(
                          fontSize: 11,
                          fontWeight: FontWeight.w400,
                          color: AppColors.textPrimary,
                          height: 1.2,
                          letterSpacing: -0.11,
                        ),
                      ),
                    ),
                  ),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }
}

class _Badge extends StatelessWidget {
  final int count;
  final Color shadowColor;
  final double blurRadius;

  const _Badge({
    required this.count,
    required this.shadowColor,
    required this.blurRadius,
  });

  @override
  Widget build(BuildContext context) {
    return Container(
      width: 15,
      height: 15,
      decoration: BoxDecoration(
        color: AppColors.primary,
        shape: BoxShape.circle,
        border: Border.all(color: AppColors.surface, width: 1.5),
        boxShadow: [
          BoxShadow(
            color: shadowColor,
            blurRadius: blurRadius,
            offset: const Offset(0, 2),
          ),
        ],
      ),
      alignment: Alignment.center,
      child: Text(
        count.toString(),
        style: GoogleFonts.plusJakartaSans(
          color: AppColors.surface,
          fontSize: 9,
          fontWeight: FontWeight.w800,
          height: 1.0,
        ),
      ),
    );
  }
}

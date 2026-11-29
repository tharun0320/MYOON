import 'package:flutter/material.dart';
import 'package:google_fonts/google_fonts.dart';

import '../../../../core/widgets/data_provenance_badge.dart';
import '../../../../core/widgets/home_network_media.dart';
import '../../../../core/widgets/press_effect.dart';

import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../providers/home_controller.dart';
import '../providers/home_category_tabs.dart';
import '../../data/models/banner_model.dart';
import '../../data/models/home_metadata.dart';

import '../../../../core/theme/app_colors.dart';

import 'package:lucide_icons_flutter/lucide_icons.dart';

class HomeHero extends ConsumerStatefulWidget {
  const HomeHero({super.key});

  @override
  ConsumerState<HomeHero> createState() => _HomeHeroState();
}

class _HomeHeroState extends ConsumerState<HomeHero> {
  late final PageController _pageController;
  int _activeIndex = 0;

  @override
  void initState() {
    super.initState();
    _pageController = PageController(viewportFraction: 0.92);
  }

  @override
  void dispose() {
    _pageController.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final state = ref.watch(homeControllerProvider);
    final banners = state.banners;
    final reduceMotion = MediaQuery.disableAnimationsOf(context);
    final textScale = MediaQuery.textScalerOf(context).scale(1);
    final heroHeight = 250.0 + ((textScale - 1).clamp(0, 1) * 72);

    if (state.overviewStatus.isLoading && banners.isEmpty) {
      return SizedBox(
        height: heroHeight,
        child: Container(
          margin: const EdgeInsets.only(
            left: 16,
            right: 16,
            top: 6,
            bottom: 32,
          ),
          decoration: BoxDecoration(
            color: AppColors.border,
            borderRadius: BorderRadius.circular(28),
          ),
        ),
      );
    }

    if (banners.isEmpty) {
      return const SizedBox.shrink();
    }

    return Column(
      children: [
        SizedBox(
          height: heroHeight,
          child: PageView.builder(
            controller: _pageController,
            padEnds: false,
            physics: const ClampingScrollPhysics(parent: PageScrollPhysics()),
            onPageChanged: (index) {
              setState(() {
                _activeIndex = index;
              });
            },
            itemCount: banners.length,
            itemBuilder: (context, index) {
              final banner = banners[index];
              return _HeroSlideCard(
                banner: banner,
                isActive: index == _activeIndex,
                reduceMotion: reduceMotion,
                onAction: _bannerAction(banner),
                leftMargin: 16.0,
                rightMargin: 0.0,
              );
            },
          ),
        ),
        const SizedBox(
          height: 4,
        ), // Breathing room between Hero shadow and Pagination
        Row(
          mainAxisAlignment: MainAxisAlignment.center,
          children: List.generate(banners.length, (index) {
            final isActive = index == _activeIndex;
            return AnimatedContainer(
              duration: reduceMotion
                  ? Duration.zero
                  : const Duration(milliseconds: 300),
              curve: Curves.easeOut,
              margin: const EdgeInsets.symmetric(horizontal: 3),
              width: isActive ? 20 : 6,
              height: 6,
              decoration: BoxDecoration(
                color: isActive ? AppColors.primary : AppColors.lavenderBorder,
                borderRadius: BorderRadius.circular(10),
                boxShadow: isActive
                    ? [
                        BoxShadow(
                          color: AppColors.primaryShadowLg,
                          blurRadius: 6,
                          offset: const Offset(0, 2),
                        ),
                      ]
                    : null,
              ),
            );
          }),
        ),
        const SizedBox(height: 12), // Clean separation before Categories
      ],
    );
  }

  VoidCallback? _bannerAction(BannerModel banner) {
    final action = banner.action;
    if (action == null) return null;
    switch (action.type) {
      case HomeBannerActionType.homeCollection:
        final group = action.fashionGroup;
        if (group == null || !homeCategoryTabs.any((tab) => tab.id == group)) {
          return null;
        }
        return () =>
            ref.read(homeControllerProvider.notifier).selectCategory(group);
      case HomeBannerActionType.product:
        final productId = action.productId?.trim();
        if (productId == null || productId.isEmpty) return null;
        return () {
          ScaffoldMessenger.of(context).clearSnackBars();
          ScaffoldMessenger.of(context).showSnackBar(
            SnackBar(
              content: Text(
                'Product details are not available yet',
                style: GoogleFonts.plusJakartaSans(),
              ),
              behavior: SnackBarBehavior.floating,
              duration: const Duration(seconds: 2),
            ),
          );
        };
      case HomeBannerActionType.unknown:
        return null;
    }
  }
}

class _HeroSlideCard extends StatelessWidget {
  final BannerModel banner;
  final bool isActive;
  final bool reduceMotion;
  final VoidCallback? onAction;
  final double leftMargin;
  final double rightMargin;

  const _HeroSlideCard({
    required this.banner,
    required this.isActive,
    required this.reduceMotion,
    required this.onAction,
    required this.leftMargin,
    required this.rightMargin,
  });

  @override
  Widget build(BuildContext context) {
    final title = banner.title;
    final imageUrl = banner.imageUrl;
    final ctaBadgeBg = AppColors.primary;
    final cta = switch (banner.action?.type) {
      HomeBannerActionType.homeCollection => 'Explore',
      HomeBannerActionType.product => 'View item',
      _ => null,
    };
    final bgGradient = const [AppColors.primary, AppColors.primary];
    final animationDuration = reduceMotion
        ? Duration.zero
        : const Duration(milliseconds: 300);

    return Semantics(
      label: 'Promotional Card: $title',
      child: AnimatedScale(
        scale: isActive ? 1.0 : 0.95,
        duration: animationDuration,
        curve: Curves.easeOut,
        child: AnimatedOpacity(
          opacity: isActive ? 1.0 : 0.85,
          duration: animationDuration,
          curve: Curves.easeOut,
          child: AnimatedContainer(
            duration: animationDuration,
            curve: Curves.easeOut,
            margin: const EdgeInsets.only(
              left: 6,
              right: 6,
              top: 6,
              bottom: 32,
            ),
            decoration: BoxDecoration(
              borderRadius: BorderRadius.circular(28),
              gradient: LinearGradient(
                colors: bgGradient,
                begin: Alignment.topLeft,
                end: Alignment.bottomRight,
              ),
              boxShadow: isActive
                  ? [
                      const BoxShadow(
                        color: AppColors.shadowMd,
                        blurRadius: 24,
                        offset: Offset(0, 8),
                        spreadRadius: -4,
                      ),
                    ]
                  : [
                      const BoxShadow(
                        color: AppColors.shadowXs,
                        blurRadius: 8,
                        offset: Offset(0, 2),
                        spreadRadius: -2,
                      ),
                    ],
            ),
            child: LayoutBuilder(
              builder: (context, constraints) {
                return ClipRRect(
                  borderRadius: BorderRadius.circular(28),
                  child: Stack(
                    children: [
                      // Subtle Wave Background
                      Positioned.fill(
                        child: CustomPaint(painter: _WavePainter()),
                      ),
                      // Right Side Model Image
                      Positioned(
                        right: -4,
                        bottom: -2,
                        height: constraints.maxHeight * 1.05,
                        width: constraints.maxWidth * 0.46,
                        child: ShaderMask(
                          shaderCallback: (rect) {
                            return const LinearGradient(
                              colors: [Colors.transparent, Colors.black],
                              stops: [0.0, 0.22],
                              begin: Alignment.centerLeft,
                              end: Alignment.centerRight,
                            ).createShader(rect);
                          },
                          blendMode: BlendMode.dstIn,
                          child: HomeNetworkMedia(
                            url: imageUrl,
                            semanticLabel: title,
                            fallbackLabel: 'Banner unavailable',
                            fallbackIcon: LucideIcons.image,
                            fit: BoxFit.cover,
                            alignment: Alignment.topCenter,
                          ),
                        ),
                      ),
                      // Left Side Content Container
                      Positioned(
                        left: 0,
                        top: 0,
                        bottom: 0,
                        width: constraints.maxWidth * 0.54,
                        child: Padding(
                          padding: const EdgeInsets.only(
                            left: 18,
                            right: 8,
                            top: 20,
                            bottom: 20,
                          ),
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            mainAxisAlignment: MainAxisAlignment.center,
                            children: [
                              if (banner.isDemoData) ...[
                                const Align(
                                  alignment: Alignment.centerLeft,
                                  child: DataProvenanceBadge(),
                                ),
                                const SizedBox(height: 8),
                              ],
                              // Headline
                              ConstrainedBox(
                                constraints: const BoxConstraints(
                                  maxWidth: 170,
                                ),
                                child: Text(
                                  title,
                                  style: GoogleFonts.plusJakartaSans(
                                    fontSize: 18,
                                    fontWeight: FontWeight.w700,
                                    color: Colors.white,
                                    height: 1.22,
                                    letterSpacing: -0.45,
                                  ),
                                  maxLines: 3,
                                  overflow: TextOverflow.ellipsis,
                                ),
                              ),
                              const Spacer(),
                              // CTA Pill Button
                              if (cta != null && onAction != null)
                                Align(
                                  alignment: Alignment.centerLeft,
                                  child: Semantics(
                                    button: true,
                                    label: cta,
                                    child: PressEffect(
                                      onTap: onAction!,
                                      child: Container(
                                        padding: const EdgeInsets.only(
                                          left: 14,
                                          right: 5,
                                          top: 5,
                                          bottom: 5,
                                        ),
                                        decoration: BoxDecoration(
                                          color: AppColors.primary,
                                          borderRadius: BorderRadius.circular(
                                            9999,
                                          ),
                                          boxShadow: const [
                                            BoxShadow(
                                              color: Color.fromRGBO(
                                                9,
                                                13,
                                                22,
                                                0.35,
                                              ),
                                              blurRadius: 12,
                                              offset: Offset(0, 4),
                                            ),
                                          ],
                                        ),
                                        child: FittedBox(
                                          fit: BoxFit.scaleDown,
                                          alignment: Alignment.centerLeft,
                                          child: Row(
                                            mainAxisSize: MainAxisSize.min,
                                            children: [
                                              Text(
                                                cta,
                                                style:
                                                    GoogleFonts.plusJakartaSans(
                                                      fontSize: 12,
                                                      fontWeight:
                                                          FontWeight.w600,
                                                      color: Colors.white,
                                                      letterSpacing: 0.12,
                                                      height: 1.0,
                                                    ),
                                              ),
                                              const SizedBox(width: 8),
                                              Container(
                                                width: 24,
                                                height: 24,
                                                decoration: BoxDecoration(
                                                  color: ctaBadgeBg,
                                                  shape: BoxShape.circle,
                                                ),
                                                child: const Icon(
                                                  LucideIcons.arrowUpRight,
                                                  size: 14,
                                                  color: Colors.white,
                                                ),
                                              ),
                                            ],
                                          ),
                                        ),
                                      ),
                                    ),
                                  ),
                                ),
                            ],
                          ),
                        ),
                      ),
                    ],
                  ),
                );
              },
            ),
          ),
        ),
      ),
    );
  }
}

class _WavePainter extends CustomPainter {
  @override
  void paint(Canvas canvas, Size size) {
    final paint = Paint()
      ..color = Colors.white
          .withAlpha(31) // ~0.12 * 255
      ..style = PaintingStyle.fill;

    final path1 = Path()
      ..moveTo(-50, 100)
      ..cubicTo(50, 160, 150, 40, 250, 120)
      ..cubicTo(350, 200, 450, 60, 550, 140)
      ..lineTo(550, 250)
      ..lineTo(-50, 250)
      ..close();

    final path2 = Path()
      ..moveTo(-50, 60)
      ..cubicTo(80, 140, 180, 20, 280, 100)
      ..cubicTo(380, 180, 480, 40, 580, 120)
      ..lineTo(580, 250)
      ..lineTo(-50, 250)
      ..close();

    final scaleX = size.width / 400;
    final scaleY = size.height / 200;
    canvas.save();
    canvas.scale(scaleX, scaleY);
    canvas.drawPath(path1, paint);
    canvas.drawPath(path2, paint);
    canvas.restore();
  }

  @override
  bool shouldRepaint(covariant CustomPainter oldDelegate) => false;
}

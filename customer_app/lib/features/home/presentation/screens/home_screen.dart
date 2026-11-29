import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:google_fonts/google_fonts.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';

import '../../../../core/models/product_card_data.dart';
import '../../../../core/theme/app_colors.dart';
import '../../../../core/errors/app_error.dart';
import '../../../../core/widgets/app_search_bar.dart';
import '../../../../core/widgets/feedback/app_feedback.dart';
import '../../../../core/widgets/feedback/shimmer_box.dart';
import '../../../../core/widgets/product_card.dart';
import '../../../../core/widgets/store_card.dart';
import '../../../../core/widgets/press_effect.dart';
import '../../../dev_tools/dev_failure_controls.dart';
import '../providers/home_controller.dart';
import '../providers/home_state.dart';
import '../widgets/home_categories.dart';
import '../widgets/home_header.dart';
import '../widgets/home_hero.dart';
import '../widgets/home_content_transition.dart';
import '../../../wishlist/presentation/providers/wishlist_provider.dart';
import '../../../location/presentation/controllers/location_controller.dart';
import '../../../location/presentation/controllers/location_state.dart';
import '../../../../core/theme/app_dimensions.dart';
import '../../../../core/theme/app_typography.dart';
import '../../../../core/widgets/category_pill_selector.dart';

class HomeScreen extends ConsumerStatefulWidget {
  const HomeScreen({
    super.key,
    this.onOpenFeature,
    this.onOpenStore,
    this.onOpenCategory,
    this.onOpenSearch,
    this.onOpenProduct,
    this.onOpenNearbyProducts,
    this.onOpenNearbyStores,
    this.onOpenWishlist,
  });

  final ValueChanged<String>? onOpenFeature;
  final ValueChanged<String>? onOpenStore;
  final ValueChanged<String>? onOpenCategory;
  final VoidCallback? onOpenSearch;
  final ValueChanged<String>? onOpenProduct;
  final VoidCallback? onOpenNearbyProducts;
  final VoidCallback? onOpenNearbyStores;
  final VoidCallback? onOpenWishlist;

  @override
  ConsumerState<HomeScreen> createState() => _HomeScreenState();
}

class _HomeScreenState extends ConsumerState<HomeScreen> {
  @override
  Widget build(BuildContext context) {
    final blockingError = ref.watch(
      homeControllerProvider.select((s) => s.blockingError),
    );
    final isOffline = ref.watch(
      homeControllerProvider.select((s) => s.isOffline),
    );
    ref.listen<HomeState>(homeControllerProvider, _onHomeStateChanged);
    final locationState = ref.watch(locationControllerProvider);
    final hasLocation =
        locationState is LocationSelected || locationState is LocationResolved;

    return Scaffold(
      backgroundColor: AppColors.background,
      floatingActionButton: DevFailureControls.enabled
          ? const DevFailureButton()
          : null,
      body: SafeArea(
        child: blockingError != null
            ? AppFullScreenError(
                error: blockingError,
                onRetry: () =>
                    ref.read(homeControllerProvider.notifier).refresh(),
                onSignIn: _signIn,
              )
            : RefreshIndicator(
                onRefresh: () =>
                    ref.read(homeControllerProvider.notifier).refresh(),
                color: AppColors.primary,
                child: SingleChildScrollView(
                  physics: const AlwaysScrollableScrollPhysics(),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      HomeHeader(onOpenWishlist: widget.onOpenWishlist),
                      const SizedBox(height: AppSpacing.sm),
                      if (isOffline)
                        Padding(
                          padding: const EdgeInsets.fromLTRB(
                            AppSpacing.screen,
                            0,
                            AppSpacing.screen,
                            AppSpacing.sm,
                          ),
                          child: AppOfflineNotice(
                            onRetry: () => ref
                                .read(homeControllerProvider.notifier)
                                .refresh(),
                          ),
                        ),
                      Padding(
                        padding: const EdgeInsets.symmetric(horizontal: 16),
                        child: AppSearchBar(
                          value: '',
                          readOnly: true,
                          onTap: () {
                            if (widget.onOpenSearch != null) {
                              widget.onOpenSearch!();
                            } else {
                              _showUnavailable(context, 'Search');
                            }
                          },
                          placeholder: 'Search stores, brands & styles...',
                        ),
                      ),
                      const SizedBox(height: AppSpacing.md),
                      Padding(
                        padding: const EdgeInsets.symmetric(horizontal: 16),
                        child: const HomeHero(),
                      ),
                      // HomeHero already ends 12 dp below its dots; with this
                      // 8 dp the dots sit 20 dp above the Categories heading.
                      const SizedBox(height: AppSpacing.xs),
                      HomeCategories(onOpenCategory: widget.onOpenCategory),
                      // The pill row adds tap slack and shadow room below.
                      const SizedBox(
                        height:
                            AppSpacing.section -
                            CategoryPillSelector.bottomSpace,
                      ),
                      _buildSectionHeader('Nearby Stores', 'See all', () {
                        if (widget.onOpenNearbyStores != null) {
                          widget.onOpenNearbyStores!();
                        } else {
                          _showUnavailable(context, 'Nearby stores');
                        }
                      }),
                      Consumer(
                        builder: (context, ref, child) {
                          final state = ref.watch(homeControllerProvider);
                          final stores = state.filteredStores;
                          return HomeContentTransition(
                            identity: (
                              state.selectedCategoryId,
                              state.storesStatus.isLoading && stores.isEmpty,
                              stores.isEmpty,
                              state.storesStatus.error,
                            ),
                            child: _buildStoresCarousel(
                              stores,
                              state.storesStatus.isLoading,
                              hasLocation,
                              state.storesStatus.error,
                            ),
                          );
                        },
                      ),
                      const SizedBox(height: AppSpacing.section),
                      _buildSectionHeader(
                        hasLocation ? 'Nearby Products' : 'New Arrivals',
                        'See all',
                        () {
                          if (widget.onOpenNearbyProducts != null) {
                            widget.onOpenNearbyProducts!();
                          } else {
                            _showUnavailable(context, 'Product search');
                          }
                        },
                      ),
                      Consumer(
                        builder: (context, ref, child) {
                          final state = ref.watch(homeControllerProvider);
                          final products = state.filteredProducts;
                          return HomeContentTransition(
                            identity: (
                              state.selectedCategoryId,
                              state.productsStatus.isLoading &&
                                  products.isEmpty,
                              products.isEmpty,
                              state.productsStatus.error,
                            ),
                            child: _buildProductsGrid(
                              products,
                              state.productsStatus.isLoading,
                              state.productsStatus.error,
                            ),
                          );
                        },
                      ),
                      const SizedBox(height: AppSpacing.section),
                    ],
                  ),
                ),
              ),
      ),
    );
  }

  void _onHomeStateChanged(HomeState? previous, HomeState next) {
    if (next.isSessionExpired && !(previous?.isSessionExpired ?? false)) {
      showSessionExpiredPrompt(context, onSignIn: _signIn);
    }
    if (next.hasStaleContent && !(previous?.hasStaleContent ?? false)) {
      showAppErrorNotice(context, 'Couldn’t refresh. Showing earlier results.');
    }
  }

  void _signIn() => GoRouter.maybeOf(context)?.go('/login');

  /// Inline failure for one section; the rest of Home keeps working.
  Widget _buildSectionError(
    String sectionName,
    AppError error,
    HomeSection section,
  ) => Padding(
    padding: const EdgeInsets.symmetric(horizontal: 16),
    child: AppSectionError(
      sectionName: sectionName,
      error: error,
      onRetry: () =>
          ref.read(homeControllerProvider.notifier).retrySection(section),
      onSignIn: _signIn,
    ),
  );

  Widget _buildStaleNotice(HomeSection section) => Padding(
    padding: const EdgeInsets.fromLTRB(16, 0, 16, 10),
    child: AppStaleContentNotice(
      onRetry: () =>
          ref.read(homeControllerProvider.notifier).retrySection(section),
    ),
  );

  Widget _buildSectionHeader(
    String title,
    String action,
    VoidCallback onAction,
  ) {
    return Padding(
      padding: const EdgeInsets.only(
        left: AppSpacing.screen,
        right: AppSpacing.screen,
        bottom: AppSpacing.heading - AppSpacing.xxs,
      ),
      child: Row(
        mainAxisAlignment: MainAxisAlignment.spaceBetween,
        children: [
          Expanded(child: Text(title, style: AppTypography.sectionHeading)),
          Semantics(
            button: true,
            label: '$action $title',
            child: PressEffect(
              scale: 0.97,
              onTap: onAction,
              // 48 dp target; the visual row stays compact and right-aligned.
              child: ConstrainedBox(
                constraints: const BoxConstraints(
                  minHeight: AppSpacing.minTapTarget,
                  minWidth: AppSpacing.minTapTarget,
                ),
                child: Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Text(
                      action,
                      style: AppTypography.bodyEmphasized.copyWith(
                        color: AppColors.secondaryDark,
                      ),
                    ),
                    const SizedBox(width: AppSpacing.xxs),
                    const Icon(
                      LucideIcons.arrowRight,
                      size: AppIconSize.sm,
                      color: AppColors.secondary,
                    ),
                  ],
                ),
              ),
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildStoresCarousel(
    List stores,
    bool isLoading,
    bool hasLocation,
    AppError? error,
  ) {
    // Rectangular cards span the content width less a 24 dp peek of the
    // next card, so the carousel still reads as scrollable.
    final cardWidth = (MediaQuery.sizeOf(context).width - 56).clamp(
      260.0,
      560.0,
    );
    if (isLoading && stores.isEmpty) {
      return LoadingSemantics(
        label: 'Loading nearby stores',
        child: SizedBox(
          height: 262,
          child: ListView.separated(
            padding: const EdgeInsets.only(left: 16, right: 16, bottom: 14),
            scrollDirection: Axis.horizontal,
            itemCount: 4,
            // Approved boutique carousel gap (102 dp peek on 412 dp); kept as is.
            separatorBuilder: (context, index) => const SizedBox(width: 14),
            itemBuilder: (context, index) {
              return _buildStoreSkeleton(cardWidth);
            },
          ),
        ),
      );
    }
    if (error != null && stores.isEmpty) {
      return _buildSectionError('nearby stores', error, HomeSection.stores);
    }
    if (stores.isEmpty) {
      return _buildEmptyState(
        hasLocation
            ? 'No stores found nearby.'
            : 'Choose a shopping location to see nearby stores.',
      );
    }
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        if (error != null) _buildStaleNotice(HomeSection.stores),
        SingleChildScrollView(
          key: const ValueKey('home-stores-carousel'),
          scrollDirection: Axis.horizontal,
          // Room below for the cards' soft shadow.
          padding: const EdgeInsets.only(left: 16, right: 16, bottom: 14),
          // Equal heights when one address wraps to a second line.
          child: IntrinsicHeight(
            child: Row(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                for (int index = 0; index < stores.length; index++) ...[
                  if (index > 0) const SizedBox(width: 14),
                  StoreCard(
                    store: stores[index],
                    width: cardWidth,
                    onTap: () {
                      if (widget.onOpenStore != null) {
                        widget.onOpenStore!(stores[index].id as String);
                      } else {
                        _showUnavailable(context, 'Store catalog');
                      }
                    },
                  ),
                ],
              ],
            ),
          ),
        ),
      ],
    );
  }

  Widget _buildStoreSkeleton(double width) {
    return Container(
      width: width,
      decoration: BoxDecoration(
        color: AppColors.surface,
        borderRadius: BorderRadius.circular(AppRadius.xl),
        border: Border.all(color: AppColors.border),
      ),
      // Mirrors StoreCard: inset photo, category row, name and address.
      child: const Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Padding(
            padding: EdgeInsets.fromLTRB(6, 6, 6, 0),
            child: ShimmerBox(height: 140, borderRadius: 18),
          ),
          Padding(
            padding: EdgeInsets.fromLTRB(14, 26, 14, 14),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                ShimmerBox(width: 150, height: 12, borderRadius: 4),
                SizedBox(height: 8),
                ShimmerBox(width: 200, height: 20, borderRadius: 4),
                SizedBox(height: 6),
                ShimmerBox(width: 170, height: 14, borderRadius: 4),
              ],
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildProductsGrid(List products, bool isLoading, AppError? error) {
    if (isLoading && products.isEmpty) {
      return LoadingSemantics(
        label: 'Loading products',
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: 16),
          child: Column(
            children: [
              Row(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Expanded(child: _buildProductSkeleton()),
                  const SizedBox(width: 12),
                  Expanded(child: _buildProductSkeleton()),
                ],
              ),
              const SizedBox(height: 12),
              Row(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Expanded(child: _buildProductSkeleton()),
                  const SizedBox(width: 12),
                  Expanded(child: _buildProductSkeleton()),
                ],
              ),
            ],
          ),
        ),
      );
    }
    if (error != null && products.isEmpty) {
      return _buildSectionError('products', error, HomeSection.products);
    }
    if (products.isEmpty) {
      return _buildEmptyState('No products available right now.');
    }
    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 16),
      child: Column(
        children: [
          if (error != null)
            Padding(
              padding: const EdgeInsets.only(bottom: 10),
              child: AppStaleContentNotice(
                onRetry: () => ref
                    .read(homeControllerProvider.notifier)
                    .retrySection(HomeSection.products),
              ),
            ),
          for (int i = 0; i < products.length; i += 2)
            Padding(
              padding: EdgeInsets.only(
                bottom: i + 2 < products.length ? 12 : 0,
              ),
              child: Row(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Expanded(
                    child: ProductCard(
                      data: ProductCardData.fromCatalog(products[i]),
                      onTap: () {
                        if (widget.onOpenProduct != null) {
                          widget.onOpenProduct!(products[i].id);
                        } else {
                          _showUnavailable(context, 'Product details');
                        }
                      },
                      onFavoriteToggle: () {
                        ref
                            .read(wishlistProvider.notifier)
                            .toggleWishlist(
                              products[i].id,
                              onError: (msg) {
                                ScaffoldMessenger.of(context).clearSnackBars();
                                ScaffoldMessenger.of(context).showSnackBar(
                                  SnackBar(
                                    content: Text(
                                      msg,
                                      style: GoogleFonts.plusJakartaSans(),
                                    ),
                                  ),
                                );
                              },
                            );
                      },
                    ),
                  ),
                  const SizedBox(width: 12),
                  Expanded(
                    child: i + 1 < products.length
                        ? ProductCard(
                            data: ProductCardData.fromCatalog(products[i + 1]),
                            onTap: () {
                              if (widget.onOpenProduct != null) {
                                widget.onOpenProduct!(products[i + 1].id);
                              } else {
                                _showUnavailable(context, 'Product details');
                              }
                            },
                            onFavoriteToggle: () {
                              ref
                                  .read(wishlistProvider.notifier)
                                  .toggleWishlist(
                                    products[i + 1].id,
                                    onError: (msg) {
                                      ScaffoldMessenger.of(context)
                                          .clearSnackBars();
                                      ScaffoldMessenger.of(
                                        context,
                                      ).showSnackBar(
                                        SnackBar(
                                          content: Text(
                                            msg,
                                            style:
                                                GoogleFonts.plusJakartaSans(),
                                          ),
                                        ),
                                      );
                                    },
                                  );
                            },
                          )
                        : const SizedBox(),
                  ),
                ],
              ),
            ),
        ],
      ),
    );
  }

  Widget _buildProductSkeleton() {
    return Container(
      decoration: BoxDecoration(
        color: AppColors.surface,
        borderRadius: BorderRadius.circular(16),
        border: Border.all(color: AppColors.divider),
      ),
      clipBehavior: Clip.antiAlias,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          const ShimmerBox(height: 185, borderRadius: 0),
          Padding(
            padding: const EdgeInsets.all(8),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              mainAxisSize: MainAxisSize.min,
              children: [
                const ShimmerBox(width: 60, height: 10, borderRadius: 4),
                const SizedBox(height: 4),
                const ShimmerBox(width: 120, height: 14, borderRadius: 4),
                const SizedBox(height: 10),
                const ShimmerBox(width: 50, height: 14, borderRadius: 4),
                const SizedBox(height: 6),
                const ShimmerBox(width: 80, height: 12, borderRadius: 4),
                const SizedBox(height: 6),
                const ShimmerBox(width: 100, height: 12, borderRadius: 4),
              ],
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildEmptyState(String message) {
    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 16),
      child: AppEmptyState(message: message),
    );
  }

  void _showUnavailable(BuildContext context, String feature) {
    if (widget.onOpenFeature != null) {
      widget.onOpenFeature!(feature);
      return;
    }
    ScaffoldMessenger.of(context).clearSnackBars();
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(
        content: Text(
          '$feature is not available yet',
          style: GoogleFonts.plusJakartaSans(),
        ),
        behavior: SnackBarBehavior.floating,
        duration: const Duration(seconds: 2),
      ),
    );
  }
}

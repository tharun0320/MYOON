import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';

import '../../../../core/errors/app_error.dart';
import '../../../../core/models/product_card_data.dart';
import '../../../../core/theme/app_colors.dart';
import '../../../../core/widgets/feedback/app_feedback.dart';
import '../../../../core/widgets/feedback/shimmer_box.dart';
import '../../../wishlist/presentation/providers/wishlist_provider.dart';
import '../../../cart/presentation/providers/cart_controller.dart';
import '../../../cart/presentation/cart_navigation.dart';
import '../../../search/presentation/providers/search_providers.dart';
import '../../../search/presentation/screens/search_screen.dart';
import '../../domain/models/product_details.dart';
import '../../data/fixtures/catalog_product_details_fixtures.dart';
import '../providers/product_providers.dart';
import '../providers/product_selection_controller.dart';
import '../widgets/product_details_style.dart';
import '../widgets/product_gallery.dart';
import '../widgets/product_information.dart';
import '../widgets/product_shopping_actions.dart';
import '../widgets/product_variant_selectors.dart';

class ProductDetailsScreen extends ConsumerStatefulWidget {
  const ProductDetailsScreen({super.key, required this.productId});
  final String productId;

  /// Where an "Explore Similar Styles" tag leads. The product's category tag
  /// opens Search with the structured category filter (by stable ID); other
  /// tags, such as the sub-category, search their text.
  static String tagLocation(ProductDetails details, String tag) {
    final product = details.product;
    final categoryId = SearchScreen.validCategoryId(product.categoryId);
    if (categoryId != null &&
        tag.trim().toLowerCase() == product.category.trim().toLowerCase()) {
      return Uri(
        path: '/search',
        queryParameters: {
          'categoryId': categoryId,
          'categoryName': product.category.trim(),
        },
      ).toString();
    }
    return Uri(
      path: '/search',
      queryParameters: {'q': tag, 'from': 'product-tag'},
    ).toString();
  }

  @override
  ConsumerState<ProductDetailsScreen> createState() =>
      _ProductDetailsScreenState();
}

class _ProductDetailsScreenState extends ConsumerState<ProductDetailsScreen> {
  double ratio = .8;
  int _demoCartCount = 0;
  bool _demoSaved = false;

  /// True once the gallery has collapsed into the solid app bar.
  final ValueNotifier<bool> _collapsed = ValueNotifier(false);

  @override
  void dispose() {
    _collapsed.dispose();
    super.dispose();
  }

  void back() {
    if (context.canPop()) {
      context.pop();
    } else {
      context.go('/home');
    }
  }

  void notice(String text) => ScaffoldMessenger.of(context)
    ..clearSnackBars()
    ..showSnackBar(
      SnackBar(content: Text(text), behavior: SnackBarBehavior.floating),
    );

  @override
  Widget build(BuildContext context) {
    final data = ref.watch(productDetailsProvider(widget.productId));
    return data.when(
      loading: () => _status(
        child: const LoadingSemantics(
          label: 'Loading product',
          child: CircularProgressIndicator(color: AppColors.primary),
        ),
      ),
      error: (error, stack) => _status(
        child: AppFullScreenError(
          error: AppError.from(error),
          onRetry: () =>
              ref.invalidate(productDetailsProvider(widget.productId)),
        ),
      ),
      data: (details) =>
          details == null ? _status(child: _notFound()) : _content(details),
    );
  }

  /// Loading, error and not-found share the MYOON header: a floating
  /// circular Back control and a Chocolate title on the page background.
  Widget _status({required Widget child}) => Scaffold(
    backgroundColor: AppColors.background,
    body: SafeArea(
      child: Column(
        children: [
          Padding(
            padding: const EdgeInsets.fromLTRB(12, 8, 16, 8),
            child: Row(
              children: [
                _floating('Back', LucideIcons.arrowLeft, back),
                const SizedBox(width: 8),
                Expanded(
                  child: Text(
                    'Product Details',
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: ProductDetailsStyle.text(
                      18,
                      weight: FontWeight.w700,
                    ),
                  ),
                ),
              ],
            ),
          ),
          Expanded(child: Center(child: child)),
        ],
      ),
    ),
  );

  Widget _notFound() => SingleChildScrollView(
    key: const ValueKey('product-not-found'),
    padding: const EdgeInsets.all(32),
    child: Column(
      mainAxisSize: MainAxisSize.min,
      children: [
        Container(
          width: 72,
          height: 72,
          decoration: const BoxDecoration(
            shape: BoxShape.circle,
            color: AppColors.lavenderTint,
          ),
          child: const Icon(
            LucideIcons.packageSearch,
            size: 32,
            color: AppColors.secondary,
          ),
        ),
        const SizedBox(height: 16),
        Text(
          'Product not found',
          textAlign: TextAlign.center,
          style: ProductDetailsStyle.text(18, weight: FontWeight.w700),
        ),
        const SizedBox(height: 6),
        Text(
          'It may have been removed or is no longer available.',
          textAlign: TextAlign.center,
          style: ProductDetailsStyle.text(13.5, color: AppColors.slate),
        ),
        const SizedBox(height: 20),
        FilledButton(
          onPressed: back,
          style: FilledButton.styleFrom(
            backgroundColor: AppColors.primary,
            foregroundColor: AppColors.onPrimary,
            minimumSize: const Size(160, 48),
            shape: RoundedRectangleBorder(
              borderRadius: BorderRadius.circular(14),
            ),
          ),
          child: const Text('Go back'),
        ),
      ],
    ),
  );

  Widget _content(ProductDetails details) {
    final completeDemo =
        CatalogProductDetailsFixtures.completePreviewEnabled &&
        widget.productId == CatalogProductDetailsFixtures.completePreviewId;
    final selection = ref.watch(productSelectionProvider(widget.productId));
    final controller = ref.read(
      productSelectionProvider(widget.productId).notifier,
    );
    // Offer a valid size/color once (preview or real variant data only).
    if (selection.size == null &&
        selection.color == null &&
        selection.variantId == null) {
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (mounted) controller.applyDefaults(details);
      });
    }
    final variant = controller.selectedVariant(details);
    final listing = variant?.money == null
        ? details.listing
        : ProductCardData.fromMoney(
            details.product,
            money: variant!.money,
            availability: variant.availability,
          );
    final isSaved = completeDemo
        ? _demoSaved
        : ref.watch(wishlistProvider).contains(details.product.id);
    // A selected color with no purchasable size disables purchase too.
    final selectedColorSoldOut =
        selection.color != null &&
        details.effectiveColors.isNotEmpty &&
        !details.isColorAvailable(selection.color!);
    final unavailable = details.variants.isNotEmpty
        ? details.variants.every((v) => v.isUnavailable) || selectedColorSoldOut
        : details.listing.availability == ProductCardAvailability.outOfStock ||
              details.listing.availability ==
                  ProductCardAvailability.unavailable;

    final activeImages = details.imagesForColor(selection.color);
    final size = MediaQuery.sizeOf(context);
    final topInset = MediaQuery.paddingOf(context).top;
    final galleryHeight = math.min(
      size.width / ratio,
      math.max(160.0, size.height * .60),
    );
    const toolbarHeight = 64.0;

    /// Returns true only when an item was really added to the session cart,
    /// which is what lets the button play its success animation.
    Future<bool> action(ProductAction action) async {
      final validation = controller.attempt(details, action);
      if (action == ProductAction.buyNow ||
          validation != ProductActionFeedback.cartUnavailable) {
        notice(ProductDetailsStyle.feedback(validation));
        return false;
      }
      if (completeDemo) {
        setState(() => _demoCartCount++);
        notice('Added to this demo session');
        return true;
      }
      final result = await ref
          .read(cartControllerProvider.notifier)
          .add(
            details.product.id,
            CartOptions(
              size: selection.size,
              color: selection.color,
              variantId: selection.variantId,
            ),
          );
      if (mounted) notice(result.message);
      return result.changed;
    }

    return Scaffold(
      backgroundColor: AppColors.background,
      bottomNavigationBar: ProductShoppingActions(
        money: listing.money,
        disabled: unavailable,
        localCartPreview: true,
        onAdd: () => action(ProductAction.addToCart),
        onBuy: () => action(ProductAction.buyNow),
        buyPreviewKey: ValueKey((
          widget.productId,
          selection.size,
          selection.color,
          selection.variantId,
        )),
        onBuyPreview: completeDemo
            ? () {
                final feedback = controller.attempt(
                  details,
                  ProductAction.buyNow,
                );
                if (feedback != ProductActionFeedback.checkoutUnavailable) {
                  notice(ProductDetailsStyle.feedback(feedback));
                  return false;
                }
                if (listing.money == null) {
                  notice('Price unavailable for this product option.');
                  return false;
                }
                // Forward motion only: no order, payment or success state.
                notice(
                  'Checkout is coming soon. Nothing was ordered or charged.',
                );
                return true;
              }
            : null,
      ),
      body: NotificationListener<ScrollNotification>(
        onNotification: (n) {
          if (n.depth == 0 && n.metrics.axis == Axis.vertical) {
            _collapsed.value =
                n.metrics.pixels >= galleryHeight - toolbarHeight - 4;
          }
          return false;
        },
        child: CustomScrollView(
          key: PageStorageKey('product-scroll-${details.product.id}'),
          slivers: [
            ValueListenableBuilder<bool>(
              valueListenable: _collapsed,
              builder: (context, collapsed, _) => SliverAppBar(
                pinned: true,
                expandedHeight: galleryHeight,
                toolbarHeight: toolbarHeight,
                // Solid Pearl White bar once the gallery has collapsed, so
                // content never scrolls underneath the floating controls.
                backgroundColor: AppColors.surface,
                surfaceTintColor: Colors.transparent,
                elevation: 0,
                scrolledUnderElevation: 0,
                shape: collapsed
                    ? const Border(bottom: BorderSide(color: AppColors.border))
                    : null,
                leadingWidth: 64,
                leading: Padding(
                  padding: const EdgeInsets.only(left: 12),
                  child: _floating(
                    'Back',
                    LucideIcons.arrowLeft,
                    back,
                    flat: collapsed,
                  ),
                ),
                titleSpacing: 4,
                // Hidden (and silent to screen readers) until collapsed.
                title: AnimatedOpacity(
                  opacity: collapsed ? 1 : 0,
                  duration: ProductDetailsStyle.motion(context),
                  child: collapsed
                      ? Text(
                          details.product.name,
                          key: const ValueKey('product-app-bar-title'),
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: ProductDetailsStyle.text(
                            16,
                            weight: FontWeight.w700,
                          ),
                        )
                      : const SizedBox.shrink(),
                ),
                actions: [
                  _floating('Copy product path', LucideIcons.share2, () async {
                    await Clipboard.setData(
                      ClipboardData(
                        text:
                            '/product/${Uri.encodeComponent(details.product.id)}',
                      ),
                    );
                    if (mounted) notice('Product path copied');
                  }, flat: collapsed),
                  const SizedBox(width: 6),
                  _floating(
                    isSaved ? 'Remove from wishlist' : 'Add to wishlist',
                    isSaved ? Icons.favorite_rounded : LucideIcons.heart,
                    () {
                      if (completeDemo) {
                        setState(() => _demoSaved = !_demoSaved);
                        return;
                      }
                      ref
                          .read(wishlistProvider.notifier)
                          .toggleWishlist(details.product.id, onError: notice);
                    },
                    key: ValueKey(
                      isSaved ? 'product-wishlist-saved' : 'product-wishlist',
                    ),
                    flat: collapsed,
                  ),
                  const SizedBox(width: 6),
                  _floating(
                    'Shopping cart',
                    LucideIcons.shoppingCart,
                    () => completeDemo
                        ? notice(
                            'Demo cart · $_demoCartCount added this session',
                          )
                        : openCartPreview(context),
                    count: completeDemo
                        ? _demoCartCount
                        : ref.watch(cartTotalQuantityProvider),
                    flat: collapsed,
                  ),
                  const SizedBox(width: 12),
                ],
                flexibleSpace: FlexibleSpaceBar(
                  collapseMode: CollapseMode.pin,
                  // Full-width cover below the status bar. Zoom uses contain.
                  background: Padding(
                    padding: EdgeInsets.only(top: topInset),
                    child: ProductGallery(
                      key: ValueKey(
                        'gallery-${details.product.id}-${selection.color ?? 'default'}',
                      ),
                      images: activeImages,
                      productName: details.product.name,
                      onAspectRatio: (value) {
                        if (mounted && ratio != value) {
                          setState(() => ratio = value);
                        }
                      },
                    ),
                  ),
                ),
              ),
            ),
            SliverPadding(
              padding: const EdgeInsets.fromLTRB(16, 12, 16, 24),
              sliver: SliverList.list(
                children: [
                  ProductSummary(
                    listing: listing,
                    rating: productRatingOf(details),
                  ),
                  // One concise indicator, only for authored preview data.
                  if (details.isDemoData) ...[
                    const SizedBox(height: 12),
                    ProductPreviewNote(completeDemo: completeDemo),
                  ],
                  const SizedBox(height: 18),
                  ProductVariantSelectors(
                    details: details,
                    state: selection,
                    controller: controller,
                  ),
                  if (completeDemo &&
                      variant?.availability ==
                          ProductCardAvailability.available)
                    Padding(
                      padding: const EdgeInsets.only(top: 8),
                      child: Text(
                        'In stock',
                        style: ProductDetailsStyle.text(
                          12,
                          color: AppColors.success,
                        ),
                      ),
                    ),
                  if (details.effectiveSizes.isNotEmpty ||
                      details.effectiveColors.isNotEmpty ||
                      details.variants.isNotEmpty)
                    const SizedBox(height: 16),
                  ProductBoutiqueCard(
                    details: details,
                    onTap: () {
                      final id = details.product.store.id;
                      if (id.trim().isEmpty) {
                        notice(
                          'Store information is unavailable for this product.',
                        );
                      } else {
                        context.push('/store/${Uri.encodeComponent(id)}');
                      }
                    },
                  ),
                  const SizedBox(height: 22),
                  ProductDescription(
                    details: details,
                    completeDemo: completeDemo,
                    allowSampleReviews:
                        completeDemo ||
                        !ref.watch(productDetailsUsesLiveCatalogProvider),
                    includeStyleTags:
                        completeDemo ||
                        !ref.watch(searchUsesLiveBackendProvider),
                    onTagTap: (tag) => context.push(
                      ProductDetailsScreen.tagLocation(details, tag),
                    ),
                  ),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }

  /// Header control: a floating Pearl White circle over the photo, and the
  /// same 48 dp target drawn flat once the solid bar is showing.
  Widget _floating(
    String label,
    IconData icon,
    VoidCallback onTap, {
    Color color = AppColors.secondary,
    int count = 0,
    bool flat = false,
    Key? key,
  }) => SizedBox(
    key: key,
    width: 48,
    height: 48,
    child: Center(
      child: Material(
        color: flat
            ? Colors.transparent
            : AppColors.surface.withValues(alpha: .94),
        shape: CircleBorder(
          side: BorderSide(color: flat ? Colors.transparent : AppColors.border),
        ),
        elevation: flat ? 0 : 2,
        child: Semantics(
          label: count > 0
              ? '$label, $count ${count == 1 ? 'item' : 'items'}'
              : label,
          button: true,
          onTap: onTap,
          excludeSemantics: true,
          child: IconButton(
            tooltip: label,
            onPressed: onTap,
            color: color,
            iconSize: 20,
            icon: Badge(
              isLabelVisible: count > 0,
              label: Text(count > 9 ? '9+' : '$count'),
              backgroundColor: AppColors.primary,
              child: Icon(icon),
            ),
          ),
        ),
      ),
    ),
  );
}

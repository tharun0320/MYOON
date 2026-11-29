import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../../../core/theme/app_colors.dart';
import '../../../../core/widgets/product_card.dart';
import '../../../products/presentation/providers/product_providers.dart';
import '../providers/wishlist_products_provider.dart';
import '../providers/wishlist_provider.dart';

/// WN_UI Account's saved-items destination, composed from its existing grid,
/// typography and EmptyState patterns. The source has no separate Wishlist page.
class WishlistScreen extends ConsumerStatefulWidget {
  const WishlistScreen({super.key});

  @override
  ConsumerState<WishlistScreen> createState() => _WishlistScreenState();
}

class _WishlistScreenState extends ConsumerState<WishlistScreen> {
  final _scroll = ScrollController();

  @override
  void dispose() {
    _scroll.dispose();
    super.dispose();
  }

  void _back() => context.canPop() ? context.pop() : context.go('/home');

  void _remove(String id) {
    ref.read(wishlistProvider.notifier).remove(id);
    ScaffoldMessenger.of(context)
      ..clearSnackBars()
      ..showSnackBar(
        const SnackBar(content: Text('Removed from this session’s Wishlist')),
      );
  }

  @override
  Widget build(BuildContext context) {
    final entries = ref.watch(wishlistEntriesProvider);
    final products = entries
        .where(
          (entry) =>
              entry.details.hasValue &&
              entry.details.value?.product.id == entry.id,
        )
        .toList();
    final unresolved = entries
        .where((entry) => !products.contains(entry))
        .toList();
    return Scaffold(
      backgroundColor: AppColors.background,
      appBar: AppBar(
        backgroundColor: AppColors.background,
        foregroundColor: AppColors.textPrimary,
        surfaceTintColor: Colors.transparent,
        leading: IconButton(
          tooltip: 'Back',
          onPressed: _back,
          icon: const Icon(Icons.arrow_back_rounded),
        ),
        centerTitle: true,
        title: const Text(
          'Wishlist',
          style: TextStyle(fontSize: 20, fontWeight: FontWeight.w700),
        ),
      ),
      body: SafeArea(
        top: false,
        child: Center(
          child: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 760),
            child: CustomScrollView(
              key: const PageStorageKey('wishlist-scroll'),
              controller: _scroll,
              slivers: [
                SliverToBoxAdapter(
                  child: Padding(
                    padding: const EdgeInsets.fromLTRB(16, 12, 16, 20),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Semantics(
                          liveRegion: true,
                          child: Text(
                            '${entries.length} saved ${entries.length == 1 ? 'product' : 'products'}',
                            key: const Key('wishlist-count'),
                            style: const TextStyle(
                              fontSize: 15,
                              fontWeight: FontWeight.w600,
                              color: AppColors.textPrimary,
                            ),
                          ),
                        ),
                        const SizedBox(height: 6),
                        const Text(
                          'Saved for this app session only. No account sync.',
                          style: TextStyle(
                            fontSize: 12,
                            height: 1.4,
                            color: AppColors.textBody,
                          ),
                        ),
                      ],
                    ),
                  ),
                ),
                if (entries.isEmpty)
                  SliverLayoutBuilder(
                    builder: (context, constraints) => SliverToBoxAdapter(
                      child: ConstrainedBox(
                        constraints: BoxConstraints(
                          minHeight:
                              (constraints.viewportMainAxisExtent -
                                      constraints.precedingScrollExtent)
                                  .clamp(0.0, double.infinity),
                        ),
                        child: _empty(),
                      ),
                    ),
                  ),
                SliverPadding(
                  padding: const EdgeInsets.symmetric(horizontal: 16),
                  sliver: SliverList.builder(
                    itemCount: (products.length + 1) ~/ 2,
                    itemBuilder: (context, row) => Padding(
                      padding: const EdgeInsets.only(bottom: 12),
                      child: Row(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          for (var column = 0; column < 2; column++) ...[
                            if (column == 1) const SizedBox(width: 12),
                            Expanded(
                              child: row * 2 + column < products.length
                                  ? _product(products[row * 2 + column])
                                  : const SizedBox.shrink(),
                            ),
                          ],
                        ],
                      ),
                    ),
                  ),
                ),
                SliverList.builder(
                  itemCount: unresolved.length,
                  itemBuilder: (context, index) =>
                      _unresolved(unresolved[index]),
                ),
                const SliverToBoxAdapter(child: SizedBox(height: 24)),
              ],
            ),
          ),
        ),
      ),
    );
  }

  Widget _product(WishlistEntry entry) => ProductCard(
    key: ValueKey('wishlist-product-${entry.id}'),
    data: entry.details.value!.listing,
    onTap: () => context.push('/product/${Uri.encodeComponent(entry.id)}'),
    onFavoriteToggle: () => _remove(entry.id),
  );

  Widget _unresolved(WishlistEntry entry) {
    final loading = entry.details.isLoading;
    final failed = entry.details.hasError;
    return Padding(
      key: ValueKey('wishlist-unresolved-${entry.id}'),
      padding: const EdgeInsets.fromLTRB(16, 0, 16, 16),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          if (loading)
            const LinearProgressIndicator(
              semanticsLabel: 'Loading saved product',
            ),
          const SizedBox(height: 8),
          Text(
            loading
                ? 'Loading saved product…'
                : failed
                ? 'Couldn’t load a saved product'
                : 'Saved product no longer available',
            style: const TextStyle(
              fontWeight: FontWeight.w600,
              color: AppColors.textPrimary,
            ),
          ),
          if (!loading)
            const Text(
              'You can remove this item from your Wishlist.',
              style: TextStyle(fontSize: 12, color: AppColors.textBody),
            ),
          Wrap(
            spacing: 8,
            children: [
              if (failed)
                TextButton.icon(
                  onPressed: () =>
                      ref.invalidate(productDetailsProvider(entry.id)),
                  icon: const Icon(Icons.refresh, size: 18),
                  label: const Text('Retry'),
                ),
              TextButton.icon(
                onPressed: () => _remove(entry.id),
                icon: const Icon(Icons.close, size: 18),
                label: const Text('Remove saved item'),
              ),
            ],
          ),
        ],
      ),
    );
  }

  Widget _empty() => Padding(
    key: const Key('wishlist-empty'),
    padding: const EdgeInsets.symmetric(horizontal: 24, vertical: 40),
    child: Column(
      mainAxisAlignment: MainAxisAlignment.center,
      children: [
        Container(
          width: 72,
          height: 72,
          decoration: const BoxDecoration(
            color: AppColors.lavenderTint,
            shape: BoxShape.circle,
          ),
          child: const Icon(
            Icons.favorite_border_rounded,
            size: 36,
            color: AppColors.secondary,
          ),
        ),
        const SizedBox(height: 20),
        const Text(
          'Nothing saved yet',
          textAlign: TextAlign.center,
          style: TextStyle(
            fontSize: 18,
            fontWeight: FontWeight.w800,
            color: AppColors.textPrimary,
          ),
        ),
        const SizedBox(height: 12),
        ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 280),
          child: const Text(
            'Save your favourite styles to find them here.',
            textAlign: TextAlign.center,
            style: TextStyle(
              fontSize: 13,
              height: 1.4,
              color: AppColors.textBody,
            ),
          ),
        ),
        const SizedBox(height: 24),
        FilledButton(
          onPressed: () => context.go('/home'),
          style: FilledButton.styleFrom(
            backgroundColor: AppColors.primary,
            foregroundColor: AppColors.onPrimary,
            minimumSize: const Size(200, 48),
            padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 12),
            shape: RoundedRectangleBorder(
              borderRadius: BorderRadius.circular(14),
            ),
            textStyle: const TextStyle(
              fontFamily: 'PlusJakartaSans',
              fontSize: 13,
              fontWeight: FontWeight.w600,
              height: 1.2,
            ),
          ),
          child: const Text('Continue browsing'),
        ),
      ],
    ),
  );
}

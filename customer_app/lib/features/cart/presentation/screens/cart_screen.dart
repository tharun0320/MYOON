import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';

import '../../../../core/theme/app_colors.dart';
import '../../../../core/theme/app_motion.dart';
import '../../../../core/widgets/animated_number.dart';
import '../../../../core/widgets/feedback/skeleton.dart';
import '../../domain/cart_order_totals.dart';
import '../providers/cart_controller.dart';
import '../widgets/cart_boutique_switcher.dart';
import '../widgets/cart_line_row.dart';
import '../widgets/cart_order_summary.dart';
import '../widgets/cart_skeleton.dart';
import '../widgets/cart_store_header.dart';

class CartScreen extends ConsumerStatefulWidget {
  const CartScreen({super.key});

  @override
  ConsumerState<CartScreen> createState() => _CartScreenState();
}

class _CartScreenState extends ConsumerState<CartScreen> {
  final _scrolls = <String, ScrollController>{};

  @override
  void dispose() {
    for (final scroll in _scrolls.values) {
      scroll.dispose();
    }
    super.dispose();
  }

  void _notice(String message, {SnackBarAction? action}) {
    ScaffoldMessenger.of(context)
      ..clearSnackBars()
      ..showSnackBar(SnackBar(content: Text(message), action: action));
  }

  /// Shows the result unless it is a routine success the screen already
  /// shows (a quantity rolling to its new value needs no message).
  Future<void> _perform(
    Future<CartResult> operation, {
    bool quietOnSuccess = false,
  }) async {
    final result = await operation;
    if (!mounted || (quietOnSuccess && result.changed)) return;
    _notice(result.message);
  }

  Future<void> _remove(CartSelection selection) async {
    final controller = ref.read(cartControllerProvider.notifier);
    final result = await controller.remove(selection);
    if (!mounted) return;
    final removed = result.removed;
    _notice(
      result.message,
      action: removed == null
          ? null
          : SnackBarAction(
              key: const Key('cart-undo-remove'),
              label: 'Undo',
              textColor: AppColors.lavender,
              onPressed: () => _perform(
                controller.restore(removed, index: result.removedIndex),
                quietOnSuccess: true,
              ),
            ),
    );
  }

  Future<void> _clear(StoreCart cart) async {
    final accepted = await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        scrollable: true,
        title: const Text('Clear this store cart?'),
        content: Text(
          'Remove all items from ${cart.name}? Your other store carts are kept.',
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context, false),
            child: const Text('Keep items'),
          ),
          TextButton(
            onPressed: () => Navigator.pop(context, true),
            child: const Text('Clear store cart'),
          ),
        ],
      ),
    );
    if (accepted == true && mounted) {
      await _perform(
        ref.read(cartControllerProvider.notifier).clearStore(cart.storeId),
      );
    }
  }

  Future<void> _checkout(StoreCart cart) async {
    final result = await ref
        .read(cartControllerProvider.notifier)
        .previewCheckout(cart.storeId);
    if (!mounted) return;
    if (result.checkout == null) {
      _notice(result.message);
      return;
    }
    context.push('/checkout/${Uri.encodeComponent(result.checkout!.storeId)}');
  }

  /// Why checkout is unavailable, or which store it is for; null when there
  /// is nothing worth saying.
  String? _checkoutNote(CartState state, StoreCart active) {
    if (state.isLoading) return 'Checking your cart…';
    if (active.summary.subtotal == null) {
      final review = active.lines.where((line) => line.issue != null).length;
      return review == 0
          ? 'This cart’s subtotal can’t be confirmed yet.'
          : 'Review $review ${review == 1 ? 'item' : 'items'} above to continue.';
    }
    if (state.stores.length > 1) return 'Checkout for ${active.name} only';
    return null;
  }

  @override
  Widget build(BuildContext context) {
    final state = ref.watch(cartControllerProvider);
    final controller = ref.read(cartControllerProvider.notifier);
    final active = state.activeStore;
    final count = ref.watch(cartTotalQuantityProvider);
    final key = active?.storeId ?? 'empty';
    final textScaler = MediaQuery.textScalerOf(context);
    final ready =
        !state.isInitializing &&
        (state.loadError == null || state.lines.isNotEmpty);
    final persistent = ref.watch(cartPersistenceEnabledProvider);
    final server = ref.watch(cartRepositoryProvider)?.usingGuest == false;
    final indicator =
        state.loadError ??
        (persistent
            ? server
                  ? 'Cart synced · no stock reserved'
                  : 'Guest cart · saved on this device'
            : 'Preview cart · this app session only');
    final note = active == null ? null : _checkoutNote(state, active);

    return Scaffold(
      backgroundColor: AppColors.background,
      appBar: AppBar(
        backgroundColor: AppColors.surface,
        foregroundColor: AppColors.textPrimary,
        surfaceTintColor: Colors.transparent,
        elevation: 0,
        scrolledUnderElevation: 0,
        centerTitle: true,
        toolbarHeight: textScaler.scale(36) + 24,
        shape: const Border(
          bottom: BorderSide(color: AppColors.divider, width: 1),
        ),
        leading: IconButton(
          tooltip: 'Back',
          onPressed: () =>
              context.canPop() ? context.pop() : context.go('/home'),
          icon: Container(
            width: 36,
            height: 36,
            decoration: const BoxDecoration(
              color: AppColors.surfaceSubtle,
              shape: BoxShape.circle,
            ),
            alignment: Alignment.center,
            child: const Icon(
              LucideIcons.arrowLeft,
              size: 20,
              color: AppColors.secondary,
            ),
          ),
        ),
        title: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            const Text(
              'Your Cart',
              style: TextStyle(
                fontSize: 17,
                height: 1.2,
                fontWeight: FontWeight.w700,
                color: AppColors.textPrimary,
              ),
            ),
            if (ready)
              AnimatedNumber.count(
                count,
                key: const Key('cart-total-count'),
                suffix: count == 1 ? ' item' : ' items',
                style: const TextStyle(
                  fontSize: 12,
                  height: 1.4,
                  fontWeight: FontWeight.w500,
                  color: AppColors.textBody,
                ),
              ),
          ],
        ),
      ),
      bottomNavigationBar: !ready || active == null
          ? null
          : Container(
              color: AppColors.background,
              child: SafeArea(
                top: false,
                child: Padding(
                  padding: const EdgeInsets.fromLTRB(20, 8, 20, 16),
                  child: Column(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      AnimatedSize(
                        duration: AppMotion.of(context),
                        curve: AppMotion.curve,
                        child: note == null
                            ? const SizedBox(width: double.infinity)
                            : Padding(
                                padding: const EdgeInsets.only(bottom: 8),
                                child: Text(
                                  note,
                                  key: const Key('cart-checkout-note'),
                                  textAlign: TextAlign.center,
                                  style: const TextStyle(
                                    fontSize: 12,
                                    height: 1.4,
                                    color: AppColors.textBody,
                                  ),
                                ),
                              ),
                      ),
                      FilledButton(
                        key: const Key('cart-checkout'),
                        onPressed:
                            state.isLoading || active.summary.subtotal == null
                            ? null
                            : () => _checkout(active),
                        style: FilledButton.styleFrom(
                          backgroundColor: AppColors.primary,
                          foregroundColor: AppColors.onPrimary,
                          disabledBackgroundColor: AppColors.surfaceMuted,
                          disabledForegroundColor: AppColors.textMuted,
                          minimumSize: const Size(double.infinity, 56),
                          padding: const EdgeInsets.symmetric(
                            vertical: 16,
                            horizontal: 20,
                          ),
                          shape: RoundedRectangleBorder(
                            borderRadius: BorderRadius.circular(16),
                          ),
                          elevation: 4,
                          shadowColor: AppColors.primaryShadowLg,
                        ),
                        child: const Row(
                          mainAxisAlignment: MainAxisAlignment.center,
                          children: [
                            Flexible(
                              child: Text(
                                'Continue to Checkout',
                                maxLines: 1,
                                overflow: TextOverflow.ellipsis,
                                style: TextStyle(
                                  fontSize: 16,
                                  height: 1.2,
                                  fontWeight: FontWeight.w700,
                                ),
                              ),
                            ),
                            SizedBox(width: 10),
                            Icon(LucideIcons.arrowRight, size: 20),
                          ],
                        ),
                      ),
                    ],
                  ),
                ),
              ),
            ),
      body: SafeArea(
        top: false,
        bottom: !ready || active == null,
        // Top-anchored so the skeleton sits where the content will appear.
        child: Align(
          alignment: Alignment.topCenter,
          child: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 760),
            child: SkeletonSwitcher(
              loading: state.isInitializing,
              skeleton: const SingleChildScrollView(
                physics: NeverScrollableScrollPhysics(),
                child: CartSkeleton(),
              ),
              child: state.loadError != null && state.lines.isEmpty
                  ? _error(state.loadError!, controller)
                  : CustomScrollView(
                      key: PageStorageKey('store-cart-$key'),
                      controller: _scrolls.putIfAbsent(
                        key,
                        ScrollController.new,
                      ),
                      slivers: [
                        if (active == null)
                          SliverFillRemaining(
                            hasScrollBody: false,
                            child: Center(child: _empty()),
                          )
                        else ...[
                          SliverToBoxAdapter(
                            child: Padding(
                              padding: const EdgeInsets.fromLTRB(20, 14, 20, 0),
                              child: Column(
                                crossAxisAlignment: CrossAxisAlignment.start,
                                children: [
                                  if (kDebugMode || state.loadError != null)
                                    _PreviewIndicator(label: indicator),
                                  if (state.loadError != null)
                                    TextButton(
                                      key: const Key('cart-merge-retry'),
                                      onPressed: state.isLoading
                                          ? null
                                          : controller.reload,
                                      child: const Text('Retry cart sync'),
                                    ),
                                  if (state.stores.length > 1) ...[
                                    const SizedBox(height: 14),
                                    CartBoutiqueSwitcher(
                                      stores: state.stores,
                                      selectedStoreId: active.storeId,
                                      busy: state.isLoading,
                                      onSelected: controller.selectStore,
                                    ),
                                  ],
                                ],
                              ),
                            ),
                          ),
                          SliverToBoxAdapter(
                            child: Padding(
                              padding: const EdgeInsets.fromLTRB(
                                24,
                                16,
                                12,
                                12,
                              ),
                              child: CartStoreHeader(
                                cart: active,
                                busy: state.isLoading,
                                onClear: () => _clear(active),
                              ),
                            ),
                          ),
                          SliverPadding(
                            padding: const EdgeInsets.symmetric(horizontal: 20),
                            sliver: SliverList.builder(
                              itemCount: active.lines.length,
                              findChildIndexCallback: (Key key) {
                                if (key is ValueKey<CartSelection>) {
                                  final index = active.lines.indexWhere(
                                    (line) => line.selection == key.value,
                                  );
                                  return index != -1 ? index : null;
                                }
                                return null;
                              },
                              itemBuilder: (context, index) {
                                final line = active.lines[index];
                                return Padding(
                                  padding: EdgeInsets.only(
                                    bottom: index == active.lines.length - 1
                                        ? 0
                                        : 12,
                                  ),
                                  child: CartLineRow(
                                    key: ValueKey(line.selection),
                                    line: line,
                                    busy: state.isLoading,
                                    pending: state.pending.contains(
                                      line.selection,
                                    ),
                                    onQuantity: (quantity) => _perform(
                                      controller.setQuantity(
                                        line.selection,
                                        quantity,
                                      ),
                                      quietOnSuccess: true,
                                    ),
                                    onRemove: () => _remove(line.selection),
                                    onRefresh: () => _perform(
                                      controller.refresh(line.selection),
                                    ),
                                  ),
                                );
                              },
                            ),
                          ),
                          SliverToBoxAdapter(
                            child: Padding(
                              padding: const EdgeInsets.fromLTRB(
                                20,
                                24,
                                20,
                                24,
                              ),
                              child: CartOrderSummary(
                                summary: CartOrderTotals.forStore(active),
                              ),
                            ),
                          ),
                        ],
                      ],
                    ),
            ),
          ),
        ),
      ),
    );
  }

  Widget _error(String message, CartController controller) => Center(
    key: const Key('cart-load-error'),
    child: SingleChildScrollView(
      padding: const EdgeInsets.all(32),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          Container(
            width: 64,
            height: 64,
            decoration: const BoxDecoration(
              color: AppColors.lavenderTint,
              shape: BoxShape.circle,
            ),
            child: const Icon(
              LucideIcons.wifiOff,
              size: 28,
              color: AppColors.secondary,
            ),
          ),
          const SizedBox(height: 20),
          const Text(
            'We couldn’t load your cart',
            textAlign: TextAlign.center,
            style: TextStyle(
              fontSize: 18,
              fontWeight: FontWeight.w700,
              color: AppColors.textPrimary,
            ),
          ),
          const SizedBox(height: 8),
          Text(
            message,
            textAlign: TextAlign.center,
            style: const TextStyle(
              fontSize: 14,
              height: 1.5,
              color: AppColors.textBody,
            ),
          ),
          const SizedBox(height: 20),
          FilledButton(
            key: const Key('cart-retry'),
            onPressed: controller.reload,
            style: FilledButton.styleFrom(
              backgroundColor: AppColors.primary,
              foregroundColor: AppColors.onPrimary,
              minimumSize: const Size(160, 48),
              shape: RoundedRectangleBorder(
                borderRadius: BorderRadius.circular(14),
              ),
            ),
            child: const Text('Try again'),
          ),
        ],
      ),
    ),
  );

  /// Empty state, centred in the available space.
  Widget _empty() => Padding(
    key: const Key('cart-empty'),
    padding: const EdgeInsets.symmetric(horizontal: 32, vertical: 24),
    child: Column(
      mainAxisSize: MainAxisSize.min,
      children: [
        Container(
          width: 64,
          height: 64,
          decoration: const BoxDecoration(
            color: AppColors.lavenderTint,
            shape: BoxShape.circle,
          ),
          child: const Icon(
            LucideIcons.shoppingCart,
            size: 32,
            color: AppColors.secondary,
          ),
        ),
        const SizedBox(height: 20),
        const Text(
          'Your cart is empty',
          textAlign: TextAlign.center,
          style: TextStyle(
            fontSize: 20,
            fontWeight: FontWeight.w700,
            color: AppColors.textPrimary,
          ),
        ),
        const SizedBox(height: 12),
        const Text(
          'Discover something you’ll love from\nnearby Myoon boutiques.',
          textAlign: TextAlign.center,
          style: TextStyle(
            fontSize: 14,
            height: 1.5,
            color: AppColors.textBody,
          ),
        ),
        const SizedBox(height: 24),
        SizedBox(
          width: double.infinity,
          child: FilledButton(
            onPressed: () => context.go('/home'),
            style: FilledButton.styleFrom(
              backgroundColor: AppColors.primary,
              foregroundColor: AppColors.onPrimary,
              minimumSize: const Size(0, 56),
              padding: const EdgeInsets.symmetric(vertical: 16, horizontal: 20),
              shape: RoundedRectangleBorder(
                borderRadius: BorderRadius.circular(16),
              ),
            ),
            child: const Text(
              'Continue Shopping',
              textAlign: TextAlign.center,
              style: TextStyle(
                fontSize: 16,
                height: 1.2,
                fontWeight: FontWeight.w700,
              ),
            ),
          ),
        ),
      ],
    ),
  );
}

/// The single development preview indicator (debug builds only).
class _PreviewIndicator extends StatelessWidget {
  const _PreviewIndicator({required this.label});
  final String label;

  @override
  Widget build(BuildContext context) => Semantics(
    label: label,
    excludeSemantics: true,
    child: Container(
      key: const Key('cart-preview-indicator'),
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
      decoration: BoxDecoration(
        color: AppColors.lavenderTint,
        borderRadius: BorderRadius.circular(12),
      ),
      child: Text(
        label,
        style: const TextStyle(
          fontSize: 11,
          height: 1.3,
          fontWeight: FontWeight.w600,
          color: AppColors.primaryDark,
        ),
      ),
    ),
  );
}

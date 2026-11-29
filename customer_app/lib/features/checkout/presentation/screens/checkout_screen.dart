import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';

import '../../../payments/payment_preview_panel.dart';
import '../../../payments/payment_provider.dart';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';

import '../../../../core/theme/app_colors.dart';
import '../../../../core/widgets/feedback/skeleton.dart';
import '../../../cart/presentation/providers/cart_controller.dart';
import '../../domain/checkout_models.dart';
import '../providers/checkout_draft_provider.dart';
import '../widgets/checkout_address_section.dart';
import '../widgets/checkout_sections.dart';
import '../widgets/checkout_skeleton.dart';
import '../providers/checkout_quote_provider.dart';
import '../widgets/checkout_quote_banner.dart';

/// Store-scoped Checkout preview. Fulfilment, payment and addresses are
/// preview controls; no order, payment or reservation is ever created here.
/// With a live server cart, Place Order stays disabled and says why.
class CheckoutScreen extends ConsumerStatefulWidget {
  const CheckoutScreen({super.key, required this.storeId});

  final String storeId;

  @override
  ConsumerState<CheckoutScreen> createState() => _CheckoutScreenState();
}

class _CheckoutScreenState extends ConsumerState<CheckoutScreen> {
  late final AppLifecycleListener _lifecycle;
  bool? _routeWasCurrent;
  bool _needsRevalidation = false;
  String get storeId => widget.storeId;

  @override
  void initState() {
    super.initState();
    _lifecycle = AppLifecycleListener(onResume: _revalidate);
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    final current = ModalRoute.of(context)?.isCurrent ?? true;
    if (_routeWasCurrent == true && !current) _needsRevalidation = true;
    if (_routeWasCurrent == false && current) {
      // Suppress stale totals on the first returning frame, then revalidate.
      Future.microtask(_revalidate);
    }
    _routeWasCurrent = current;
  }

  Future<void> _revalidate() async {
    if (!mounted || !ref.read(checkoutQuoteBackendEnabledProvider)) return;
    if (_routeWasCurrent == false) {
      _needsRevalidation = true;
      return;
    }
    setState(() => _needsRevalidation = true);
    await ref
        .read(checkoutQuoteControllerProvider(storeId).notifier)
        .revalidateQuote();
    if (mounted) setState(() => _needsRevalidation = false);
  }

  @override
  void dispose() {
    _lifecycle.dispose();
    super.dispose();
  }

  void _back(BuildContext context) =>
      context.canPop() ? context.pop() : context.go('/cart');

  @override
  Widget build(BuildContext context) {
    final cartState = ref.watch(cartControllerProvider);
    final cart = cartState.activeStoreId == storeId
        ? cartState.stores
              .where((entry) => entry.storeId == storeId)
              .firstOrNull
        : null;
    final validCart = cart != null && cart.summary.subtotal != null;
    final draft = ref.watch(checkoutDraftProvider(storeId));
    final controller = ref.read(checkoutDraftProvider(storeId).notifier);
    final capabilities = ref
        .watch(checkoutCapabilityRepositoryProvider)
        .forStore(storeId);
    final adaptedQuote = ref.watch(checkoutQuoteProvider(storeId));
    final quote = _needsRevalidation ? null : adaptedQuote;
    final response = ref.watch(checkoutQuoteControllerProvider(storeId));
    final serverQuote =
        response.isLoading || response.hasError || _needsRevalidation
        ? null
        : response.value;
    final pricing = validCart
        ? CheckoutPricing.forCart(cart, draft.fulfillment, quote: quote)
        : null;
    // Live = the account cart is served by Supabase (same test as the Cart).
    final live =
        ref.watch(cartRepositoryProvider)?.usingGuest == false ||
        ref.watch(checkoutQuoteBackendEnabledProvider);
    final loading = cart == null && cartState.isInitializing;
    final loadError = cart == null && !cartState.isInitializing
        ? cartState.loadError
        : null;
    final textScaler = MediaQuery.textScalerOf(context);

    Widget content() {
      if (loadError != null) {
        return _LoadError(
          message: loadError,
          busy: cartState.isLoading,
          onRetry: ref.read(cartControllerProvider.notifier).reload,
        );
      }
      if (!validCart) return _UnavailableCart(onBack: () => _back(context));
      return Center(
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 760),
          child: ListView(
            key: const Key('checkout-scroll'),
            padding: const EdgeInsets.fromLTRB(16, 14, 16, 28),
            children: [
              if (kDebugMode) ...[
                Align(
                  alignment: Alignment.centerLeft,
                  child: _PreviewIndicator(
                    label: live
                        ? 'Live cart · checkout not connected'
                        : 'Preview checkout · sample options',
                  ),
                ),
                const SizedBox(height: 14),
              ],
              const CheckoutSectionHeader('Delivery'),
              const CheckoutDeliveryCard(),
              const SizedBox(height: 20),
              const CheckoutSectionHeader('Store'),
              CheckoutStoreCard(cart: cart),
              CheckoutResize(
                alignment: Alignment.topCenter,
                child: Padding(
                  padding: const EdgeInsets.only(top: 20),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      const CheckoutSectionHeader('Delivery address'),
                      CheckoutAddressSection(
                        draft: draft,
                        onUpdate: controller.updateAddress,
                        onChoose: controller.chooseSavedAddress,
                      ),
                    ],
                  ),
                ),
              ),
              const SizedBox(height: 20),
              CheckoutSectionHeader('Items (${cart.lines.length})'),
              CheckoutItems(cart: cart),
              const SizedBox(height: 20),
              const CheckoutSectionHeader('Payment'),
              if (!live &&
                  ref.watch(paymentPreviewAllowedProvider) &&
                  (capabilities.onlinePaymentPreview ||
                      capabilities.cashOnDeliveryPreview))
                PaymentPreviewPanel(
                  storeId: storeId,
                  draft: draft,
                  capabilities: capabilities,
                  onSelect: (payment) =>
                      controller.selectPayment(payment, capabilities),
                )
              else
                CheckoutPaymentSelector(
                  live: live,
                  draft: draft,
                  capabilities: capabilities,
                  onSelect: (payment) =>
                      controller.selectPayment(payment, capabilities),
                ),
              if (draft.attempted &&
                  draft.fulfillment != null &&
                  draft.payment == null)
                const CheckoutValidationText('Choose a payment method'),
              const SizedBox(height: 20),
              const CheckoutSectionHeader('Order summary'),
              if (serverQuote != null)
                CheckoutQuoteStatusBanner(
                  quote: serverQuote,
                  onRefresh: () => ref
                      .read(checkoutQuoteControllerProvider(storeId).notifier)
                      .refreshQuote(),
                  onReviewCart: () => context.go('/cart'),
                ),
              CheckoutSummary(
                pricing: pricing,
                draft: draft,
                itemCount: cart.summary.totalQuantity,
              ),
            ],
          ),
        ),
      );
    }

    return Scaffold(
      backgroundColor: AppColors.background,
      appBar: AppBar(
        backgroundColor: AppColors.surface,
        foregroundColor: AppColors.textPrimary,
        surfaceTintColor: Colors.transparent,
        elevation: 0,
        scrolledUnderElevation: 0,
        centerTitle: true,
        toolbarHeight: textScaler.scale(20) + 36,
        shape: const Border(
          bottom: BorderSide(color: AppColors.divider, width: 1),
        ),
        leading: IconButton(
          tooltip: 'Back to Cart',
          onPressed: () => _back(context),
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
        title: const Text(
          'Checkout',
          style: TextStyle(
            fontSize: 17,
            height: 1.2,
            fontWeight: FontWeight.w700,
            color: AppColors.textPrimary,
          ),
        ),
      ),
      bottomNavigationBar: !validCart
          ? null
          : _PlaceOrderBar(
              live: live,
              busy: cartState.isLoading,
              feedback: draft.feedback,
              onPressed: () => controller.review(cart, capabilities),
            ),
      body: SafeArea(
        top: false,
        child: SkeletonSwitcher(
          loading: loading,
          skeleton: const CheckoutSkeleton(),
          child: content(),
        ),
      ),
    );
  }
}

/// Sticky action. Preview builds validate the draft and say plainly that
/// nothing is placed; live mode disables it with the reason.
class _PlaceOrderBar extends StatelessWidget {
  const _PlaceOrderBar({
    required this.live,
    required this.busy,
    required this.feedback,
    required this.onPressed,
  });
  final bool live, busy;
  final String? feedback;
  final VoidCallback onPressed;

  @override
  Widget build(BuildContext context) {
    final message = feedback;
    final previewResult =
        message != null && message.startsWith('Checkout preview');
    return Container(
      decoration: const BoxDecoration(
        color: AppColors.surface,
        border: Border(top: BorderSide(color: AppColors.divider)),
      ),
      child: SafeArea(
        top: false,
        child: Padding(
          padding: const EdgeInsets.fromLTRB(16, 10, 16, 12),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              CheckoutResize(
                alignment: Alignment.bottomCenter,
                child: message == null
                    ? const SizedBox(width: double.infinity)
                    : Padding(
                        padding: const EdgeInsets.only(bottom: 8),
                        child: Semantics(
                          liveRegion: true,
                          child: Row(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Icon(
                                previewResult
                                    ? LucideIcons.info
                                    : LucideIcons.circleAlert,
                                size: 15,
                                color: previewResult
                                    ? AppColors.secondary
                                    : AppColors.error,
                              ),
                              const SizedBox(width: 6),
                              Expanded(
                                child: Text(
                                  message,
                                  key: const Key('checkout-feedback'),
                                  style: TextStyle(
                                    fontSize: 12,
                                    height: 1.4,
                                    fontWeight: FontWeight.w600,
                                    color: previewResult
                                        ? AppColors.primaryDark
                                        : AppColors.error,
                                  ),
                                ),
                              ),
                            ],
                          ),
                        ),
                      ),
              ),
              if (live)
                const Padding(
                  padding: EdgeInsets.only(bottom: 8),
                  child: Text(
                    'Ordering is not available yet · orders and payments are not connected',
                    key: Key('checkout-action-reason'),
                    textAlign: TextAlign.center,
                    style: TextStyle(
                      fontSize: 12,
                      height: 1.4,
                      color: AppColors.textBody,
                    ),
                  ),
                ),
              FilledButton.icon(
                key: Key(
                  live
                      ? 'checkout-review-action'
                      : 'checkout-place-order-disabled',
                ),
                onPressed: null,
                style: FilledButton.styleFrom(
                  backgroundColor: AppColors.primary,
                  disabledBackgroundColor: AppColors.border,
                  disabledForegroundColor: AppColors.textBody,
                  minimumSize: const Size(0, 52),
                  shape: RoundedRectangleBorder(
                    borderRadius: BorderRadius.circular(16),
                  ),
                ),
                iconAlignment: IconAlignment.end,
                icon: Icon(LucideIcons.lock, size: 18),
                label: const Text(
                  'Place Order',
                  textAlign: TextAlign.center,
                  style: TextStyle(fontSize: 16, fontWeight: FontWeight.w700),
                ),
              ),
              if (!live)
                TextButton(
                  key: const Key('checkout-review-action'),
                  onPressed: busy ? null : onPressed,
                  child: const Text('Review checkout preview'),
                ),
              if (!live)
                const Padding(
                  padding: EdgeInsets.only(top: 6),
                  child: Text(
                    'Preview · no order or payment will be placed',
                    key: Key('checkout-action-reason'),
                    textAlign: TextAlign.center,
                    style: TextStyle(
                      fontSize: 11,
                      height: 1.4,
                      color: AppColors.textBody,
                    ),
                  ),
                ),
            ],
          ),
        ),
      ),
    );
  }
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
      key: const Key('checkout-preview-indicator'),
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

class _LoadError extends StatelessWidget {
  const _LoadError({
    required this.message,
    required this.busy,
    required this.onRetry,
  });
  final String message;
  final bool busy;
  final VoidCallback onRetry;

  @override
  Widget build(BuildContext context) => Center(
    child: SingleChildScrollView(
      padding: const EdgeInsets.all(32),
      child: Column(
        key: const Key('checkout-load-error'),
        mainAxisSize: MainAxisSize.min,
        children: [
          const Icon(
            LucideIcons.cloudOff,
            size: 36,
            color: AppColors.secondary,
          ),
          const SizedBox(height: 14),
          const Text(
            'Checkout could not load your cart',
            textAlign: TextAlign.center,
            style: TextStyle(
              fontSize: 18,
              fontWeight: FontWeight.w700,
              color: AppColors.textPrimary,
            ),
          ),
          const SizedBox(height: 6),
          Text(
            message,
            textAlign: TextAlign.center,
            style: const TextStyle(
              fontSize: 13,
              height: 1.5,
              color: AppColors.textBody,
            ),
          ),
          const SizedBox(height: 16),
          FilledButton(
            key: const Key('checkout-retry'),
            onPressed: busy ? null : onRetry,
            style: FilledButton.styleFrom(
              backgroundColor: AppColors.primary,
              minimumSize: const Size(120, 48),
              shape: RoundedRectangleBorder(
                borderRadius: BorderRadius.circular(14),
              ),
            ),
            child: const Text('Retry'),
          ),
        ],
      ),
    ),
  );
}

class _UnavailableCart extends StatelessWidget {
  const _UnavailableCart({required this.onBack});
  final VoidCallback onBack;

  @override
  Widget build(BuildContext context) => Center(
    child: SingleChildScrollView(
      padding: const EdgeInsets.all(32),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          const Icon(
            LucideIcons.shoppingCart,
            size: 40,
            color: AppColors.secondary,
          ),
          const SizedBox(height: 16),
          const Text(
            'This boutique cart changed',
            textAlign: TextAlign.center,
            style: TextStyle(
              fontSize: 20,
              fontWeight: FontWeight.w700,
              color: AppColors.textPrimary,
            ),
          ),
          const SizedBox(height: 8),
          const Text(
            'Return to Cart to review the current store and its items. No order was created.',
            textAlign: TextAlign.center,
            style: TextStyle(
              fontSize: 14,
              height: 1.5,
              color: AppColors.textBody,
            ),
          ),
          const SizedBox(height: 20),
          TextButton(onPressed: onBack, child: const Text('Back to Cart')),
        ],
      ),
    ),
  );
}

import 'package:flutter/material.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';

import '../../../../core/theme/app_colors.dart';
import '../../domain/checkout_quote_models.dart';

class CheckoutQuoteStatusBanner extends StatelessWidget {
  const CheckoutQuoteStatusBanner({
    super.key,
    required this.quote,
    this.onRefresh,
    this.onReviewCart,
  });

  final ServerCheckoutQuote quote;
  final VoidCallback? onRefresh;
  final VoidCallback? onReviewCart;

  @override
  Widget build(BuildContext context) {
    if (quote.isReady || quote.status == CheckoutQuoteStatus.addressRequired) {
      return const SizedBox.shrink();
    }

    final (
      Key key,
      IconData icon,
      Color color,
      String title,
      String defaultMsg,
      Widget? action,
    ) = switch (quote.status) {
      CheckoutQuoteStatus.deliveryUnavailable => (
        const Key('checkout-quote-delivery-unavailable'),
        LucideIcons.mapPinOff,
        AppColors.error,
        'Delivery Unavailable',
        'This boutique does not deliver to the selected PIN code.',
        null,
      ),
      CheckoutQuoteStatus.minimumOrderNotMet => (
        const Key('checkout-quote-minimum-order'),
        LucideIcons.shoppingBag,
        AppColors.warning,
        'Minimum Order Required',
        'Add more items from this boutique to qualify for delivery.',
        null,
      ),
      CheckoutQuoteStatus.stockChanged => (
        const Key('checkout-quote-stock-changed'),
        LucideIcons.packageX,
        AppColors.error,
        'Stock Changed',
        'One or more items in your cart have stock updates.',
        TextButton(
          key: const Key('checkout-quote-review-cart-btn'),
          onPressed: onReviewCart,
          child: const Text('Review Cart'),
        ),
      ),
      CheckoutQuoteStatus.priceChanged => (
        const Key('checkout-quote-price-changed'),
        LucideIcons.tag,
        AppColors.warning,
        'Price Changed',
        'Catalog prices have updated since items were added to your cart.',
        TextButton(
          key: const Key('checkout-quote-review-cart-btn'),
          onPressed: onReviewCart,
          child: const Text('Review Cart'),
        ),
      ),
      CheckoutQuoteStatus.quoteExpired => (
        const Key('checkout-quote-expired'),
        LucideIcons.clock,
        AppColors.textSecondary,
        'Quote Expired',
        'Delivery estimates or rates may have updated.',
        FilledButton.tonal(
          key: const Key('checkout-quote-refresh-btn'),
          onPressed: onRefresh,
          child: const Text('Refresh Quote'),
        ),
      ),
      CheckoutQuoteStatus.quoteInvalidated => (
        const Key('checkout-quote-invalidated'),
        LucideIcons.refreshCw,
        AppColors.warning,
        'Checkout Updated',
        'Checkout details changed. Refresh the quote.',
        FilledButton.tonal(
          key: const Key('checkout-quote-refresh-btn'),
          onPressed: onRefresh,
          child: const Text('Refresh Quote'),
        ),
      ),
      CheckoutQuoteStatus.taxConfigurationIncomplete => (
        const Key('checkout-quote-tax-incomplete'),
        LucideIcons.receiptText,
        AppColors.warning,
        'Tax Information Pending',
        'Tax details are not available yet for this store.',
        null,
      ),
      CheckoutQuoteStatus.deliveryPolicyUnavailable => (
        const Key('checkout-quote-policy-unavailable'),
        LucideIcons.truck,
        AppColors.warning,
        'Delivery Details Pending',
        'Delivery details are not available yet.',
        null,
      ),
      CheckoutQuoteStatus.unauthorized => (
        const Key('checkout-quote-unauthorized'),
        LucideIcons.lock,
        AppColors.warning,
        'Authentication Required',
        'Please sign in to confirm delivery quote.',
        null,
      ),
      CheckoutQuoteStatus.cartEmpty => (
        const Key('checkout-quote-cart-empty'),
        LucideIcons.shoppingBag,
        AppColors.warning,
        'Cart Empty',
        'Review your Cart.',
        TextButton(
          key: const Key('checkout-quote-review-cart-btn'),
          onPressed: onReviewCart,
          child: const Text('Review Cart'),
        ),
      ),
      _ => (
        const Key('checkout-quote-generic-warning'),
        LucideIcons.circleAlert,
        AppColors.warning,
        'Delivery Notice',
        'Unable to confirm delivery quote. Please refresh.',
        FilledButton.tonal(
          key: const Key('checkout-quote-refresh-btn'),
          onPressed: onRefresh,
          child: const Text('Refresh Quote'),
        ),
      ),
    };

    return Container(
      key: key,
      margin: const EdgeInsets.only(bottom: 16),
      padding: const EdgeInsets.all(12),
      decoration: BoxDecoration(
        color: color.withValues(alpha: .08),
        borderRadius: BorderRadius.circular(12),
        border: Border.all(color: color.withValues(alpha: .2)),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Icon(icon, size: 18, color: color),
              const SizedBox(width: 8),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      title,
                      style: TextStyle(
                        fontSize: 13,
                        fontWeight: FontWeight.w700,
                        color: color,
                      ),
                    ),
                    const SizedBox(height: 2),
                    Text(
                      defaultMsg,
                      style: const TextStyle(
                        fontSize: 12,
                        height: 1.4,
                        color: AppColors.textBody,
                      ),
                    ),
                  ],
                ),
              ),
            ],
          ),
          if (action != null) ...[
            const SizedBox(height: 8),
            Align(alignment: Alignment.centerRight, child: action),
          ],
        ],
      ),
    );
  }
}

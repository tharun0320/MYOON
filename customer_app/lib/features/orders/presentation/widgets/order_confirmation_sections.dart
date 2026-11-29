import 'package:flutter/material.dart';
import 'package:intl/intl.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';

import '../../../../core/theme/app_colors.dart';
import '../../../checkout/domain/checkout_models.dart';
import '../../domain/models/order_confirmation.dart';

class ConfirmationHeader extends StatelessWidget {
  const ConfirmationHeader({super.key, required this.data});
  final OrderConfirmationViewModel data;

  @override
  Widget build(BuildContext context) {
    final reduced =
        MediaQuery.disableAnimationsOf(context) ||
        MediaQuery.accessibleNavigationOf(context);
    return Column(
      children: [
        TweenAnimationBuilder<double>(
          key: const Key('confirmation-entrance'),
          tween: Tween(begin: reduced ? 1 : 0, end: 1),
          duration: reduced ? Duration.zero : const Duration(milliseconds: 500),
          curve: Curves.easeOut,
          builder: (context, value, child) => Opacity(
            opacity: value,
            child: Transform.translate(
              offset: Offset(0, 16 * (1 - value)),
              child: child,
            ),
          ),
          child: Container(
            width: 88,
            height: 88,
            decoration: BoxDecoration(
              color: AppColors.lavenderTint,
              shape: BoxShape.circle,
              border: Border.all(color: AppColors.primary, width: 4),
              boxShadow: const [
                BoxShadow(
                  color: AppColors.primaryShadowSm,
                  blurRadius: 32,
                  offset: Offset(0, 12),
                ),
              ],
            ),
            child: const Icon(
              LucideIcons.circleCheck,
              size: 50,
              color: AppColors.primary,
            ),
          ),
        ),
        const SizedBox(height: 20),
        Text(
          data.isPreview ? 'DEVELOPMENT PREVIEW' : 'ORDER CONFIRMATION',
          key: const Key('confirmation-origin'),
          textAlign: TextAlign.center,
          style: const TextStyle(
            fontSize: 12,
            fontWeight: FontWeight.w800,
            letterSpacing: .6,
            color: AppColors.primaryDark,
          ),
        ),
        const SizedBox(height: 6),
        Text(
          data.isPreview
              ? 'Order confirmation preview'
              : 'Thank you for your order!',
          textAlign: TextAlign.center,
          style: const TextStyle(
            fontSize: 24,
            height: 1.25,
            fontWeight: FontWeight.w800,
            letterSpacing: -.4,
            color: AppColors.textPrimary,
          ),
        ),
        const SizedBox(height: 8),
        if (data.isPreview)
          const Text(
            'Sample layout only. No order has been placed and no payment has been processed.',
            textAlign: TextAlign.center,
            style: TextStyle(
              fontSize: 13,
              height: 1.5,
              color: AppColors.textBody,
            ),
          ),
        if (data.reference != null) ...[
          Text(
            'Order reference: ${data.reference}',
            textAlign: TextAlign.center,
            style: const TextStyle(
              fontSize: 13,
              color: AppColors.primaryDark,
              fontWeight: FontWeight.w600,
            ),
          ),
          if (data.placedAt != null)
            Text(
              DateFormat.yMMMd().format(data.placedAt!),
              style: const TextStyle(fontSize: 12, color: AppColors.textBody),
            ),
          if (data.orderStatus?.trim().isNotEmpty ?? false)
            Text(
              data.orderStatus!,
              style: const TextStyle(
                fontSize: 13,
                color: AppColors.textPrimary,
              ),
            ),
        ],
      ],
    );
  }
}

class ConfirmationSurface extends StatelessWidget {
  const ConfirmationSurface({
    super.key,
    required this.child,
    this.tinted = false,
  });
  final Widget child;
  final bool tinted;
  @override
  Widget build(BuildContext context) => Container(
    width: double.infinity,
    padding: const EdgeInsets.all(16),
    decoration: BoxDecoration(
      color: tinted ? AppColors.background : AppColors.surface,
      borderRadius: BorderRadius.circular(20),
      border: Border.all(color: AppColors.border),
    ),
    child: child,
  );
}

class ConfirmationFulfillmentCard extends StatelessWidget {
  const ConfirmationFulfillmentCard({super.key, required this.data});
  final OrderConfirmationViewModel data;

  @override
  Widget build(BuildContext context) {
    final delivery = data.fulfillment == FulfillmentMethod.homeDelivery;
    final address = data.deliveryAddress;
    final parts = [
      address?.line1,
      address?.city,
      address?.region,
      address?.postalCode,
    ].whereType<String>().where((value) => value.trim().isNotEmpty).toList();
    return ConfirmationSurface(
      tinted: true,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          _IdentityRow(
            icon: delivery ? LucideIcons.truck : LucideIcons.store,
            label: delivery ? 'HOME DELIVERY' : 'STORE PICKUP',
            title: data.isPreview
                ? 'Sample fulfillment details'
                : 'Fulfillment details',
          ),
          const Padding(
            padding: EdgeInsets.symmetric(vertical: 14),
            child: Divider(height: 1, color: AppColors.border),
          ),
          _IdentityRow(
            icon: LucideIcons.store,
            label: 'FULFILLMENT BOUTIQUE',
            title: data.storeName,
          ),
          const SizedBox(height: 14),
          Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              const Icon(
                LucideIcons.mapPin,
                size: 18,
                color: AppColors.secondary,
              ),
              const SizedBox(width: 10),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    if (delivery && (address?.name.trim().isNotEmpty ?? false))
                      Text(
                        address!.name,
                        style: const TextStyle(
                          fontSize: 13,
                          fontWeight: FontWeight.w600,
                          color: AppColors.textPrimary,
                        ),
                      ),
                    Text(
                      delivery
                          ? (parts.isEmpty
                                ? 'Delivery address not supplied'
                                : parts.join(', '))
                          : ((data.pickupAddress?.trim().isNotEmpty ?? false)
                                ? data.pickupAddress!
                                : 'Pickup address not supplied'),
                      key: const Key('confirmation-address'),
                      style: const TextStyle(
                        fontSize: 13,
                        height: 1.5,
                        color: AppColors.textBody,
                      ),
                    ),
                  ],
                ),
              ),
            ],
          ),
          if (data.fulfillmentStatus?.trim().isNotEmpty ?? false) ...[
            const SizedBox(height: 12),
            Text(
              data.fulfillmentStatus!,
              style: const TextStyle(
                fontSize: 13,
                color: AppColors.textPrimary,
              ),
            ),
          ],
        ],
      ),
    );
  }
}

class _IdentityRow extends StatelessWidget {
  const _IdentityRow({
    required this.icon,
    required this.label,
    required this.title,
  });
  final IconData icon;
  final String label, title;
  @override
  Widget build(BuildContext context) => Row(
    crossAxisAlignment: CrossAxisAlignment.start,
    children: [
      Container(
        width: 36,
        height: 36,
        alignment: Alignment.center,
        decoration: BoxDecoration(
          color: AppColors.lavenderTint,
          borderRadius: BorderRadius.circular(10),
        ),
        child: Icon(icon, size: 18, color: AppColors.secondary),
      ),
      const SizedBox(width: 10),
      Expanded(
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(
              label,
              style: const TextStyle(
                fontSize: 11,
                fontWeight: FontWeight.w600,
                color: AppColors.textBody,
              ),
            ),
            const SizedBox(height: 3),
            Text(
              title,
              style: const TextStyle(
                fontSize: 14,
                height: 1.4,
                fontWeight: FontWeight.w700,
                color: AppColors.textPrimary,
              ),
            ),
          ],
        ),
      ),
    ],
  );
}

class ConfirmationItemsCard extends StatelessWidget {
  const ConfirmationItemsCard({super.key, required this.data});
  final OrderConfirmationViewModel data;
  @override
  Widget build(BuildContext context) => ConfirmationSurface(
    child: Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Text(
          data.isPreview ? 'Sample order items' : 'Order items',
          style: const TextStyle(
            fontSize: 15,
            fontWeight: FontWeight.w700,
            color: AppColors.textPrimary,
          ),
        ),
        for (final item in data.items) ...[
          const SizedBox(height: 14),
          _ConfirmationItemRow(item: item),
        ],
      ],
    ),
  );
}

class _ConfirmationItemRow extends StatelessWidget {
  const _ConfirmationItemRow({required this.item});
  final ConfirmationItem item;
  @override
  Widget build(BuildContext context) {
    final options = [
      if (item.color?.trim().isNotEmpty ?? false) 'Color: ${item.color}',
      if (item.size?.trim().isNotEmpty ?? false) 'Size: ${item.size}',
    ].join(' · ');
    const fallback = ColoredBox(
      color: AppColors.background,
      child: Icon(LucideIcons.shirt, color: AppColors.secondary),
    );
    final image = item.image;
    return Row(
      key: ValueKey(('confirmation-item', item.productId, item.variantId)),
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        ClipRRect(
          borderRadius: BorderRadius.circular(10),
          child: SizedBox(
            width: 64,
            height: 72,
            child: image == null || image.isEmpty
                ? fallback
                : image.startsWith('assets/')
                ? Image.asset(
                    image,
                    fit: BoxFit.cover,
                    semanticLabel: item.name,
                    errorBuilder: (_, _, _) => fallback,
                  )
                : Image.network(
                    image,
                    fit: BoxFit.cover,
                    semanticLabel: item.name,
                    errorBuilder: (_, _, _) => fallback,
                  ),
          ),
        ),
        const SizedBox(width: 12),
        Expanded(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                item.name,
                style: const TextStyle(
                  fontSize: 13,
                  height: 1.4,
                  fontWeight: FontWeight.w700,
                  color: AppColors.textPrimary,
                ),
              ),
              if (options.isNotEmpty)
                Text(
                  options,
                  style: const TextStyle(
                    fontSize: 12,
                    height: 1.5,
                    color: AppColors.textBody,
                  ),
                ),
              Text(
                'Qty ${item.quantity} · ${item.unitPrice == null ? 'Price unavailable' : '${item.unitPrice!.formatted} each'}',
                style: const TextStyle(
                  fontSize: 12,
                  height: 1.5,
                  color: AppColors.textBody,
                ),
              ),
              if (item.lineTotal != null)
                Text(
                  item.lineTotal!.formatted,
                  style: const TextStyle(
                    fontSize: 14,
                    fontWeight: FontWeight.w700,
                    color: AppColors.textPrimary,
                  ),
                ),
            ],
          ),
        ),
      ],
    );
  }
}

class ConfirmationPaymentSummary extends StatelessWidget {
  const ConfirmationPaymentSummary({super.key, required this.data});
  final OrderConfirmationViewModel data;
  @override
  Widget build(BuildContext context) {
    final amounts = data.amounts;
    final quote = amounts.quote;
    final payment = switch (data.paymentMethod) {
      CheckoutPaymentMethod.online => 'Online Payment',
      CheckoutPaymentMethod.cashOnDelivery => 'Cash on Delivery',
      null => 'Payment method not supplied',
    };
    return ConfirmationSurface(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          const Text(
            'Order Summary',
            style: TextStyle(
              fontSize: 15,
              fontWeight: FontWeight.w700,
              color: AppColors.textPrimary,
            ),
          ),
          const SizedBox(height: 12),
          _AmountRow(
            label: 'Subtotal',
            value: amounts.subtotal?.formatted ?? 'Unavailable',
          ),
          const SizedBox(height: 12),
          _AmountRow(
            label: data.fulfillment == FulfillmentMethod.homeDelivery
                ? 'Delivery fee'
                : 'Pickup fee',
            value: quote?.fulfillmentFee?.formatted ?? 'Pending',
            valueColor: quote?.fulfillmentFee == null
                ? AppColors.textBody
                : AppColors.success,
          ),
          for (final adjustment in [
            ('Tax', quote?.tax),
            ('Other charges', quote?.otherCharges),
            ('Discount', quote?.discount),
          ])
            if (adjustment.$2 != null && adjustment.$2!.unitMinor > 0) ...[
              const SizedBox(height: 12),
              _AmountRow(
                label: adjustment.$1,
                value:
                    '${adjustment.$1 == 'Discount' ? '−' : ''}${adjustment.$2!.formatted}',
              ),
            ],
          const Padding(
            padding: EdgeInsets.symmetric(vertical: 20),
            child: Divider(height: 1, color: AppColors.divider),
          ),
          _AmountRow(
            label: 'Total',
            value: amounts.total?.formatted ?? 'Pending quote',
            total: true,
          ),
          const SizedBox(height: 16),
          Text(
            '${data.isPreview ? 'Sample selection: ' : ''}$payment',
            style: const TextStyle(
              fontSize: 12,
              height: 1.5,
              color: AppColors.textBody,
            ),
          ),
          if (data.paymentStatus?.trim().isNotEmpty ?? false)
            Text(
              data.paymentStatus!,
              style: const TextStyle(
                fontSize: 12,
                color: AppColors.textPrimary,
              ),
            ),
          if (data.isPreview || quote?.isSample == true)
            const Text(
              'Preview amounts only · no payment processed',
              style: TextStyle(
                fontSize: 11,
                height: 1.5,
                color: AppColors.textBody,
              ),
            ),
        ],
      ),
    );
  }
}

class _AmountRow extends StatelessWidget {
  const _AmountRow({
    required this.label,
    required this.value,
    this.total = false,
    this.valueColor = AppColors.textPrimary,
  });
  final String label, value;
  final bool total;
  final Color valueColor;
  @override
  Widget build(BuildContext context) {
    final name = Text(
      label,
      style: TextStyle(
        fontSize: total ? 16 : 13,
        fontWeight: total ? FontWeight.w700 : FontWeight.w400,
        color: total ? AppColors.textPrimary : AppColors.textBody,
      ),
    );
    final amount = Text(
      value,
      textAlign: TextAlign.right,
      style: TextStyle(
        fontSize: total ? 18 : 13,
        fontWeight: total ? FontWeight.w800 : FontWeight.w500,
        color: valueColor,
        fontFeatures: const [FontFeature.tabularFigures()],
      ),
    );
    return LayoutBuilder(
      builder: (context, constraints) {
        if (constraints.maxWidth < 240 ||
            MediaQuery.textScalerOf(context).scale(13) > 20) {
          return Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [name, const SizedBox(height: 4), amount],
          );
        }
        return Row(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Expanded(child: name),
            const SizedBox(width: 12),
            Flexible(child: amount),
          ],
        );
      },
    );
  }
}

class ConfirmationActions extends StatelessWidget {
  const ConfirmationActions({
    super.key,
    required this.onViewOrders,
    required this.onContinueShopping,
  });
  final VoidCallback onViewOrders, onContinueShopping;
  @override
  Widget build(BuildContext context) => Column(
    crossAxisAlignment: CrossAxisAlignment.stretch,
    mainAxisSize: MainAxisSize.min,
    children: [
      FilledButton(
        key: const Key('confirmation-view-orders'),
        onPressed: onViewOrders,
        style: FilledButton.styleFrom(
          backgroundColor: AppColors.primary,
          foregroundColor: AppColors.onPrimary,
          minimumSize: const Size(0, 56),
          padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 16),
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(14),
          ),
        ),
        child: const Row(
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            Flexible(
              child: Text(
                'View Orders',
                textAlign: TextAlign.center,
                style: TextStyle(fontSize: 16, fontWeight: FontWeight.w600),
              ),
            ),
            SizedBox(width: 8),
            Icon(LucideIcons.arrowRight, size: 20),
          ],
        ),
      ),
      const SizedBox(height: 10),
      OutlinedButton(
        key: const Key('confirmation-continue-shopping'),
        onPressed: onContinueShopping,
        style: OutlinedButton.styleFrom(
          backgroundColor: AppColors.lavenderTint,
          foregroundColor: AppColors.primaryDark,
          side: const BorderSide(color: AppColors.lavenderBorder),
          minimumSize: const Size(0, 56),
          padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 16),
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(14),
          ),
        ),
        child: const Text(
          'Continue Shopping',
          textAlign: TextAlign.center,
          style: TextStyle(fontSize: 16, fontWeight: FontWeight.w600),
        ),
      ),
    ],
  );
}

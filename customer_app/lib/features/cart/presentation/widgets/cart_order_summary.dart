import 'package:flutter/material.dart';

import '../../../../core/commerce/commerce_models.dart';
import '../../../../core/theme/app_colors.dart';
import '../../../../core/widgets/animated_number.dart';
import '../../domain/cart_order_totals.dart';

/// Store cart price summary. All amounts arrive pre-calculated in paise.
/// The confirmed subtotal is the headline and rolls when it changes.
/// Without a supplied delivery quote, delivery reads "Calculated at
/// checkout" and no total is shown — nothing is estimated or invented.
class CartOrderSummary extends StatelessWidget {
  const CartOrderSummary({super.key, required this.summary});

  final CartOrderTotals summary;

  @override
  Widget build(BuildContext context) {
    final quote = summary.quote;
    final subtotal = summary.items.subtotal;
    final count = summary.items.totalQuantity;
    return Container(
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        color: AppColors.surface,
        borderRadius: BorderRadius.circular(16),
        border: Border.all(color: AppColors.border),
        boxShadow: const [
          BoxShadow(
            color: AppColors.shadowXs,
            blurRadius: 8,
            offset: Offset(0, 2),
          ),
        ],
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        mainAxisSize: MainAxisSize.min,
        children: [
          const Text(
            'Order Summary',
            style: TextStyle(
              fontSize: 15,
              height: 1.4,
              fontWeight: FontWeight.w700,
              color: AppColors.textPrimary,
            ),
          ),
          const SizedBox(height: 12),
          _SummaryRow(
            label: 'Subtotal ($count ${count == 1 ? 'item' : 'items'})',
            money: subtotal,
            fallback: 'Review items above',
            valueKey: const Key('cart-store-subtotal'),
            headline: quote == null || summary.total == null,
          ),
          const SizedBox(height: 10),
          _SummaryRow(
            label: quote?.method == CartDeliveryMethod.sameDayLocalDelivery
                ? 'Same-Day Local Delivery'
                : 'Delivery',
            money: quote?.deliveryFee,
            fallback: 'Calculated at checkout',
            valueKey: const Key('cart-delivery-fee'),
            muted: quote?.deliveryFee == null,
          ),
          // Only supplied non-zero adjustments need extra breakdown rows.
          for (final adjustment in [
            ('Tax', quote?.tax),
            ('Other charges', quote?.otherCharges),
            ('Discount', quote?.discount),
          ])
            if (adjustment.$2 != null && adjustment.$2!.unitMinor > 0) ...[
              const SizedBox(height: 10),
              _SummaryRow(
                label: adjustment.$1,
                money: adjustment.$2,
                prefix: adjustment.$1 == 'Discount' ? '−' : '',
                fallback: '',
              ),
            ],
          // A total appears only when a supplied quote makes it final.
          if (summary.total case final total?) ...[
            const Padding(
              padding: EdgeInsets.symmetric(vertical: 16),
              child: Divider(height: 1, thickness: 1, color: AppColors.divider),
            ),
            _SummaryRow(
              label: 'Total',
              money: total,
              fallback: '',
              valueKey: const Key('cart-order-total'),
              headline: true,
            ),
          ],
        ],
      ),
    );
  }
}

class _SummaryRow extends StatelessWidget {
  const _SummaryRow({
    required this.label,
    required this.money,
    required this.fallback,
    this.valueKey,
    this.prefix = '',
    this.headline = false,
    this.muted = false,
  });

  final String label, fallback, prefix;
  final Money? money;
  final Key? valueKey;
  final bool headline, muted;

  @override
  Widget build(BuildContext context) {
    final labelWidget = Text(
      label,
      style: TextStyle(
        fontSize: headline ? 14 : 13,
        height: 1.4,
        fontWeight: headline ? FontWeight.w700 : FontWeight.w400,
        color: headline ? AppColors.textPrimary : AppColors.textBody,
      ),
    );
    final style = TextStyle(
      fontSize: headline ? 20 : 13,
      height: 1.3,
      fontWeight: headline ? FontWeight.w800 : FontWeight.w600,
      color: muted ? AppColors.textBody : AppColors.textPrimary,
      fontFeatures: const [FontFeature.tabularFigures()],
    );
    final amount = money;
    final valueWidget = Semantics(
      liveRegion: true,
      child: amount == null
          ? Text(
              fallback,
              key: valueKey,
              textAlign: TextAlign.right,
              style: style.copyWith(fontSize: 13, fontWeight: FontWeight.w600),
            )
          : prefix.isEmpty
          ? AnimatedNumber.money(
              amount,
              key: valueKey,
              textAlign: TextAlign.right,
              style: style,
            )
          : Text(
              '$prefix${amount.formatted}',
              key: valueKey,
              textAlign: TextAlign.right,
              style: style,
            ),
    );
    return LayoutBuilder(
      builder: (context, constraints) {
        // Stack rather than truncate at large text sizes or narrow widths.
        if (constraints.maxWidth < 240 ||
            MediaQuery.textScalerOf(context).scale(13) > 20) {
          return Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              labelWidget,
              const SizedBox(height: 4),
              Align(alignment: Alignment.centerRight, child: valueWidget),
            ],
          );
        }
        return Row(
          crossAxisAlignment: CrossAxisAlignment.center,
          children: [
            Expanded(flex: 3, child: labelWidget),
            const SizedBox(width: 12),
            Expanded(flex: 3, child: valueWidget),
          ],
        );
      },
    );
  }
}

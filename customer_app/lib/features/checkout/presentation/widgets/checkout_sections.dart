import 'package:flutter/material.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';

import '../../../../core/commerce/commerce_models.dart';
import '../../../../core/models/product_card_data.dart';
import '../../../../core/theme/app_colors.dart';
import '../../../../core/theme/app_motion.dart';
import '../../../../core/widgets/animated_number.dart';
import '../../../../core/widgets/store_card.dart';
import '../../../../core/widgets/store_logo.dart';
import '../../../cart/domain/cart_models.dart';
import '../../../home/data/models/home_metadata.dart';
import '../../domain/checkout_models.dart';
import '../providers/checkout_draft_provider.dart';

/// Size changes over the 200 ms standard motion; with reduced motion the
/// new size applies at once (AnimatedSize cannot run with a zero duration).
class CheckoutResize extends StatelessWidget {
  const CheckoutResize({
    super.key,
    required this.child,
    this.alignment = Alignment.topCenter,
  });
  final Widget child;
  final AlignmentGeometry alignment;

  @override
  Widget build(BuildContext context) {
    final duration = AppMotion.of(context);
    return duration == Duration.zero
        ? child
        : AnimatedSize(
            duration: duration,
            curve: AppMotion.curve,
            alignment: alignment,
            child: child,
          );
  }
}

/// Section heading used between Checkout cards.
class CheckoutSectionHeader extends StatelessWidget {
  const CheckoutSectionHeader(this.text, {super.key});
  final String text;

  @override
  Widget build(BuildContext context) => Padding(
    padding: const EdgeInsets.fromLTRB(4, 0, 4, 8),
    child: Semantics(
      header: true,
      child: Text(
        text,
        style: const TextStyle(
          fontSize: 15,
          height: 1.3,
          fontWeight: FontWeight.w700,
          color: AppColors.textPrimary,
        ),
      ),
    ),
  );
}

/// The Checkout card: Pearl White surface, soft border, 16 px radius.
class CheckoutCard extends StatelessWidget {
  const CheckoutCard({
    super.key,
    required this.child,
    this.padding = const EdgeInsets.all(14),
  });
  final Widget child;
  final EdgeInsetsGeometry padding;

  @override
  Widget build(BuildContext context) => Container(
    width: double.infinity,
    padding: padding,
    decoration: BoxDecoration(
      color: AppColors.surface,
      border: Border.all(color: AppColors.border),
      borderRadius: BorderRadius.circular(16),
      boxShadow: const [
        BoxShadow(
          color: AppColors.shadowXs,
          blurRadius: 8,
          offset: Offset(0, 2),
        ),
      ],
    ),
    child: child,
  );
}

/// Inline validation message under a section.
class CheckoutValidationText extends StatelessWidget {
  const CheckoutValidationText(this.text, {super.key});
  final String text;

  @override
  Widget build(BuildContext context) => Padding(
    padding: const EdgeInsets.only(top: 8, left: 4),
    child: Row(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        const Padding(
          padding: EdgeInsets.only(top: 1),
          child: Icon(
            LucideIcons.circleAlert,
            size: 14,
            color: AppColors.error,
          ),
        ),
        const SizedBox(width: 6),
        Expanded(
          child: Text(
            text,
            style: const TextStyle(
              color: AppColors.error,
              fontSize: 12,
              height: 1.4,
            ),
          ),
        ),
      ],
    ),
  );
}

/// Radio-style indicator: Blueberry Purple when selected.
class CheckoutRadio extends StatelessWidget {
  const CheckoutRadio({
    super.key,
    required this.selected,
    this.selectionColor = AppColors.primary,
  });
  final bool selected;
  final Color selectionColor;

  @override
  Widget build(BuildContext context) => AnimatedContainer(
    duration: AppMotion.of(context),
    curve: AppMotion.curve,
    width: 20,
    height: 20,
    decoration: BoxDecoration(
      shape: BoxShape.circle,
      color: selected ? selectionColor : AppColors.surface,
      border: Border.all(
        color: selected ? selectionColor : AppColors.borderStrong,
        width: 1.5,
      ),
    ),
    alignment: Alignment.center,
    child: AnimatedOpacity(
      duration: AppMotion.of(context),
      opacity: selected ? 1 : 0,
      child: const Icon(LucideIcons.check, size: 12, color: AppColors.surface),
    ),
  );
}

/// A compact rounded selection card (fulfilment or payment). Selection
/// changes animate over 200 ms (instant with reduced motion).
class CheckoutChoiceTile extends StatelessWidget {
  const CheckoutChoiceTile({
    super.key,
    required this.title,
    required this.subtitle,
    required this.icon,
    required this.selected,
    required this.enabled,
    required this.onTap,
    this.selectionColor = AppColors.primary,
    this.selectionFill = AppColors.lavenderTint,
  });
  final String title, subtitle;
  final IconData icon;
  final bool selected, enabled;
  final VoidCallback onTap;
  final Color selectionColor, selectionFill;

  @override
  Widget build(BuildContext context) {
    final duration = AppMotion.of(context);
    final shownSubtitle = enabled ? subtitle : 'Unavailable';
    return Semantics(
      button: true,
      inMutuallyExclusiveGroup: true,
      selected: selected,
      enabled: enabled,
      label: '$title, $shownSubtitle',
      excludeSemantics: true,
      child: Opacity(
        opacity: enabled ? 1 : .55,
        child: Material(
          color: Colors.transparent,
          child: InkWell(
            onTap: enabled ? onTap : null,
            borderRadius: BorderRadius.circular(16),
            child: AnimatedContainer(
              duration: duration,
              curve: AppMotion.curve,
              constraints: const BoxConstraints(minHeight: 64),
              padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
              decoration: BoxDecoration(
                color: selected ? selectionFill : AppColors.surface,
                border: Border.all(
                  color: selected ? selectionColor : AppColors.border,
                  width: selected ? 1.5 : 1,
                ),
                borderRadius: BorderRadius.circular(16),
              ),
              child: Row(
                children: [
                  Container(
                    width: 36,
                    height: 36,
                    decoration: BoxDecoration(
                      color: AppColors.secondary.withValues(alpha: .1),
                      shape: BoxShape.circle,
                    ),
                    alignment: Alignment.center,
                    child: Icon(icon, size: 18, color: AppColors.secondary),
                  ),
                  const SizedBox(width: 10),
                  Expanded(
                    child: Column(
                      mainAxisSize: MainAxisSize.min,
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          title,
                          style: const TextStyle(
                            fontSize: 14,
                            height: 1.3,
                            fontWeight: FontWeight.w700,
                            color: AppColors.textPrimary,
                          ),
                        ),
                        if (shownSubtitle.isNotEmpty)
                          Text(
                            shownSubtitle,
                            style: const TextStyle(
                              fontSize: 11,
                              height: 1.4,
                              color: AppColors.textBody,
                            ),
                          ),
                      ],
                    ),
                  ),
                  const SizedBox(width: 8),
                  CheckoutRadio(
                    selected: selected,
                    selectionColor: selectionColor,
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

/// Fixed delivery method, without an unnecessary selection control.
class CheckoutDeliveryCard extends StatelessWidget {
  const CheckoutDeliveryCard({super.key});
  @override
  Widget build(BuildContext context) => const CheckoutCard(
    key: Key('checkout-delivery'),
    child: Row(
      children: [
        Icon(LucideIcons.truck, size: 20, color: AppColors.secondary),
        SizedBox(width: 12),
        Expanded(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                'Home Delivery',
                style: TextStyle(
                  fontSize: 14,
                  fontWeight: FontWeight.w700,
                  color: AppColors.textPrimary,
                ),
              ),
              Text(
                'Delivered to your selected address',
                style: TextStyle(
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
  );
}

/// One store card: logo, name, address once, the trusted open-status pill,
/// with no pickup instructions.
class CheckoutStoreCard extends StatelessWidget {
  const CheckoutStoreCard({super.key, required this.cart});
  final StoreCart cart;

  @override
  Widget build(BuildContext context) {
    final store = cart.lines.first.details.store;
    final status = store?.openStatus;
    final state =
        status?.source == HomeDataSource.demo ||
            status?.source == HomeDataSource.verified
        ? status!.status
        : StoreOpenState.unknown;
    final address = cart.address?.trim();
    final hasAddress = address != null && address.isNotEmpty;
    return CheckoutCard(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              StoreLogo(
                key: ValueKey('checkout-store-logo-${cart.storeId}'),
                logoUrl: store?.logoUrl,
                size: 40,
              ),
              const SizedBox(width: 12),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      cart.name,
                      key: const Key('checkout-boutique-name'),
                      style: const TextStyle(
                        fontSize: 15,
                        height: 1.25,
                        fontWeight: FontWeight.w700,
                        color: AppColors.textPrimary,
                      ),
                    ),
                    if (hasAddress) ...[
                      const SizedBox(height: 3),
                      Text(
                        address,
                        key: const Key('checkout-store-address'),
                        style: const TextStyle(
                          fontSize: 12,
                          height: 1.4,
                          color: AppColors.textBody,
                        ),
                      ),
                    ],
                    if (state != StoreOpenState.unknown) ...[
                      const SizedBox(height: 6),
                      StoreOpenStatusBadge(openState: state),
                    ],
                  ],
                ),
              ),
            ],
          ),
        ],
      ),
    );
  }
}

/// The store's items in the Cart's visual language (read-only here).
class CheckoutItems extends StatelessWidget {
  const CheckoutItems({super.key, required this.cart});
  final StoreCart cart;

  @override
  Widget build(BuildContext context) => CheckoutCard(
    padding: const EdgeInsets.all(12),
    child: Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        for (var i = 0; i < cart.lines.length; i++) ...[
          if (i > 0) const SizedBox(height: 14),
          CheckoutItemLine(line: cart.lines[i]),
        ],
      ],
    ),
  );
}

class CheckoutItemLine extends StatelessWidget {
  const CheckoutItemLine({super.key, required this.line});
  final CartLine line;

  @override
  Widget build(BuildContext context) {
    final product = line.details.product;
    final largeText = MediaQuery.textScalerOf(context).scale(14) > 21;
    final unit = line.unitPrice;
    final discount = ProductCardData.fromMoney(
      product,
      money: unit,
    ).discountPercent;
    final original = discount == null ? null : unit.originalUnitMinor;
    final color = line.variant?.colorName?.trim();
    final size = line.variant?.size?.trim();
    final swatch = line.variant?.colorArgb;
    final total = Money.formatMinor(unit.currency, line.totalMinor);
    return Row(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        ClipRRect(
          borderRadius: BorderRadius.circular(12),
          child: SizedBox(
            width: 64,
            height: 76,
            child: _thumbnail(line.image, product.name),
          ),
        ),
        const SizedBox(width: 12),
        Expanded(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                product.brand.toUpperCase(),
                maxLines: largeText ? null : 1,
                overflow: largeText ? null : TextOverflow.ellipsis,
                style: const TextStyle(
                  fontSize: 10,
                  height: 1.4,
                  fontWeight: FontWeight.w800,
                  color: AppColors.textBody,
                  letterSpacing: .2,
                ),
              ),
              Text(
                product.name,
                key: Key('checkout-product-${line.selection.productId}'),
                maxLines: largeText ? null : 2,
                overflow: largeText ? null : TextOverflow.ellipsis,
                style: const TextStyle(
                  fontSize: 14,
                  height: 1.25,
                  fontWeight: FontWeight.w600,
                  color: AppColors.textPrimary,
                ),
              ),
              if ((color?.isNotEmpty ?? false) || (size?.isNotEmpty ?? false))
                Padding(
                  padding: const EdgeInsets.only(top: 6),
                  child: Wrap(
                    spacing: 6,
                    runSpacing: 6,
                    children: [
                      if (color != null && color.isNotEmpty)
                        _OptionTag(
                          label: 'Color',
                          value: color,
                          swatch: swatch == null ? null : Color(swatch),
                        ),
                      if (size != null && size.isNotEmpty)
                        _OptionTag(label: 'Size', value: size),
                    ],
                  ),
                ),
              const SizedBox(height: 6),
              Semantics(
                label:
                    '${unit.formatted} each'
                    '${original == null ? '' : ', was ${Money.formatMinor(unit.currency, original)}, $discount% off'}'
                    ', quantity ${line.quantity}, item total $total',
                excludeSemantics: true,
                child: Wrap(
                  crossAxisAlignment: WrapCrossAlignment.center,
                  spacing: 6,
                  runSpacing: 2,
                  children: [
                    Text(
                      unit.formatted,
                      key: Key('checkout-unit-${line.selection.productId}'),
                      style: const TextStyle(
                        fontSize: 14,
                        height: 1.4,
                        fontWeight: FontWeight.w700,
                        color: AppColors.textPrimary,
                        fontFeatures: [FontFeature.tabularFigures()],
                      ),
                    ),
                    if (original != null) ...[
                      Text(
                        Money.formatMinor(unit.currency, original),
                        style: const TextStyle(
                          fontSize: 12,
                          height: 1.4,
                          color: AppColors.textMuted,
                          decoration: TextDecoration.lineThrough,
                          decorationColor: AppColors.textMuted,
                        ),
                      ),
                      Text(
                        '$discount% off',
                        style: const TextStyle(
                          fontSize: 11,
                          height: 1.4,
                          fontWeight: FontWeight.w700,
                          color: AppColors.primary,
                        ),
                      ),
                    ],
                  ],
                ),
              ),
              ExcludeSemantics(
                child: Wrap(
                  alignment: WrapAlignment.spaceBetween,
                  crossAxisAlignment: WrapCrossAlignment.center,
                  spacing: 12,
                  runSpacing: 2,
                  children: [
                    Text(
                      'Qty ${line.quantity}',
                      key: Key('checkout-qty-${line.selection.productId}'),
                      style: const TextStyle(
                        fontSize: 12,
                        height: 1.4,
                        color: AppColors.textBody,
                      ),
                    ),
                    Text.rich(
                      TextSpan(
                        text: 'Item total ',
                        style: const TextStyle(
                          fontSize: 12,
                          color: AppColors.textBody,
                        ),
                        children: [
                          TextSpan(
                            text: total,
                            style: const TextStyle(
                              fontSize: 13,
                              fontWeight: FontWeight.w700,
                              color: AppColors.textPrimary,
                              fontFeatures: [FontFeature.tabularFigures()],
                            ),
                          ),
                        ],
                      ),
                      key: Key('checkout-line-${line.selection.productId}'),
                      style: const TextStyle(height: 1.4),
                    ),
                  ],
                ),
              ),
            ],
          ),
        ),
      ],
    );
  }

  Widget _thumbnail(String url, String label) {
    Widget unavailable(BuildContext context, Object error, StackTrace? stack) =>
        const ColoredBox(
          color: AppColors.surfaceSubtle,
          child: Center(
            child: Icon(
              LucideIcons.shirt,
              size: 22,
              color: AppColors.textMuted,
            ),
          ),
        );
    return url.startsWith('assets/')
        ? Image.asset(
            url,
            fit: BoxFit.cover,
            semanticLabel: label,
            cacheWidth: 160,
            errorBuilder: unavailable,
          )
        : Image.network(
            url,
            fit: BoxFit.cover,
            semanticLabel: label,
            cacheWidth: 160,
            errorBuilder: unavailable,
          );
  }
}

class _OptionTag extends StatelessWidget {
  const _OptionTag({required this.label, required this.value, this.swatch});
  final String label, value;
  final Color? swatch;

  @override
  Widget build(BuildContext context) => Container(
    padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
    decoration: BoxDecoration(
      color: AppColors.surfaceSubtle,
      borderRadius: BorderRadius.circular(8),
      border: Border.all(color: AppColors.border),
    ),
    child: Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        if (swatch case final color?) ...[
          Container(
            width: 10,
            height: 10,
            decoration: BoxDecoration(
              color: color,
              shape: BoxShape.circle,
              border: Border.all(color: AppColors.borderStrong, width: .5),
            ),
          ),
          const SizedBox(width: 5),
        ],
        Flexible(
          child: Text.rich(
            TextSpan(
              text: '$label · ',
              style: const TextStyle(color: AppColors.textBody),
              children: [
                TextSpan(
                  text: value,
                  style: const TextStyle(
                    fontWeight: FontWeight.w700,
                    color: AppColors.textPrimary,
                  ),
                ),
              ],
            ),
            style: const TextStyle(fontSize: 12, height: 1.3),
          ),
        ),
      ],
    ),
  );
}

/// Payment preview rows. Only methods the (preview) capabilities allow for
/// the chosen fulfilment are listed; COD is never offered for pickup.
class CheckoutPaymentSelector extends StatelessWidget {
  const CheckoutPaymentSelector({
    super.key,
    required this.draft,
    required this.capabilities,
    required this.onSelect,
    this.live = false,
  });
  final CheckoutDraft draft;
  final CheckoutCapabilities capabilities;
  final ValueChanged<CheckoutPaymentMethod> onSelect;
  final bool live;

  static Widget _note(String text, {Key? key}) => CheckoutCard(
    key: key,
    child: Row(
      children: [
        const Icon(LucideIcons.info, size: 16, color: AppColors.secondary),
        const SizedBox(width: 8),
        Expanded(
          child: Text(
            text,
            style: const TextStyle(
              fontSize: 13,
              height: 1.4,
              color: AppColors.textBody,
            ),
          ),
        ),
      ],
    ),
  );

  @override
  Widget build(BuildContext context) {
    final fulfillment = draft.fulfillment;
    if (live) {
      return _note(
        'Payment availability is not confirmed. Checkout is not connected yet.',
      );
    }
    if (fulfillment != FulfillmentMethod.homeDelivery) {
      return _note('Home Delivery is required.');
    }
    final available = CheckoutPaymentMethod.values
        .where((method) => capabilities.allowsPayment(fulfillment!, method))
        .toList();
    if (available.isEmpty) {
      return _note('No payment option is available for this method.');
    }
    final preview = !capabilities.isVerified;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        for (final method in available) ...[
          if (method != available.first) const SizedBox(height: 8),
          CheckoutChoiceTile(
            key: Key('checkout-payment-${method.name}'),
            title: method == CheckoutPaymentMethod.online
                ? 'Online Payment'
                : 'Cash on Delivery',
            subtitle: switch (method) {
              CheckoutPaymentMethod.online =>
                preview ? 'Preview · no payment details collected' : '',
              CheckoutPaymentMethod.cashOnDelivery =>
                preview ? 'Preview · home delivery only' : 'Home delivery only',
            },
            icon: method == CheckoutPaymentMethod.online
                ? LucideIcons.creditCard
                : LucideIcons.banknote,
            selected: draft.payment == method,
            enabled: true,
            onTap: () => onSelect(method),
          ),
        ],
      ],
    );
  }
}

/// Subtotal-led summary. Fees and taxes read "Calculated at checkout" until
/// a complete matching quote exists; Total payable appears only then.
class CheckoutSummary extends StatelessWidget {
  const CheckoutSummary({
    super.key,
    required this.pricing,
    required this.draft,
    required this.itemCount,
  });
  final CheckoutPricing? pricing;
  final CheckoutDraft draft;
  final int itemCount;

  static const pending = 'Calculated at checkout';

  @override
  Widget build(BuildContext context) {
    final quote = pricing?.quote;
    final subtotal = pricing?.subtotal;
    final total = pricing?.total;
    const valueStyle = TextStyle(
      fontSize: 13,
      height: 1.4,
      fontWeight: FontWeight.w600,
      color: AppColors.textPrimary,
      fontFeatures: [FontFeature.tabularFigures()],
    );
    Widget row(String label, Widget value, {Key? key}) => Padding(
      key: key,
      padding: const EdgeInsets.only(top: 10),
      child: Wrap(
        alignment: WrapAlignment.spaceBetween,
        crossAxisAlignment: WrapCrossAlignment.center,
        spacing: 12,
        runSpacing: 2,
        children: [
          Text(
            label,
            style: const TextStyle(
              fontSize: 13,
              height: 1.4,
              color: AppColors.textBody,
            ),
          ),
          value,
        ],
      ),
    );
    Widget money(Money? amount, {Key? key, String prefix = ''}) =>
        amount == null
        ? Text(
            pending,
            key: key,
            style: const TextStyle(
              fontSize: 12,
              height: 1.4,
              fontWeight: FontWeight.w500,
              color: AppColors.textSecondary,
            ),
          )
        : prefix.isEmpty
        ? AnimatedNumber.money(amount, key: key, style: valueStyle)
        : Text('$prefix${amount.formatted}', key: key, style: valueStyle);
    final fee = quote?.fulfillmentFee;
    final tax = quote?.tax;
    return CheckoutCard(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Wrap(
            alignment: WrapAlignment.spaceBetween,
            crossAxisAlignment: WrapCrossAlignment.center,
            spacing: 12,
            runSpacing: 2,
            children: [
              Text(
                'Items subtotal ($itemCount ${itemCount == 1 ? 'item' : 'items'})',
                style: const TextStyle(
                  fontSize: 14,
                  height: 1.4,
                  fontWeight: FontWeight.w600,
                  color: AppColors.textPrimary,
                ),
              ),
              subtotal == null
                  ? const Text('Review items in Cart', style: valueStyle)
                  : AnimatedNumber.money(
                      subtotal,
                      key: const Key('checkout-subtotal'),
                      style: const TextStyle(
                        fontSize: 18,
                        height: 1.3,
                        fontWeight: FontWeight.w800,
                        color: AppColors.textPrimary,
                        fontFeatures: [FontFeature.tabularFigures()],
                      ),
                    ),
            ],
          ),
          row('Delivery fee', money(fee, key: const Key('checkout-fee'))),
          if (tax == null || tax.unitMinor > 0)
            row('Taxes', money(tax, key: const Key('checkout-tax'))),

          if (quote?.includedTax case final incTax?
              when incTax.unitMinor > 0) ...[
            row(
              'Included GST',
              Text(
                incTax.formatted,
                key: const Key('checkout-included-tax'),
                style: valueStyle,
              ),
            ),
            if ((quote?.cgst, quote?.sgst) case (final cgst?, final sgst?))
              Padding(
                padding: const EdgeInsets.only(top: 2, left: 4),
                child: Text(
                  'CGST ${cgst.formatted} + SGST ${sgst.formatted}',
                  key: const Key('checkout-gst-breakdown'),
                  style: const TextStyle(
                    fontSize: 11,
                    height: 1.3,
                    color: AppColors.textSecondary,
                  ),
                ),
              )
            else if (quote?.igst case final igst?)
              Padding(
                padding: const EdgeInsets.only(top: 2, left: 4),
                child: Text(
                  'IGST ${igst.formatted}',
                  key: const Key('checkout-gst-breakdown'),
                  style: const TextStyle(
                    fontSize: 11,
                    height: 1.3,
                    color: AppColors.textSecondary,
                  ),
                ),
              ),
          ],

          if (quote?.otherCharges case final other? when other.unitMinor > 0)
            row('Other charges', money(other)),
          if (quote?.discount case final discount? when discount.unitMinor > 0)
            row('Discount', money(discount, prefix: '−')),
          const SizedBox(height: 12),
          AnimatedSwitcher(
            duration: AppMotion.of(context),
            switchInCurve: AppMotion.curve,
            switchOutCurve: AppMotion.curve,
            child: total == null
                ? Container(
                    key: const Key('checkout-total-pending'),
                    padding: const EdgeInsets.all(10),
                    decoration: BoxDecoration(
                      color: AppColors.lavenderTint.withValues(alpha: .5),
                      borderRadius: BorderRadius.circular(12),
                    ),
                    child: const Row(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Icon(
                          LucideIcons.info,
                          size: 15,
                          color: AppColors.secondary,
                        ),
                        SizedBox(width: 8),
                        Expanded(
                          child: Text(
                            'Total payable appears once delivery fees and taxes are confirmed.',
                            style: TextStyle(
                              fontSize: 12,
                              height: 1.4,
                              color: AppColors.textSecondary,
                            ),
                          ),
                        ),
                      ],
                    ),
                  )
                : Column(
                    key: const ValueKey('checkout-total-ready'),
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      Wrap(
                        alignment: WrapAlignment.spaceBetween,
                        crossAxisAlignment: WrapCrossAlignment.center,
                        spacing: 12,
                        children: [
                          const Text(
                            'Total payable',
                            style: TextStyle(
                              fontSize: 16,
                              height: 1.4,
                              fontWeight: FontWeight.w700,
                              color: AppColors.textPrimary,
                            ),
                          ),
                          AnimatedNumber.money(
                            total,
                            key: const Key('checkout-total'),
                            style: const TextStyle(
                              fontSize: 18,
                              height: 1.3,
                              fontWeight: FontWeight.w800,
                              color: AppColors.textPrimary,
                              fontFeatures: [FontFeature.tabularFigures()],
                            ),
                          ),
                        ],
                      ),
                      if (quote?.isSample == true)
                        const Padding(
                          padding: EdgeInsets.only(top: 4),
                          child: Text(
                            'Sample quote · not a payable amount',
                            style: TextStyle(
                              fontSize: 11,
                              color: AppColors.textBody,
                            ),
                          ),
                        ),
                    ],
                  ),
          ),
        ],
      ),
    );
  }
}

import 'package:flutter/material.dart';
import 'package:intl/intl.dart';
import 'package:go_router/go_router.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';

import '../../../../core/theme/app_colors.dart';
import '../../../checkout/domain/checkout_models.dart';
import '../../domain/models/order_list_entry.dart';
import '../../domain/models/order_details_amounts.dart';
import 'order_status_badge.dart';
import 'delivery_partner_contact_card.dart';
import 'orders_cards.dart';

class OrderDetailsContent extends StatelessWidget {
  const OrderDetailsContent({super.key, required this.order});
  final OrderListEntry order;
  @override
  Widget build(BuildContext context) => Container(
    width: double.infinity,
    decoration: const BoxDecoration(
      color: AppColors.surface,
      borderRadius: BorderRadius.vertical(top: Radius.circular(28)),
      boxShadow: [
        BoxShadow(
          color: AppColors.shadowMd,
          blurRadius: 32,
          offset: Offset(0, -4),
        ),
      ],
    ),
    padding: const EdgeInsets.fromLTRB(24, 24, 24, 28),
    child: Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        if (order.isSample) ...[
          const Text(
            'DEVELOPMENT PREVIEW · SAMPLE ORDER',
            style: TextStyle(
              fontSize: 11,
              height: 1.5,
              letterSpacing: .4,
              fontWeight: FontWeight.w800,
              color: AppColors.primaryDark,
            ),
          ),
          const SizedBox(height: 6),
          const Text(
            'Preview only. No order has been placed and no payment was processed.',
            style: TextStyle(
              fontSize: 12,
              height: 1.5,
              color: AppColors.textBody,
            ),
          ),
          const SizedBox(height: 24),
        ],
        _OrderIdentity(order: order),
        const SizedBox(height: 24),
        OrderDetailsItems(order: order),
        const SizedBox(height: 24),
        _OrderFulfillment(order: order),
        const SizedBox(height: 24),
        _OrderPayment(order: order),
        const SizedBox(height: 24),
        OrderDetailsSummary(order: order),
        const SizedBox(height: 24),
        OrderEventsTimeline(order: order),
        if (order.cancellationReason != null) ...[
          const SizedBox(height: 16),
          _CancellationReasonBox(order: order),
        ],
      ],
    ),
  );
}

class _CancellationReasonBox extends StatelessWidget {
  const _CancellationReasonBox({required this.order});
  final OrderListEntry order;

  @override
  Widget build(BuildContext context) {
    final isReq = order.cancellationRequested;
    final style = isReq
        ? OrderStatusStyle.cancellationRequested
        : OrderStatusStyle.cancelled;

    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
      decoration: BoxDecoration(
        color: style.backgroundColor,
        borderRadius: BorderRadius.circular(12),
        border: Border.all(
          color: style.color.withValues(alpha: 0.25),
          width: 1,
        ),
      ),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Icon(style.icon, size: 16, color: style.color),
          const SizedBox(width: 10),
          Expanded(
            child: Text(
              '${isReq ? "Cancellation requested · review pending" : "Cancellation reason"}: ${order.cancellationReason}',
              style: TextStyle(
                fontSize: 13,
                fontWeight: FontWeight.w600,
                color: style.color,
                height: 1.4,
              ),
            ),
          ),
        ],
      ),
    );
  }
}

class _OrderIdentity extends StatelessWidget {
  const _OrderIdentity({required this.order});
  final OrderListEntry order;
  @override
  Widget build(BuildContext context) {
    final identity = Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(
          order.storeName,
          key: const Key('order-details-boutique'),
          style: const TextStyle(
            fontSize: 16,
            height: 1.4,
            fontWeight: FontWeight.w700,
            color: AppColors.textPrimary,
          ),
        ),
        const SizedBox(height: 6),
        OrderStatusBadge.fromOrder(order),
      ],
    );
    final eta =
        order.estimatedDelivery != null &&
            order.fulfillment == FulfillmentMethod.homeDelivery &&
            order.status != OrderListStatus.cancelled
        ? Container(
            padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 6),
            decoration: BoxDecoration(
              color: order.status == OrderListStatus.delivered
                  ? AppColors.orderDeliveredBg
                  : AppColors.lavenderTint,
              borderRadius: BorderRadius.circular(999),
            ),
            child: Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                Icon(
                  LucideIcons.clock,
                  size: 14,
                  color: order.status == OrderListStatus.delivered
                      ? AppColors.orderDelivered
                      : AppColors.primary,
                ),
                const SizedBox(width: 6),
                Flexible(
                  child: Text(
                    '${order.isSample ? 'Sample · ' : ''}${order.estimatedDelivery}',
                    style: TextStyle(
                      fontSize: 13,
                      height: 1.4,
                      fontWeight: FontWeight.w700,
                      color: order.status == OrderListStatus.delivered
                          ? AppColors.orderDelivered
                          : AppColors.primaryDark,
                    ),
                  ),
                ),
              ],
            ),
          )
        : null;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        LayoutBuilder(
          builder: (context, constraints) =>
              constraints.maxWidth < 310 ||
                  MediaQuery.textScalerOf(context).scale(13) > 20
              ? Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    identity,
                    if (eta != null) ...[const SizedBox(height: 12), eta],
                  ],
                )
              : Row(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Expanded(child: identity),
                    if (eta != null) ...[
                      const SizedBox(width: 12),
                      Flexible(child: eta),
                    ],
                  ],
                ),
        ),
        const SizedBox(height: 12),
        Text(
          '${order.isSample ? 'Sample order' : 'Order'} #${order.id}',
          key: const Key('order-details-reference'),
          style: const TextStyle(
            fontSize: 13,
            height: 1.5,
            fontWeight: FontWeight.w600,
            color: AppColors.primaryDark,
          ),
        ),
        Text(
          order.dateLabel ??
              (order.placedAt == null
                  ? 'Order date not supplied'
                  : DateFormat.yMMMd().format(order.placedAt!)),
          style: const TextStyle(
            fontSize: 12,
            height: 1.5,
            color: AppColors.textBody,
          ),
        ),
        if (order.storeAddress?.trim().isNotEmpty ?? false) ...[
          const SizedBox(height: 12),
          Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              const Icon(
                LucideIcons.store,
                size: 18,
                color: AppColors.secondary,
              ),
              const SizedBox(width: 10),
              Expanded(
                child: Text(
                  order.storeAddress!,
                  style: const TextStyle(
                    fontSize: 13,
                    height: 1.5,
                    color: AppColors.textBody,
                  ),
                ),
              ),
            ],
          ),
        ],
      ],
    );
  }
}

class _DetailsSurface extends StatelessWidget {
  const _DetailsSurface({required this.title, required this.child});
  final String title;
  final Widget child;
  @override
  Widget build(BuildContext context) => Container(
    padding: const EdgeInsets.all(16),
    decoration: BoxDecoration(
      color: AppColors.surface,
      borderRadius: BorderRadius.circular(16),
      border: Border.all(color: AppColors.border),
    ),
    child: Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Text(
          title,
          style: const TextStyle(
            fontSize: 15,
            height: 1.4,
            fontWeight: FontWeight.w800,
            color: AppColors.textPrimary,
          ),
        ),
        const SizedBox(height: 16),
        child,
      ],
    ),
  );
}

class OrderDetailsItems extends StatelessWidget {
  const OrderDetailsItems({super.key, required this.order});
  final OrderListEntry order;
  @override
  Widget build(BuildContext context) => _DetailsSurface(
    title: 'Order items (${order.items.length})',
    child: Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        if (order.items.isEmpty)
          const Text(
            'Product details not supplied',
            style: TextStyle(fontSize: 13, color: AppColors.textBody),
          ),
        for (var i = 0; i < order.items.length; i++) ...[
          if (i > 0)
            const Padding(
              padding: EdgeInsets.symmetric(vertical: 16),
              child: Divider(height: 1, color: AppColors.divider),
            ),
          _HistoricalItem(item: order.items[i]),
        ],
      ],
    ),
  );
}

class _HistoricalItem extends StatelessWidget {
  const _HistoricalItem({required this.item});
  final OrderListItem item;
  @override
  Widget build(BuildContext context) {
    final variants = [
      if (item.color != null) 'Color: ${item.color}',
      if (item.size != null) 'Size: ${item.size}',
    ].join(' · ');
    return Row(
      key: ValueKey('order-details-item-${item.productId}'),
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        ClipRRect(
          borderRadius: BorderRadius.circular(10),
          child: SizedBox(
            width: 64,
            height: 80,
            child: OrderSnapshotImage(url: item.image, label: item.name),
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
                  fontSize: 14,
                  height: 1.4,
                  fontWeight: FontWeight.w600,
                  color: AppColors.textPrimary,
                ),
              ),
              if (variants.isNotEmpty)
                Text(
                  variants,
                  style: const TextStyle(
                    fontSize: 12,
                    height: 1.5,
                    color: AppColors.textBody,
                  ),
                ),
              Text(
                'Quantity: ${item.quantity}',
                style: const TextStyle(
                  fontSize: 12,
                  height: 1.5,
                  color: AppColors.textBody,
                ),
              ),
              Text(
                item.unitPrice == null
                    ? 'Unit price not supplied'
                    : '${ordersMoneyLabel(item.unitPrice!)} each',
                style: const TextStyle(
                  fontSize: 12,
                  height: 1.5,
                  color: AppColors.textBody,
                ),
              ),
              Text(
                item.lineTotal == null
                    ? 'Line price not supplied'
                    : 'Line total · ${ordersMoneyLabel(item.lineTotal!)}',
                style: const TextStyle(
                  fontSize: 13,
                  height: 1.5,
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

class _OrderFulfillment extends StatelessWidget {
  const _OrderFulfillment({required this.order});
  final OrderListEntry order;
  @override
  Widget build(BuildContext context) {
    final pickup = order.fulfillment == FulfillmentMethod.storePickup;
    final address = order.deliveryAddress;
    final parts = [
      address?.name,
      address?.line1,
      address?.city,
      address?.region,
      address?.postalCode,
    ].whereType<String>().where((part) => part.trim().isNotEmpty).toList();
    return _DetailsSurface(
      title: pickup ? 'Store Pickup' : 'Home Delivery',
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          const Icon(LucideIcons.mapPin, size: 20, color: AppColors.secondary),
          const SizedBox(width: 12),
          Expanded(
            child: Text(
              pickup
                  ? ((order.storeAddress?.trim().isNotEmpty ?? false)
                        ? order.storeAddress!
                        : 'Pickup address not supplied')
                  : (parts.isEmpty
                        ? 'Delivery address not supplied'
                        : parts.join(', ')),
              key: const Key('order-details-address'),
              style: const TextStyle(
                fontSize: 13,
                height: 1.5,
                color: AppColors.textBody,
              ),
            ),
          ),
        ],
      ),
    );
  }
}

class _OrderPayment extends StatelessWidget {
  const _OrderPayment({required this.order});
  final OrderListEntry order;
  @override
  Widget build(BuildContext context) => _DetailsSurface(
    title: 'Payment',
    child: Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Text(
          switch (order.paymentMethod) {
            CheckoutPaymentMethod.online => 'Online Payment',
            CheckoutPaymentMethod.cashOnDelivery => 'Cash on Delivery',
            null => 'Payment method not supplied',
          },
          style: const TextStyle(
            fontSize: 13,
            height: 1.5,
            fontWeight: FontWeight.w600,
            color: AppColors.textPrimary,
          ),
        ),
        const SizedBox(height: 4),
        Text(
          order.paymentStatus?.trim().isNotEmpty == true
              ? order.paymentStatus!
              : 'Payment status not supplied',
          key: const Key('order-details-payment-status'),
          style: const TextStyle(
            fontSize: 12,
            height: 1.5,
            color: AppColors.textBody,
          ),
        ),
      ],
    ),
  );
}

class OrderDetailsSummary extends StatelessWidget {
  const OrderDetailsSummary({super.key, required this.order});
  final OrderListEntry order;
  @override
  Widget build(BuildContext context) {
    final amounts = OrderDetailsAmounts.fromOrder(order);
    final charges = amounts.charges;
    return _DetailsSurface(
      title: 'Order Summary',
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          _HistoricalAmountRow(
            label: 'Subtotal',
            value: amounts.subtotal == null
                ? 'Not supplied'
                : ordersMoneyLabel(amounts.subtotal!),
          ),
          const SizedBox(height: 12),
          _HistoricalAmountRow(
            label: order.fulfillment == FulfillmentMethod.storePickup
                ? 'Pickup fee'
                : 'Delivery fee',
            value: charges?.fulfillmentFee == null
                ? 'Not supplied'
                : ordersMoneyLabel(charges!.fulfillmentFee!),
            valueColor: charges?.fulfillmentFee == null
                ? AppColors.textBody
                : AppColors.success,
          ),
          for (final (label, value) in [
            (
              charges?.taxIncluded == true ? 'Included GST' : 'Tax',
              charges?.tax,
            ),
            ('Other charges', charges?.otherCharges),
            ('Discount', charges?.discount),
          ])
            if (value != null && value.unitMinor > 0) ...[
              const SizedBox(height: 12),
              _HistoricalAmountRow(
                label: label,
                value:
                    '${label == 'Discount' ? '−' : ''}${ordersMoneyLabel(value)}',
              ),
            ],
          const Padding(
            padding: EdgeInsets.symmetric(vertical: 20),
            child: Divider(height: 1, color: AppColors.divider),
          ),
          _HistoricalAmountRow(
            label: 'Total payable',
            value: amounts.recordedTotal == null
                ? 'Not supplied'
                : ordersMoneyLabel(amounts.recordedTotal!),
            total: true,
          ),
          const SizedBox(height: 12),
          Text(
            order.isSample
                ? 'Sample recorded amount · no payment created'
                : 'Historical order amounts',
            style: const TextStyle(
              fontSize: 11,
              height: 1.5,
              color: AppColors.textBody,
            ),
          ),
          if (charges == null)
            const Text(
              'Charge breakdown not supplied',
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

class _HistoricalAmountRow extends StatelessWidget {
  const _HistoricalAmountRow({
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
        height: 1.4,
        fontWeight: total ? FontWeight.w700 : FontWeight.w400,
        color: total ? AppColors.textPrimary : AppColors.textBody,
      ),
    );
    final amount = Text(
      value,
      textAlign: TextAlign.right,
      style: TextStyle(
        fontSize: total ? 18 : 13,
        height: 1.4,
        fontWeight: total ? FontWeight.w800 : FontWeight.w500,
        color: valueColor,
        fontFeatures: const [FontFeature.tabularFigures()],
      ),
    );
    return LayoutBuilder(
      builder: (context, constraints) =>
          constraints.maxWidth < 240 ||
              MediaQuery.textScalerOf(context).scale(13) > 20
          ? Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [name, const SizedBox(height: 4), amount],
            )
          : Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Expanded(child: name),
                const SizedBox(width: 12),
                Flexible(child: amount),
              ],
            ),
    );
  }
}

/// Compatibility adapter for the legacy tracking page; names alone grant no contact.
class OrderCourierRow extends StatelessWidget {
  const OrderCourierRow({super.key, required this.order});
  final OrderListEntry order;
  @override
  Widget build(BuildContext context) => DeliveryPartnerContactCard(
    order: order,
    onSupport: () => context.push('/account/help'),
  );
}

String? formatOrderTimestamp(dynamic value) {
  if (value == null) return null;
  if (value is DateTime) {
    return DateFormat('d MMM yyyy · h:mm a').format(value.toLocal());
  }
  if (value is String) {
    final trimmed = value.trim();
    if (trimmed.isEmpty) return null;
    final parsed = DateTime.tryParse(trimmed);
    if (parsed != null) {
      return DateFormat('d MMM yyyy · h:mm a').format(parsed.toLocal());
    }
    return trimmed;
  }
  return null;
}

class OrderEventsTimeline extends StatefulWidget {
  const OrderEventsTimeline({super.key, required this.order});
  final OrderListEntry order;
  @override
  State<OrderEventsTimeline> createState() => _OrderEventsTimelineState();
}

class _OrderEventsTimelineState extends State<OrderEventsTimeline>
    with SingleTickerProviderStateMixin {
  late final _pulse = AnimationController(
    vsync: this,
    duration: const Duration(seconds: 2),
  );
  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    if (MediaQuery.disableAnimationsOf(context) ||
        MediaQuery.accessibleNavigationOf(context)) {
      _pulse.stop();
      _pulse.value = 1;
    } else if (!_pulse.isAnimating &&
        widget.order.status != OrderListStatus.cancelled &&
        widget.order.events.any(
          (event) => event.state == OrderEventState.current,
        )) {
      _pulse.repeat(reverse: true);
    }
  }

  @override
  void dispose() {
    _pulse.dispose();
    super.dispose();
  }

  List<OrderEventSnapshot> _resolveDisplayEvents(OrderListEntry order) {
    if (order.events.isEmpty) return const [];

    // Filter out any legacy 'Shipped' step from the primary MVP timeline
    final nonShipped = order.events
        .where(
          (e) =>
              e.label.toLowerCase() != 'shipped' &&
              e.id.toLowerCase() != 'shipped',
        )
        .toList();

    if (order.status == OrderListStatus.cancelled) {
      final cancelIndex = nonShipped.indexWhere(
        (e) => e.id == 'cancelled' || e.label.toLowerCase().contains('cancel'),
      );

      final List<OrderEventSnapshot> preceding;
      final OrderEventSnapshot cancelEvent;

      if (cancelIndex >= 0) {
        preceding = nonShipped
            .sublist(0, cancelIndex)
            .where((e) => e.state != OrderEventState.upcoming)
            .map(
              (e) => OrderEventSnapshot(
                id: e.id,
                label: e.label,
                state: OrderEventState.completed,
                timeLabel: formatOrderTimestamp(e.timeLabel),
              ),
            )
            .toList();

        final rawCancel = nonShipped[cancelIndex];
        final effectiveLabel = order.isCancelledByCustomer
            ? 'Cancelled by customer'
            : (rawCancel.label.toLowerCase() == 'cancelled by customer'
                  ? 'Cancelled'
                  : rawCancel.label);

        cancelEvent = OrderEventSnapshot(
          id: 'cancelled',
          label: effectiveLabel,
          state: OrderEventState.current,
          timeLabel: formatOrderTimestamp(
            rawCancel.timeLabel ?? order.cancelledAt,
          ),
        );
      } else {
        preceding = nonShipped
            .where(
              (e) =>
                  e.state == OrderEventState.completed ||
                  e.state == OrderEventState.current,
            )
            .map(
              (e) => OrderEventSnapshot(
                id: e.id,
                label: e.label,
                state: OrderEventState.completed,
                timeLabel: formatOrderTimestamp(e.timeLabel),
              ),
            )
            .toList();

        cancelEvent = OrderEventSnapshot(
          id: 'cancelled',
          label: order.isCancelledByCustomer
              ? 'Cancelled by customer'
              : 'Cancelled',
          state: OrderEventState.current,
          timeLabel: formatOrderTimestamp(order.cancelledAt),
        );
      }

      return [...preceding, cancelEvent];
    }

    if (order.cancellationRequested) {
      final completed = nonShipped
          .where((e) => e.state == OrderEventState.completed)
          .map(
            (e) => OrderEventSnapshot(
              id: e.id,
              label: e.label,
              state: OrderEventState.completed,
              timeLabel: formatOrderTimestamp(e.timeLabel),
            ),
          )
          .toList();

      final current =
          nonShipped
              .where((e) => e.state == OrderEventState.current)
              .map(
                (e) => OrderEventSnapshot(
                  id: 'cancellation_requested',
                  label: 'Cancellation Requested',
                  state: OrderEventState.current,
                  timeLabel: formatOrderTimestamp(
                    e.timeLabel ?? order.cancelledAt,
                  ),
                ),
              )
              .firstOrNull ??
          OrderEventSnapshot(
            id: 'cancellation_requested',
            label: 'Cancellation Requested',
            state: OrderEventState.current,
            timeLabel: formatOrderTimestamp(order.cancelledAt),
          );

      return [...completed, current];
    }

    return nonShipped
        .map(
          (e) => OrderEventSnapshot(
            id: e.id,
            label: e.label,
            state: e.state,
            timeLabel: formatOrderTimestamp(e.timeLabel),
          ),
        )
        .toList();
  }

  @override
  Widget build(BuildContext context) {
    final displayEvents = _resolveDisplayEvents(widget.order);
    final isCancelled = widget.order.status == OrderListStatus.cancelled;
    final heading = isCancelled
        ? '${widget.order.isSample ? 'Sample ' : ''}Order Activity'
        : '${widget.order.isSample ? 'Sample ' : ''}${widget.order.fulfillment == FulfillmentMethod.storePickup ? 'Pickup' : 'Delivery'} Timeline';

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Text(
          heading,
          style: const TextStyle(
            fontSize: 15,
            height: 1.4,
            fontWeight: FontWeight.w800,
            color: AppColors.textPrimary,
          ),
        ),
        const SizedBox(height: 16),
        if (displayEvents.isEmpty)
          const Text(
            'No order events supplied',
            style: TextStyle(
              fontSize: 13,
              height: 1.5,
              color: AppColors.textBody,
            ),
          ),
        for (var i = 0; i < displayEvents.length; i++)
          _event(displayEvents[i], i == displayEvents.length - 1),
      ],
    );
  }

  Widget _event(OrderEventSnapshot event, bool last) {
    final stackTime =
        MediaQuery.sizeOf(context).width < 400 ||
        MediaQuery.textScalerOf(context).scale(13) > 20;
    final completed = event.state == OrderEventState.completed;
    final current = event.state == OrderEventState.current;
    final isCancelEvent = event.label.toLowerCase().contains('cancel');
    final style = OrderStatusStyle.fromLabelOrId(event.label);

    final label = Text(
      event.label,
      style: TextStyle(
        fontSize: 13,
        height: 1.5,
        fontWeight: current
            ? FontWeight.w700
            : completed
            ? FontWeight.w600
            : FontWeight.w500,
        color: current
            ? style.color
            : completed
            ? AppColors.textPrimary
            : AppColors.textMuted,
      ),
    );
    final time = event.timeLabel == null
        ? null
        : Text(
            event.timeLabel!,
            style: TextStyle(
              fontSize: 11,
              height: 1.5,
              fontWeight: FontWeight.w600,
              color: current || completed
                  ? AppColors.textBody
                  : AppColors.textDisabled,
            ),
          );
    return Semantics(
      label:
          '${event.label}, ${event.state.name}${event.timeLabel == null ? '' : ', ${event.timeLabel}'}',
      child: Padding(
        padding: EdgeInsets.only(bottom: last ? 0 : 18),
        child: IntrinsicHeight(
          child: Row(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              SizedBox(
                width: 32,
                child: Stack(
                  clipBehavior: Clip.none,
                  children: [
                    if (!last)
                      Positioned(
                        top: 22,
                        bottom: -18,
                        left: 15.25,
                        width: 1.5,
                        child: ColoredBox(
                          color: completed
                              ? style.color.withValues(alpha: 0.3)
                              : AppColors.border,
                        ),
                      ),
                    Positioned(
                      top: 2,
                      left: current ? 5 : 6,
                      child: Container(
                        width: current ? 22 : 20,
                        height: current ? 22 : 20,
                        decoration: BoxDecoration(
                          shape: BoxShape.circle,
                          color: completed
                              ? style.color
                              : current
                              ? style.backgroundColor
                              : AppColors.surface,
                          border: completed
                              ? null
                              : Border.all(
                                  color: current
                                      ? style.color
                                      : AppColors.border,
                                  width: current ? 2 : 1.5,
                                ),
                          boxShadow:
                              current &&
                                  widget.order.status !=
                                      OrderListStatus.cancelled &&
                                  !isCancelEvent
                              ? [
                                  BoxShadow(
                                    color: style.color.withValues(
                                      alpha: .2 + .25 * _pulse.value,
                                    ),
                                    blurRadius: 8,
                                    spreadRadius: 1,
                                  ),
                                ]
                              : null,
                        ),
                        child: completed
                            ? Icon(style.icon, size: 11, color: Colors.white)
                            : current
                            ? Center(
                                child: Icon(
                                  style.icon,
                                  size: 11,
                                  color: style.color,
                                ),
                              )
                            : null,
                      ),
                    ),
                  ],
                ),
              ),
              const SizedBox(width: 12),
              Expanded(
                child: stackTime
                    ? Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          label,
                          if (time != null) ...[
                            const SizedBox(height: 2),
                            time,
                          ],
                        ],
                      )
                    : Row(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Expanded(child: label),
                          if (time != null) ...[
                            const SizedBox(width: 12),
                            time,
                          ],
                        ],
                      ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

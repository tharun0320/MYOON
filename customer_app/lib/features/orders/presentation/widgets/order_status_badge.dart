import 'package:flutter/material.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';

import '../../../../core/theme/app_colors.dart';
import '../../domain/models/order_list_entry.dart';

/// Centralized style descriptor for order status colors and icons across WearNow.
class OrderStatusStyle {
  const OrderStatusStyle({
    required this.color,
    required this.backgroundColor,
    required this.icon,
    required this.defaultLabel,
  });

  final Color color;
  final Color backgroundColor;
  final IconData icon;
  final String defaultLabel;

  static const placed = OrderStatusStyle(
    color: AppColors.orderPlaced,
    backgroundColor: AppColors.orderPlacedBg,
    icon: LucideIcons.clipboardList,
    defaultLabel: 'Placed',
  );

  static const confirmed = OrderStatusStyle(
    color: AppColors.orderConfirmed,
    backgroundColor: AppColors.orderConfirmedBg,
    icon: LucideIcons.circleCheck,
    defaultLabel: 'Confirmed',
  );

  static const packing = OrderStatusStyle(
    color: AppColors.orderPacking,
    backgroundColor: AppColors.orderPackingBg,
    icon: LucideIcons.package,
    defaultLabel: 'Packing',
  );

  static const readyForDelivery = OrderStatusStyle(
    color: AppColors.orderReadyForDelivery,
    backgroundColor: AppColors.orderReadyForDeliveryBg,
    icon: LucideIcons.packageCheck,
    defaultLabel: 'Ready for Delivery',
  );

  static const outForDelivery = OrderStatusStyle(
    color: AppColors.orderOutForDelivery,
    backgroundColor: AppColors.orderOutForDeliveryBg,
    icon: LucideIcons.truck,
    defaultLabel: 'Out for Delivery',
  );

  static const delivered = OrderStatusStyle(
    color: AppColors.orderDelivered,
    backgroundColor: AppColors.orderDeliveredBg,
    icon: LucideIcons.circleCheck,
    defaultLabel: 'Delivered',
  );

  static const cancelled = OrderStatusStyle(
    color: AppColors.orderCancelled,
    backgroundColor: AppColors.orderCancelledBg,
    icon: LucideIcons.circleX,
    defaultLabel: 'Cancelled',
  );

  static const cancellationRequested = OrderStatusStyle(
    color: AppColors.orderCancellationRequested,
    backgroundColor: AppColors.orderCancellationRequestedBg,
    icon: LucideIcons.circleAlert,
    defaultLabel: 'Cancellation Requested',
  );

  static OrderStatusStyle forStatus(
    OrderListStatus status, {
    bool cancellationRequested = false,
    String? label,
  }) {
    if (cancellationRequested) {
      return OrderStatusStyle.cancellationRequested;
    }
    final normalized = (label ?? '').trim().toLowerCase();
    if (normalized.contains('cancellation requested') ||
        normalized.contains('review pending')) {
      return OrderStatusStyle.cancellationRequested;
    }
    if (normalized.contains('ready for delivery')) {
      return OrderStatusStyle.readyForDelivery;
    }
    if (normalized.contains('ready for dispatch')) {
      return OrderStatusStyle.readyForDelivery;
    }

    return switch (status) {
      OrderListStatus.placed || OrderListStatus.pending => placed,
      OrderListStatus.confirmed => confirmed,
      OrderListStatus.packing || OrderListStatus.preparing => packing,
      OrderListStatus.readyForDispatch ||
      OrderListStatus.readyForDelivery => readyForDelivery,
      OrderListStatus.shipped || OrderListStatus.inTransit => outForDelivery,
      OrderListStatus.outForDelivery => outForDelivery,
      OrderListStatus.delivered => delivered,
      OrderListStatus.cancelled => cancelled,
      OrderListStatus.active => confirmed,
      OrderListStatus.unknown => const OrderStatusStyle(
        color: AppColors.textBody,
        backgroundColor: AppColors.surfaceSubtle,
        icon: LucideIcons.circleAlert,
        defaultLabel: 'Unknown',
      ),
    };
  }

  static OrderStatusStyle fromLabelOrId(String labelOrId) {
    final lower = labelOrId.trim().toLowerCase();
    if (lower.contains('cancellation request') ||
        lower.contains('review pending')) {
      return cancellationRequested;
    }
    if (lower.contains('cancel')) return cancelled;
    if (lower.contains('placed')) return placed;
    if (lower.contains('confirm')) return confirmed;
    if (lower.contains('pack') || lower.contains('prepar')) return packing;
    if (lower.contains('ready') || lower.contains('dispatch')) {
      return readyForDelivery;
    }
    if (lower.contains('out for delivery') ||
        lower.contains('out_for_delivery') ||
        lower.contains('transit')) {
      return outForDelivery;
    }
    if (lower.contains('deliver') || lower.contains('picked')) return delivered;
    return placed;
  }
}

/// Centralized, reusable order-status badge widget displaying distinct status
/// colors, icons, and text per MYOON Stage 3 specification.
class OrderStatusBadge extends StatelessWidget {
  const OrderStatusBadge({
    super.key,
    required this.status,
    this.label,
    this.cancellationRequested = false,
    this.compact = false,
  });

  factory OrderStatusBadge.fromOrder(
    OrderListEntry order, {
    Key? key,
    bool compact = false,
  }) {
    final isReq = order.cancellationRequested;
    return OrderStatusBadge(
      key: key,
      status: order.status,
      label: isReq ? 'Cancellation Requested' : order.statusLabel,
      cancellationRequested: isReq,
      compact: compact,
    );
  }

  final OrderListStatus status;
  final String? label;
  final bool cancellationRequested;
  final bool compact;

  @override
  Widget build(BuildContext context) {
    final style = OrderStatusStyle.forStatus(
      status,
      cancellationRequested: cancellationRequested,
      label: label,
    );
    final text = label?.trim().isNotEmpty == true
        ? label!.trim()
        : style.defaultLabel;

    return Container(
      padding: EdgeInsets.symmetric(
        horizontal: compact ? 8 : 10,
        vertical: compact ? 3 : 5,
      ),
      decoration: BoxDecoration(
        color: style.backgroundColor,
        borderRadius: BorderRadius.circular(999),
        border: Border.all(
          color: style.color.withValues(alpha: 0.20),
          width: 1,
        ),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.center,
        children: [
          Icon(style.icon, size: compact ? 12 : 13, color: style.color),
          const SizedBox(width: 5),
          Flexible(
            child: Text(
              text,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: TextStyle(
                fontSize: compact ? 11.5 : 12.5,
                height: 1.25,
                fontWeight: FontWeight.w700,
                color: style.color,
                letterSpacing: 0.1,
              ),
            ),
          ),
        ],
      ),
    );
  }
}

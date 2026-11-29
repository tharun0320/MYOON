import 'package:flutter/material.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';

import '../../../../core/theme/app_colors.dart';
import '../../../../core/widgets/press_effect.dart';
import '../../../checkout/domain/checkout_models.dart';
import '../../domain/models/order_list_entry.dart';
import 'order_status_badge.dart';

class OrderSnapshotImage extends StatelessWidget {
  const OrderSnapshotImage({super.key, required this.url, required this.label});
  final String? url;
  final String label;
  @override
  Widget build(BuildContext context) {
    const fallback = ColoredBox(
      color: AppColors.surfaceMuted,
      child: Icon(LucideIcons.image, size: 18, color: AppColors.textMuted),
    );
    if (url?.isNotEmpty != true) return fallback;
    if (url!.startsWith('assets/')) {
      return Image.asset(
        url!,
        fit: BoxFit.cover,
        semanticLabel: label,
        errorBuilder: (_, _, _) => fallback,
      );
    }
    return Image.network(
      url!,
      fit: BoxFit.cover,
      semanticLabel: label,
      loadingBuilder: (_, child, progress) => progress == null
          ? child
          : const ColoredBox(color: AppColors.surfaceMuted),
      errorBuilder: (_, _, _) => fallback,
    );
  }
}

/// Native translation of WN_UI/components/ui/OrderCard.jsx.
class WnOrderCard extends StatelessWidget {
  const WnOrderCard({
    super.key,
    required this.order,
    required this.onAction,
    this.onOpen,
  });
  final OrderListEntry order;
  final VoidCallback onAction;
  final VoidCallback? onOpen;
  @override
  Widget build(BuildContext context) {
    final delivered = order.status == OrderListStatus.delivered;
    final large = MediaQuery.textScalerOf(context).scale(13) > 20;
    final storeTitle = Text(
      order.storeName,
      style: const TextStyle(
        fontSize: 15,
        height: 1.3,
        fontWeight: FontWeight.w700,
        color: AppColors.textPrimary,
      ),
    );
    final referenceText =
        '${order.isSample ? 'Sample order' : 'Order'} #${order.id}';
    final referenceAndDate = _OrderReferenceAndDate(
      reference: referenceText,
      dateLabel: order.dateLabel,
    );
    final status = OrderStatusBadge.fromOrder(order);
    final action = TextButton(
      key: ValueKey('order-action-${order.id}'),
      onPressed: onAction,
      style: TextButton.styleFrom(
        foregroundColor: delivered
            ? AppColors.textPrimary
            : AppColors.primaryDark,
        minimumSize: const Size(0, 32),
        tapTargetSize: MaterialTapTargetSize.shrinkWrap,
        visualDensity: VisualDensity.compact,
        padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 4),
      ),
      child: const Text(
        'View Details',
        style: TextStyle(fontSize: 13, fontWeight: FontWeight.w600),
      ),
    );
    final total = Wrap(
      spacing: 6,
      runSpacing: 2,
      crossAxisAlignment: WrapCrossAlignment.center,
      children: [
        const Text(
          'Total payable',
          style: TextStyle(
            fontSize: 12.5,
            height: 1.3,
            fontWeight: FontWeight.w500,
            color: AppColors.textBody,
          ),
        ),
        Text(
          order.total == null ? 'Pending' : ordersMoneyLabel(order.total!),
          style: const TextStyle(
            fontSize: 15.5,
            height: 1.3,
            fontWeight: FontWeight.w700,
            color: AppColors.textPrimary,
            fontFeatures: [FontFeature.tabularFigures()],
          ),
        ),
      ],
    );
    final primaryItem = order.items.firstOrNull;
    final additionalCount = order.items.length > 1 ? order.items.length - 1 : 0;
    return Semantics(
      button: true,
      child: PressEffect(
        scale: .98,
        onTap: onOpen ?? onAction,
        child: Container(
          padding: const EdgeInsets.fromLTRB(16, 14, 16, 12),
          decoration: BoxDecoration(
            color: AppColors.surface,
            borderRadius: BorderRadius.circular(20),
            border: Border.all(color: AppColors.border),
            boxShadow: const [
              BoxShadow(
                color: AppColors.shadowSm,
                blurRadius: 8,
                offset: Offset(0, 2),
              ),
            ],
          ),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              if (large) ...[
                storeTitle,
                const SizedBox(height: 6),
                Align(alignment: Alignment.centerLeft, child: status),
                const SizedBox(height: 6),
                referenceAndDate,
              ] else ...[
                LayoutBuilder(
                  builder: (context, constraints) => Row(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Expanded(
                        child: Padding(
                          padding: const EdgeInsets.only(top: 2),
                          child: storeTitle,
                        ),
                      ),
                      const SizedBox(width: 10),
                      ConstrainedBox(
                        constraints: BoxConstraints(
                          maxWidth: constraints.maxWidth * .52,
                        ),
                        child: status,
                      ),
                    ],
                  ),
                ),
                const SizedBox(height: 4),
                referenceAndDate,
              ],
              const SizedBox(height: 10),
              if (primaryItem != null)
                _OrderCardItemSummary(
                  item: primaryItem,
                  additionalCount: additionalCount,
                )
              else
                const Text(
                  'Product details not supplied',
                  style: TextStyle(fontSize: 12, color: AppColors.textBody),
                ),
              const Padding(
                padding: EdgeInsets.only(top: 10, bottom: 8),
                child: Divider(height: 1, color: AppColors.divider),
              ),
              if (large) ...[
                total,
                const SizedBox(height: 4),
                Align(alignment: Alignment.centerRight, child: action),
              ] else
                Row(
                  children: [
                    Expanded(child: total),
                    const SizedBox(width: 8),
                    Flexible(
                      child: Align(
                        alignment: Alignment.centerRight,
                        child: action,
                      ),
                    ),
                  ],
                ),
            ],
          ),
        ),
      ),
    );
  }
}

class _OrderReferenceAndDate extends StatelessWidget {
  const _OrderReferenceAndDate({
    required this.reference,
    required this.dateLabel,
  });
  final String reference;
  final String? dateLabel;

  @override
  Widget build(BuildContext context) {
    const style = TextStyle(
      fontSize: 12,
      height: 1.4,
      color: AppColors.textBody,
    );
    final trimmedDate = dateLabel?.trim();
    if (trimmedDate == null || trimmedDate.isEmpty) {
      return Text(reference, style: style);
    }
    final combined = '$reference · $trimmedDate';
    return LayoutBuilder(
      builder: (context, constraints) {
        final painter = TextPainter(
          text: TextSpan(text: combined, style: style),
          textDirection: Directionality.of(context),
          textScaler: MediaQuery.textScalerOf(context),
          maxLines: 1,
        )..layout(maxWidth: constraints.maxWidth);
        final fitsSingleLine = !painter.didExceedMaxLines;
        painter.dispose();
        if (fitsSingleLine) {
          return Text(combined, style: style);
        }
        return Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(reference, style: style),
            const SizedBox(height: 2),
            Text(trimmedDate, style: style),
          ],
        );
      },
    );
  }
}

class _OrderCardItemSummary extends StatelessWidget {
  const _OrderCardItemSummary({
    required this.item,
    required this.additionalCount,
  });
  final OrderListItem item;
  final int additionalCount;

  @override
  Widget build(BuildContext context) {
    final specs = [
      if (item.size?.trim().isNotEmpty ?? false) 'Size: ${item.size!.trim()}',
      if (item.color?.trim().isNotEmpty ?? false)
        'Color: ${item.color!.trim()}',
      'Qty: ${item.quantity}',
    ].join(' · ');
    return Row(
      crossAxisAlignment: CrossAxisAlignment.center,
      children: [
        Container(
          width: 48,
          height: 48,
          decoration: BoxDecoration(
            color: AppColors.surfaceMuted,
            borderRadius: BorderRadius.circular(10),
            border: Border.all(color: AppColors.border),
          ),
          clipBehavior: Clip.antiAlias,
          child: OrderSnapshotImage(url: item.image, label: item.name),
        ),
        const SizedBox(width: 12),
        Expanded(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            mainAxisSize: MainAxisSize.min,
            children: [
              Text(
                item.name,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: const TextStyle(
                  fontSize: 13.5,
                  height: 1.3,
                  fontWeight: FontWeight.w600,
                  color: AppColors.textPrimary,
                ),
              ),
              const SizedBox(height: 2),
              Text(
                specs,
                style: const TextStyle(
                  fontSize: 12,
                  height: 1.35,
                  fontWeight: FontWeight.w500,
                  color: AppColors.textBody,
                ),
              ),
              if (additionalCount > 0) ...[
                const SizedBox(height: 2),
                Text(
                  '+$additionalCount more ${additionalCount == 1 ? 'item' : 'items'}',
                  style: const TextStyle(
                    fontSize: 11.5,
                    height: 1.3,
                    fontWeight: FontWeight.w600,
                    color: AppColors.primaryDark,
                  ),
                ),
              ],
            ],
          ),
        ),
      ],
    );
  }
}

/// Source active-delivery gradient, five steps and courier controls.
class WnActiveOrderCard extends StatefulWidget {
  const WnActiveOrderCard({
    super.key,
    required this.order,
    required this.onContact,
  });
  final OrderListEntry order;
  final ValueChanged<String> onContact;
  @override
  State<WnActiveOrderCard> createState() => _WnActiveOrderCardState();
}

class _WnActiveOrderCardState extends State<WnActiveOrderCard>
    with SingleTickerProviderStateMixin {
  late final _pulse = AnimationController(
    vsync: this,
    duration: const Duration(seconds: 2),
  );
  bool _reduced = false;
  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    _reduced =
        MediaQuery.disableAnimationsOf(context) ||
        MediaQuery.accessibleNavigationOf(context);
    if (_reduced) {
      _pulse.stop();
      _pulse.value = 1;
    } else if (!_pulse.isAnimating) {
      _pulse.repeat(reverse: true);
    }
  }

  @override
  void dispose() {
    _pulse.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final order = widget.order;
    final delivery = order.fulfillment == FulfillmentMethod.homeDelivery;
    final index = order.status.progressStep;
    const labels = [
      'Order Placed',
      'Store Confirmed',
      'Preparing',
      'Out for Delivery',
      'Delivered',
    ];
    const icons = [
      LucideIcons.clipboardList,
      LucideIcons.store,
      LucideIcons.box,
      LucideIcons.truck,
      LucideIcons.house,
    ];
    final large = MediaQuery.textScalerOf(context).scale(13) > 20;
    final status = Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        AnimatedBuilder(
          animation: _pulse,
          builder: (_, _) => Opacity(
            opacity: .3 + .7 * _pulse.value,
            child: Container(
              width: 6,
              height: 6,
              decoration: const BoxDecoration(
                color: AppColors.lavenderTint,
                shape: BoxShape.circle,
              ),
            ),
          ),
        ),
        const SizedBox(width: 8),
        Flexible(
          child: Text(
            delivery && index != null ? labels[index] : order.statusLabel,
            style: const TextStyle(
              fontSize: 15,
              height: 1.4,
              fontWeight: FontWeight.w700,
              color: AppColors.lavenderTint,
            ),
          ),
        ),
      ],
    );
    final eta = delivery && order.estimatedDelivery != null
        ? Container(
            padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
            decoration: BoxDecoration(
              color: Colors.white.withValues(alpha: .15),
              borderRadius: BorderRadius.circular(12),
            ),
            child: Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                const Icon(LucideIcons.clock, size: 12, color: Colors.white),
                const SizedBox(width: 4),
                Flexible(
                  child: Text(
                    'ETA: ${order.estimatedDelivery!.replaceAll(' mins', 'm')}',
                    style: const TextStyle(
                      fontSize: 12,
                      height: 1.4,
                      fontWeight: FontWeight.w600,
                      color: Colors.white,
                    ),
                  ),
                ),
              ],
            ),
          )
        : null;
    final identity = Row(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        ClipOval(
          child: SizedBox(
            width: 40,
            height: 40,
            child: delivery
                ? OrderSnapshotImage(
                    url: order.courier?.avatar,
                    label: order.isSample
                        ? 'Sample courier avatar'
                        : 'Courier avatar',
                  )
                : const ColoredBox(
                    color: AppColors.lavenderTint,
                    child: Icon(LucideIcons.store, color: AppColors.secondary),
                  ),
          ),
        ),
        const SizedBox(width: 12),
        Expanded(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                delivery
                    ? order.courier?.name ?? 'Courier details unavailable'
                    : order.storeName,
                style: const TextStyle(
                  fontSize: 14,
                  height: 1.4,
                  fontWeight: FontWeight.w700,
                  color: Colors.white,
                ),
              ),
              const SizedBox(height: 2),
              Text(
                delivery
                    ? '${order.isSample ? 'Sample courier' : 'Courier'} · ${order.storeName}'
                    : 'Store Pickup${order.storeAddress == null ? '' : ' · ${order.storeAddress}'}',
                style: TextStyle(
                  fontSize: 11,
                  height: 1.5,
                  fontWeight: FontWeight.w500,
                  color: Colors.white.withValues(alpha: .7),
                ),
              ),
            ],
          ),
        ),
      ],
    );
    final contact = Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        for (final (label, icon) in [
          ('Call courier', LucideIcons.phone),
          ('Message courier', LucideIcons.messageCircle),
        ])
          Padding(
            padding: const EdgeInsets.only(left: 8),
            child: IconButton(
              tooltip: label,
              onPressed: delivery && order.courier != null
                  ? () => widget.onContact(label)
                  : null,
              style: IconButton.styleFrom(
                backgroundColor: Colors.white.withValues(alpha: .1),
                foregroundColor: AppColors.onPrimary,
                minimumSize: const Size(48, 48),
              ),
              icon: Icon(icon, size: 16),
            ),
          ),
      ],
    );
    return Container(
      decoration: BoxDecoration(
        gradient: const LinearGradient(
          begin: Alignment.topLeft,
          end: Alignment.bottomRight,
          colors: [AppColors.primaryDark, AppColors.primaryDeep],
        ),
        borderRadius: BorderRadius.circular(20),
        border: Border.all(color: Colors.white.withValues(alpha: .08)),
        boxShadow: const [
          BoxShadow(
            color: AppColors.primaryShadowLg,
            blurRadius: 32,
            offset: Offset(0, 12),
          ),
        ],
      ),
      child: ClipRRect(
        borderRadius: BorderRadius.circular(20),
        child: Stack(
          children: [
            Positioned.fill(
              child: DecoratedBox(
                decoration: BoxDecoration(
                  gradient: RadialGradient(
                    center: const Alignment(.7, -.4),
                    radius: .7,
                    colors: [
                      AppColors.primarySoft.withValues(alpha: .30),
                      AppColors.primarySoft.withValues(alpha: 0),
                    ],
                  ),
                ),
              ),
            ),
            Positioned.fill(
              child: DecoratedBox(
                decoration: BoxDecoration(
                  gradient: RadialGradient(
                    center: const Alignment(.1, .3),
                    radius: .55,
                    colors: [
                      AppColors.lavenderTint.withValues(alpha: .18),
                      AppColors.lavenderClear,
                    ],
                  ),
                ),
              ),
            ),
            Positioned.fill(
              child: IgnorePointer(
                child: CustomPaint(painter: _TrackingGridPainter()),
              ),
            ),
            Padding(
              padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 16),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  if (large) ...[
                    status,
                    if (eta != null) ...[
                      const SizedBox(height: 8),
                      Align(alignment: Alignment.centerLeft, child: eta),
                    ],
                  ] else
                    Row(
                      children: [
                        Expanded(child: status),
                        if (eta != null) ...[
                          const SizedBox(width: 8),
                          Flexible(
                            child: Align(
                              alignment: Alignment.centerRight,
                              child: eta,
                            ),
                          ),
                        ],
                      ],
                    ),
                  if (delivery && index != null) ...[
                    const SizedBox(height: 14),
                    LayoutBuilder(
                      builder: (context, constraints) => SizedBox(
                        height: 34,
                        child: Stack(
                          alignment: Alignment.center,
                          children: [
                            Positioned(
                              left: 14,
                              right: 14,
                              child: Container(
                                height: 1,
                                color: Colors.white.withValues(alpha: .1),
                              ),
                            ),
                            Positioned(
                              left: 14,
                              child: TweenAnimationBuilder<double>(
                                tween: Tween(begin: 0, end: index / 4),
                                duration: _reduced
                                    ? Duration.zero
                                    : const Duration(milliseconds: 800),
                                curve: Curves.easeOut,
                                builder: (_, value, _) => Container(
                                  width: (constraints.maxWidth - 28) * value,
                                  height: 1,
                                  color: AppColors.lavenderTint,
                                ),
                              ),
                            ),
                            Row(
                              mainAxisAlignment: MainAxisAlignment.spaceBetween,
                              children: [
                                for (var i = 0; i < 5; i++)
                                  Semantics(
                                    label:
                                        '${labels[i]}${i < index
                                            ? ', completed'
                                            : i == index
                                            ? ', current'
                                            : ', upcoming'}',
                                    child: AnimatedBuilder(
                                      animation: _pulse,
                                      builder: (_, _) => Container(
                                        width: i == index ? 28 : 24,
                                        height: i == index ? 28 : 24,
                                        decoration: BoxDecoration(
                                          shape: BoxShape.circle,
                                          color: i == index
                                              ? AppColors.lavenderTint
                                              : Colors.white.withValues(
                                                  alpha: i < index ? .9 : .35,
                                                ),
                                          boxShadow: i == index
                                              ? [
                                                  BoxShadow(
                                                    color: AppColors
                                                        .lavenderTint
                                                        .withValues(
                                                          alpha:
                                                              .3 +
                                                              .3 * _pulse.value,
                                                        ),
                                                    blurRadius: 16,
                                                  ),
                                                ]
                                              : null,
                                        ),
                                        child: Icon(
                                          icons[i],
                                          size: i == index ? 14 : 12,
                                          color: i <= index
                                              ? AppColors.primaryDeep
                                              : Colors.white,
                                        ),
                                      ),
                                    ),
                                  ),
                              ],
                            ),
                          ],
                        ),
                      ),
                    ),
                  ],
                  const SizedBox(height: 16),
                  LayoutBuilder(
                    builder: (context, constraints) =>
                        large || constraints.maxWidth < 300
                        ? Column(
                            crossAxisAlignment: CrossAxisAlignment.stretch,
                            children: [
                              identity,
                              const SizedBox(height: 8),
                              Align(
                                alignment: Alignment.centerRight,
                                child: contact,
                              ),
                            ],
                          )
                        : Row(
                            children: [
                              Expanded(child: identity),
                              contact,
                            ],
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
}

class _TrackingGridPainter extends CustomPainter {
  @override
  void paint(Canvas canvas, Size size) {
    final paint = Paint()
      ..color = Colors.white.withValues(alpha: .012)
      ..strokeWidth = 1;
    for (double x = 0; x < size.width; x += 24) {
      canvas.drawLine(Offset(x, 0), Offset(x, size.height), paint);
    }
    for (double y = 0; y < size.height; y += 24) {
      canvas.drawLine(Offset(0, y), Offset(size.width, y), paint);
    }
  }

  @override
  bool shouldRepaint(covariant _TrackingGridPainter oldDelegate) => false;
}

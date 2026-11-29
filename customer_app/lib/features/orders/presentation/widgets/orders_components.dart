import 'package:flutter/material.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';

import '../../../../core/theme/app_colors.dart';
import '../../domain/models/order_list_entry.dart';
import 'orders_cards.dart';

class OrdersFilterTabs extends StatelessWidget {
  const OrdersFilterTabs({
    super.key,
    required this.projection,
    required this.selected,
    required this.onSelect,
  });
  final OrdersProjection projection;
  final OrdersTab selected;
  final ValueChanged<OrdersTab> onSelect;
  @override
  Widget build(BuildContext context) => Container(
    padding: const EdgeInsets.all(3),
    decoration: BoxDecoration(
      color: AppColors.border,
      borderRadius: BorderRadius.circular(12),
    ),
    child: IntrinsicHeight(
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          for (final (tab, label, count) in [
            (OrdersTab.all, 'All', projection.allCount),
            (OrdersTab.active, 'Active', projection.activeCount),
            (OrdersTab.past, 'Past', projection.pastCount),
          ])
            Expanded(
              child: Semantics(
                selected: selected == tab,
                button: true,
                child: Material(
                  color: selected == tab
                      ? AppColors.surface
                      : Colors.transparent,
                  borderRadius: BorderRadius.circular(9),
                  child: InkWell(
                    key: ValueKey('orders-tab-${tab.name}'),
                    onTap: () => onSelect(tab),
                    borderRadius: BorderRadius.circular(9),
                    child: ConstrainedBox(
                      constraints: const BoxConstraints(minHeight: 48),
                      child: Padding(
                        padding: const EdgeInsets.symmetric(
                          vertical: 8,
                          horizontal: 3,
                        ),
                        child: Center(
                          child: Text(
                            '$label ($count)',
                            textAlign: TextAlign.center,
                            style: TextStyle(
                              fontSize: 13,
                              height: 1.4,
                              fontWeight: selected == tab
                                  ? FontWeight.w700
                                  : FontWeight.w600,
                              color: selected == tab
                                  ? AppColors.primaryDark
                                  : AppColors.textBody,
                            ),
                          ),
                        ),
                      ),
                    ),
                  ),
                ),
              ),
            ),
        ],
      ),
    ),
  );
}

class OrdersActiveCarousel extends StatefulWidget {
  const OrdersActiveCarousel({
    super.key,
    required this.orders,
    required this.onContact,
    this.onOpen,
  });
  final List<OrderListEntry> orders;
  final ValueChanged<String> onContact;
  final ValueChanged<OrderListEntry>? onOpen;
  @override
  State<OrdersActiveCarousel> createState() => _OrdersActiveCarouselState();
}

class _OrdersActiveCarouselState extends State<OrdersActiveCarousel> {
  final _scroll = ScrollController();
  int _index = 0;
  bool _snapping = false;
  @override
  void dispose() {
    _scroll.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => LayoutBuilder(
    builder: (context, constraints) {
      final extent = constraints.maxWidth + 12;
      return Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Row(
            children: [
              Expanded(
                child: Text(
                  widget.orders.any((order) => order.isSample)
                      ? 'ACTIVE DELIVERY · SAMPLE'
                      : 'ACTIVE DELIVERY',
                  style: const TextStyle(
                    fontSize: 11,
                    fontWeight: FontWeight.w700,
                    letterSpacing: .55,
                    color: AppColors.textBody,
                  ),
                ),
              ),
              if (widget.orders.length > 1)
                Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    for (var i = 0; i < widget.orders.length; i++)
                      Padding(
                        padding: const EdgeInsets.only(left: 4),
                        child: Container(
                          width: 6,
                          height: 6,
                          decoration: BoxDecoration(
                            shape: BoxShape.circle,
                            color: i == _index
                                ? AppColors.primary
                                : AppColors.borderStrong,
                          ),
                        ),
                      ),
                  ],
                ),
            ],
          ),
          const SizedBox(height: 12),
          NotificationListener<ScrollNotification>(
            onNotification: (notification) {
              final next = (notification.metrics.pixels / extent).round().clamp(
                0,
                widget.orders.length - 1,
              );
              if (_index != next) setState(() => _index = next);
              if (notification is ScrollEndNotification &&
                  !_snapping &&
                  _scroll.hasClients) {
                final target = (next * extent).clamp(
                  0.0,
                  _scroll.position.maxScrollExtent,
                );
                if ((_scroll.offset - target).abs() > 1) {
                  _snapping = true;
                  _scroll
                      .animateTo(
                        target,
                        duration: MediaQuery.disableAnimationsOf(context)
                            ? Duration.zero
                            : const Duration(milliseconds: 200),
                        curve: Curves.easeOut,
                      )
                      .whenComplete(() => _snapping = false);
                }
              }
              return false;
            },
            child: SingleChildScrollView(
              key: const Key('orders-active-carousel'),
              controller: _scroll,
              scrollDirection: Axis.horizontal,
              clipBehavior: Clip.none,
              child: Row(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  for (var i = 0; i < widget.orders.length; i++) ...[
                    if (i > 0) const SizedBox(width: 12),
                    SizedBox(
                      width: constraints.maxWidth,
                      child: Semantics(
                        button: widget.onOpen != null,
                        label:
                            'View order details for ${widget.orders[i].storeName}',
                        child: InkWell(
                          onTap: widget.onOpen == null
                              ? null
                              : () => widget.onOpen!(widget.orders[i]),
                          borderRadius: BorderRadius.circular(20),
                          child: WnActiveOrderCard(
                            key: ValueKey(
                              'active-order-${widget.orders[i].id}',
                            ),
                            order: widget.orders[i],
                            onContact: widget.onContact,
                          ),
                        ),
                      ),
                    ),
                  ],
                ],
              ),
            ),
          ),
        ],
      );
    },
  );
}

class WnOrdersEmptyState extends StatelessWidget {
  const WnOrdersEmptyState({
    super.key,
    required this.tab,
    required this.onExplore,
  });
  final OrdersTab tab;
  final VoidCallback onExplore;
  @override
  Widget build(BuildContext context) => Padding(
    padding: const EdgeInsets.symmetric(horizontal: 24, vertical: 40),
    child: Column(
      children: [
        Container(
          width: 72,
          height: 72,
          decoration: const BoxDecoration(
            color: AppColors.lavenderTint,
            shape: BoxShape.circle,
          ),
          child: const Icon(
            LucideIcons.shoppingBag,
            size: 36,
            color: AppColors.secondary,
          ),
        ),
        const SizedBox(height: 20),
        Text(
          switch (tab) {
            OrdersTab.all => 'No orders here yet',
            OrdersTab.active => 'No active orders yet',
            OrdersTab.past => 'No past orders yet',
          },
          textAlign: TextAlign.center,
          style: const TextStyle(
            fontSize: 18,
            fontWeight: FontWeight.w800,
            color: AppColors.textPrimary,
          ),
        ),
        const SizedBox(height: 12),
        ConstrainedBox(
          constraints: BoxConstraints(maxWidth: 280),
          child: const Text(
            'Discover boutiques and styles from across India.',
            textAlign: TextAlign.center,
            style: TextStyle(
              fontSize: 13,
              height: 1.4,
              color: AppColors.textBody,
            ),
          ),
        ),
        const SizedBox(height: 24),
        SizedBox(
          width: 200,
          child: FilledButton(
            onPressed: onExplore,
            style: FilledButton.styleFrom(
              backgroundColor: AppColors.primary,
              foregroundColor: AppColors.onPrimary,
              minimumSize: const Size(0, 48),
              shape: RoundedRectangleBorder(
                borderRadius: BorderRadius.circular(14),
              ),
            ),
            child: const Text(
              'Explore Boutiques',
              textAlign: TextAlign.center,
              style: TextStyle(fontSize: 13, fontWeight: FontWeight.w600),
            ),
          ),
        ),
      ],
    ),
  );
}

class OrdersLoadingSkeleton extends StatelessWidget {
  const OrdersLoadingSkeleton({super.key});
  @override
  Widget build(BuildContext context) => Semantics(
    label: 'Loading orders',
    child: TweenAnimationBuilder<double>(
      tween: Tween(begin: .55, end: 1),
      duration: MediaQuery.disableAnimationsOf(context)
          ? Duration.zero
          : const Duration(milliseconds: 800),
      builder: (_, opacity, child) => Opacity(opacity: opacity, child: child),
      child: Column(
        children: [
          for (var i = 0; i < 3; i++)
            Padding(
              padding: const EdgeInsets.only(bottom: 12),
              child: Container(
                padding: const EdgeInsets.all(16),
                decoration: BoxDecoration(
                  color: AppColors.surface,
                  border: Border.all(color: AppColors.divider),
                  borderRadius: BorderRadius.circular(16),
                ),
                child: Column(
                  children: [
                    Row(
                      children: [
                        Expanded(child: _bar(14)),
                        const SizedBox(width: 40),
                        Expanded(child: _bar(14)),
                      ],
                    ),
                    const SizedBox(height: 16),
                    Row(
                      children: [
                        SizedBox(width: 64, child: _bar(64)),
                        const SizedBox(width: 12),
                        Expanded(
                          child: Column(
                            children: [
                              _bar(14),
                              const SizedBox(height: 8),
                              Align(
                                alignment: Alignment.centerLeft,
                                child: FractionallySizedBox(
                                  widthFactor: .5,
                                  child: _bar(14),
                                ),
                              ),
                            ],
                          ),
                        ),
                      ],
                    ),
                  ],
                ),
              ),
            ),
        ],
      ),
    ),
  );
  Widget _bar(double height) => Container(
    height: height,
    decoration: BoxDecoration(
      color: AppColors.surfaceMuted,
      borderRadius: BorderRadius.circular(height == 64 ? 8 : 4),
    ),
  );
}

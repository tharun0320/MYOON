import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../../../core/theme/app_colors.dart';
import '../../../../core/widgets/centered_page_header.dart';
import '../../domain/models/order_list_entry.dart';
import '../../domain/orders_failure.dart';
import '../providers/orders_provider.dart';
import '../widgets/orders_cards.dart';
import '../widgets/orders_components.dart';

class OrdersScreen extends ConsumerStatefulWidget {
  const OrdersScreen({super.key, this.previewSamples = false});
  final bool previewSamples;
  @override
  ConsumerState<OrdersScreen> createState() => _OrdersScreenState();
}

class _OrdersScreenState extends ConsumerState<OrdersScreen> {
  final _scroll = ScrollController();
  @override
  void dispose() {
    _scroll.dispose();
    super.dispose();
  }

  void _openOrder(OrderListEntry order, bool sample) => context.push(
    '/orders/${Uri.encodeComponent(order.id)}${sample ? '?preview=sample' : ''}',
  );

  @override
  Widget build(BuildContext context) {
    final sample =
        kDebugMode &&
        widget.previewSamples &&
        ref.watch(ordersPreviewAllowedProvider);
    final entries = ref.watch(ordersEntriesProvider(sample));
    final tab = ref.watch(ordersTabProvider);
    final projection = OrdersProjection(entries.asData?.value ?? const [], tab);
    final scrollHeader =
        MediaQuery.textScalerOf(context).scale(12) > 24 ||
        MediaQuery.sizeOf(context).height < 400;
    return Scaffold(
      backgroundColor: AppColors.background,
      body: SafeArea(
        bottom: false,
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            if (!scrollHeader)
              const CenteredPageHeader(title: 'My Orders', showCart: true),
            Expanded(
              child: RefreshIndicator(
                onRefresh: () async {
                  ref.invalidate(ordersEntriesProvider(sample));
                  await ref.read(ordersFeedProvider(sample).notifier).refresh();
                },
                child: CustomScrollView(
                  key: const PageStorageKey('orders-scroll'),
                  controller: _scroll,
                  physics: const AlwaysScrollableScrollPhysics(),
                  slivers: [
                    if (scrollHeader)
                      SliverToBoxAdapter(
                        child: const CenteredPageHeader(
                          title: 'My Orders',
                          showCart: true,
                        ),
                      ),
                    if (sample)
                      SliverToBoxAdapter(child: _OrdersPreviewControls()),
                    SliverPadding(
                      padding: const EdgeInsets.fromLTRB(16, 16, 16, 16),
                      sliver: SliverToBoxAdapter(
                        child: OrdersFilterTabs(
                          projection: projection,
                          selected: tab,
                          onSelect: ref.read(ordersTabProvider.notifier).select,
                        ),
                      ),
                    ),
                    if (projection.active.isNotEmpty)
                      SliverPadding(
                        padding: const EdgeInsets.fromLTRB(16, 8, 16, 24),
                        sliver: SliverList.separated(
                          itemCount: projection.active.length,
                          separatorBuilder: (_, _) =>
                              const SizedBox(height: 12),
                          itemBuilder: (_, index) {
                            final order = projection.active[index];
                            return WnOrderCard(
                              key: ValueKey('active-order-${order.id}'),
                              order: order,
                              onOpen: () => _openOrder(order, sample),
                              onAction: () => _openOrder(order, sample),
                            );
                          },
                        ),
                      ),
                    if (projection.past.isNotEmpty || projection.active.isEmpty)
                      const SliverPadding(
                        padding: EdgeInsets.fromLTRB(16, 0, 16, 16),
                        sliver: SliverToBoxAdapter(
                          child: Text(
                            'YOUR ORDERS',
                            style: TextStyle(
                              fontSize: 11.5,
                              height: 1.3,
                              fontWeight: FontWeight.w600,
                              letterSpacing: .69,
                              color: AppColors.textBody,
                            ),
                          ),
                        ),
                      ),
                    if (entries.isLoading)
                      const SliverPadding(
                        padding: EdgeInsets.symmetric(horizontal: 16),
                        sliver: SliverToBoxAdapter(
                          child: OrdersLoadingSkeleton(),
                        ),
                      )
                    else if (entries.hasError)
                      SliverToBoxAdapter(
                        child: Padding(
                          padding: const EdgeInsets.all(24),
                          child: Column(
                            children: [
                              Text(
                                switch (entries.error) {
                                  OrdersFailure(
                                        kind: OrdersFailureKind.unavailable ||
                                            OrdersFailureKind.authentication ||
                                            OrdersFailureKind.accountChanged,
                                      ) &&
                                      final failure =>
                                    failure.message,
                                  _ => 'Orders could not be loaded. No purchases have been changed.',
                                },
                                key: const Key('orders-load-error'),
                                textAlign: TextAlign.center,
                              ),
                              TextButton(
                                onPressed: () {
                                  ref.invalidate(ordersFeedProvider(sample));
                                  ref.invalidate(ordersEntriesProvider(sample));
                                },
                                child: const Text('Try again'),
                              ),
                            ],
                          ),
                        ),
                      )
                    else if (projection.past.isEmpty &&
                        projection.active.isEmpty)
                      SliverToBoxAdapter(
                        child: WnOrdersEmptyState(
                          tab: tab,
                          onExplore: () {
                            final shell = StatefulNavigationShell.maybeOf(
                              context,
                            );
                            if (shell != null) {
                              shell.goBranch(0);
                            } else {
                              context.go('/home');
                            }
                          },
                        ),
                      )
                    else
                      SliverPadding(
                        padding: const EdgeInsets.symmetric(horizontal: 16),
                        sliver: SliverList.separated(
                          itemCount: projection.past.length,
                          separatorBuilder: (_, _) =>
                              const SizedBox(height: 12),
                          itemBuilder: (_, index) {
                            final order = projection.past[index];
                            return WnOrderCard(
                              key: ValueKey('order-${order.id}'),
                              order: order,
                              onOpen: () => _openOrder(order, sample),
                              onAction: () => _openOrder(order, sample),
                            );
                          },
                        ),
                      ),
                    const SliverToBoxAdapter(child: SizedBox(height: 24)),
                    if (ref
                            .watch(ordersFeedProvider(sample))
                            .asData
                            ?.value
                            .hasMore ==
                        true)
                      SliverToBoxAdapter(
                        child: Center(
                          child: TextButton(
                            onPressed:
                                ref
                                        .watch(ordersFeedProvider(sample))
                                        .asData
                                        ?.value
                                        .loadingMore ==
                                    true
                                ? null
                                : ref
                                      .read(ordersFeedProvider(sample).notifier)
                                      .loadMore,
                            child: Text(
                              ref
                                          .watch(ordersFeedProvider(sample))
                                          .asData
                                          ?.value
                                          .loadingMore ==
                                      true
                                  ? 'Loading…'
                                  : 'Load more',
                            ),
                          ),
                        ),
                      ),
                    if (ref
                            .watch(ordersFeedProvider(sample))
                            .asData
                            ?.value
                            .loadMoreFailure
                        case final error?)
                      SliverToBoxAdapter(
                        child: Padding(
                          padding: const EdgeInsets.all(16),
                          child: Text(
                            error.message,
                            textAlign: TextAlign.center,
                          ),
                        ),
                      ),
                  ],
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _OrdersPreviewControls extends StatelessWidget {
  @override
  Widget build(BuildContext context) => Padding(
    padding: const EdgeInsets.symmetric(horizontal: 16),
    child: Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        TextButton(
          onPressed: () => context.push('/order-success/preview'),
          child: const Text('Preview order success'),
        ),
        const Text(
          'Development preview · sample orders, not purchases',
          style: TextStyle(
            fontSize: 12,
            height: 1.35,
            fontWeight: FontWeight.w500,
            color: AppColors.textBody,
          ),
        ),
      ],
    ),
  );
}

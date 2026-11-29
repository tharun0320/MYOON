import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../../../core/theme/app_colors.dart';
import '../providers/orders_provider.dart';
import '../widgets/order_details_sections.dart';

class OrderSuccessPreviewScreen extends ConsumerWidget {
  const OrderSuccessPreviewScreen({super.key});
  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final orders = ref.watch(ordersEntriesProvider(true));
    return Scaffold(
      backgroundColor: AppColors.background,
      appBar: AppBar(title: const Text('Order success preview')),
      body: !kDebugMode
          ? const Center(child: Text('Preview unavailable'))
          : orders.when(
              skipLoadingOnRefresh: false,
              skipLoadingOnReload: false,
              loading: () => const Center(child: CircularProgressIndicator()),
              error: (_, _) => Center(
                child: TextButton(
                  onPressed: () {
                    ref.invalidate(ordersFeedProvider(true));
                    ref.invalidate(ordersEntriesProvider(true));
                  },
                  child: const Text('Retry preview'),
                ),
              ),
              data: (rows) {
                final order = rows.where((o) => !o.status.isPast).firstOrNull;
                if (order == null) {
                  return const Center(
                    child: Text('Preview unavailable for this session'),
                  );
                }
                return ListView(
                  padding: const EdgeInsets.all(16),
                  children: [
                    const Icon(
                      Icons.check_circle_outline,
                      color: AppColors.secondary,
                      size: 64,
                    ),
                    const SizedBox(height: 16),
                    const Text(
                      'Order placed · fictional preview',
                      textAlign: TextAlign.center,
                      style: TextStyle(
                        fontSize: 22,
                        fontWeight: FontWeight.w700,
                        color: AppColors.textPrimary,
                      ),
                    ),
                    const Text(
                      'No real order or payment was created.',
                      textAlign: TextAlign.center,
                    ),
                    const SizedBox(height: 24),
                    OrderDetailsContent(order: order),
                    FilledButton(
                      onPressed: () =>
                          context.push('/orders/${order.id}?preview=sample'),
                      child: const Text('Track Order'),
                    ),
                    TextButton(
                      onPressed: () => context.go('/home'),
                      child: const Text('Continue Shopping'),
                    ),
                  ],
                );
              },
            ),
    );
  }
}

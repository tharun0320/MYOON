import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';

import '../../../../core/theme/app_colors.dart';
import '../../../../core/widgets/centered_page_header.dart';
import '../providers/orders_provider.dart';
import '../../data/delivery_assignment_preview.dart';
import '../../domain/orders_failure.dart';
import '../widgets/order_details_sections.dart';
import '../widgets/order_cancellation_sheet.dart';
import '../widgets/delivery_partner_contact_card.dart';

class OrderDetailsScreen extends ConsumerWidget {
  const OrderDetailsScreen({
    super.key,
    required this.orderId,
    this.previewSamples = false,
  });
  final String orderId;
  final bool previewSamples;

  void _back(BuildContext context) {
    if (context.canPop()) {
      context.pop();
    } else {
      context.go(
        '/orders${kDebugMode && previewSamples ? '?preview=sample' : ''}',
      );
    }
  }

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final sample =
        kDebugMode && previewSamples && ref.watch(ordersPreviewAllowedProvider);
    ref.watch(deliveryAssignmentPreviewProvider);
    final order = ref.watch(
      orderDetailsProvider((id: orderId, sample: sample)),
    );
    return Scaffold(
      backgroundColor: AppColors.background,
      body: SafeArea(
        child: Center(
          child: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 760),
            child: Column(
              children: [
                CenteredPageHeader(
                  title: 'Order Details',
                  onBack: () => _back(context),
                ),
                Expanded(
                  child: order.when(
                    skipLoadingOnRefresh: false,
                    skipLoadingOnReload: false,
                    loading: () => const Center(
                      child: CircularProgressIndicator(
                        semanticsLabel: 'Loading order details',
                      ),
                    ),
                    error: (error, _) => _DetailsUnavailable(
                      title:
                          error is OrdersFailure &&
                              error.kind == OrdersFailureKind.unavailable
                          ? 'Order details are not available yet'
                          : 'Order details could not be loaded',
                      message: switch (error) {
                        OrdersFailure(
                              kind: OrdersFailureKind.unavailable ||
                                  OrdersFailureKind.authentication ||
                                  OrdersFailureKind.accountChanged,
                            ) &&
                            final failure =>
                          failure.message,
                        _ =>
                          'Try again to load the supplied order information.',
                      },
                      onBack: () => _back(context),
                      onRetry: () {
                        ref.invalidate(ordersEntriesProvider(sample));
                        ref.invalidate(
                          orderDetailsProvider((id: orderId, sample: sample)),
                        );
                        ref.invalidate(ordersFeedProvider(sample));
                      },
                    ),
                    data: (storedRecord) {
                      final record =
                          sample && storedRecord?.id == 'MY-PREVIEW-002'
                          ? storedRecord?.withDeliveryPartner(
                              ref
                                  .read(
                                    deliveryAssignmentPreviewProvider.notifier,
                                  )
                                  .contact(storedRecord.id),
                            )
                          : storedRecord;
                      return record == null
                          ? _DetailsUnavailable(
                              key: const Key('order-details-not-found'),
                              title: 'Order not found',
                              message: 'This order is not available in the current frontend data.',
                              onBack: () => _back(context),
                            )
                          : SingleChildScrollView(
                              key: PageStorageKey(
                                'order-details-$orderId-$sample',
                              ),
                              child: Column(
                                crossAxisAlignment: CrossAxisAlignment.stretch,
                                children: [
                                  OrderDetailsContent(order: record),
                                  Padding(
                                    padding: const EdgeInsets.fromLTRB(
                                      24,
                                      16,
                                      24,
                                      24,
                                    ),
                                    child: DeliveryPartnerContactCard(
                                      order: record,
                                      onSupport: () =>
                                          context.push('/account/help'),
                                    ),
                                  ),
                                  if (sample && record.canCancelPreview)
                                    Padding(
                                      padding: const EdgeInsets.fromLTRB(
                                        24,
                                        0,
                                        24,
                                        24,
                                      ),
                                      child: OutlinedButton(
                                        onPressed: () => showOrderCancellation(
                                          context,
                                          record,
                                        ),
                                        child: const Text('Cancel Order'),
                                      ),
                                    ),
                                ],
                              ),
                            );
                    },
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

class _DetailsUnavailable extends StatelessWidget {
  const _DetailsUnavailable({
    super.key,
    required this.title,
    required this.message,
    required this.onBack,
    this.onRetry,
  });
  final String title, message;
  final VoidCallback onBack;
  final VoidCallback? onRetry;
  @override
  Widget build(BuildContext context) => SingleChildScrollView(
    child: Padding(
      padding: const EdgeInsets.all(24),
      child: Column(
        children: [
          const Icon(
            LucideIcons.packageOpen,
            size: 40,
            color: AppColors.secondary,
          ),
          const SizedBox(height: 16),
          Text(
            title,
            textAlign: TextAlign.center,
            style: const TextStyle(
              fontSize: 18,
              fontWeight: FontWeight.w800,
              color: AppColors.textPrimary,
            ),
          ),
          const SizedBox(height: 12),
          Text(
            message,
            textAlign: TextAlign.center,
            style: const TextStyle(
              fontSize: 13,
              height: 1.5,
              color: AppColors.textBody,
            ),
          ),
          const SizedBox(height: 20),
          if (onRetry != null)
            TextButton(onPressed: onRetry, child: const Text('Try again')),
          TextButton(onPressed: onBack, child: const Text('Back to Orders')),
        ],
      ),
    ),
  );
}

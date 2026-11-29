import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';

import '../../../../core/theme/app_colors.dart';
import '../../../checkout/domain/checkout_models.dart';
import '../../domain/models/order_list_entry.dart';
import '../../domain/models/rider_tracking.dart';
import '../providers/orders_provider.dart';
import '../widgets/order_details_sections.dart';
import '../widgets/order_status_badge.dart';

/// Disconnected boundary for future authorized rider data. No GPS simulation.
final riderTrackingProvider = Provider.autoDispose
    .family<RiderTrackingSnapshot, String>(
      (ref, id) => RiderTrackingSnapshot(orderId: id),
    );

class OrderTrackingScreen extends ConsumerWidget {
  const OrderTrackingScreen({
    super.key,
    required this.orderId,
    this.previewSamples = false,
  });
  final String orderId;
  final bool previewSamples;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final sample = kDebugMode && previewSamples;
    final order = ref.watch(
      orderDetailsProvider((id: orderId, sample: sample)),
    );
    return Scaffold(
      backgroundColor: AppColors.background,
      appBar: AppBar(
        toolbarHeight:
            56 * MediaQuery.textScalerOf(context).scale(1).clamp(1, 2),
        backgroundColor: AppColors.background,
        surfaceTintColor: Colors.transparent,
        scrolledUnderElevation: 0,
        elevation: 0,
        centerTitle: true,
        leading: Padding(
          padding: const EdgeInsets.only(left: 12),
          child: Center(
            child: IconButton(
              tooltip: 'Back to Order Details',
              icon: const Icon(LucideIcons.chevronLeft, size: 22),
              style: IconButton.styleFrom(
                backgroundColor: AppColors.surface,
                foregroundColor: AppColors.textPrimary,
                side: const BorderSide(color: AppColors.border),
                minimumSize: const Size(40, 40),
                shadowColor: AppColors.shadowMd,
                elevation: 2,
              ),
              onPressed: () => context.canPop()
                  ? context.pop()
                  : context.go(
                      '/orders/${Uri.encodeComponent(orderId)}${sample ? '?preview=sample' : ''}',
                    ),
            ),
          ),
        ),
        title: Container(
          padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 8),
          decoration: BoxDecoration(
            color: AppColors.surface,
            borderRadius: BorderRadius.circular(999),
            border: Border.all(color: AppColors.border),
            boxShadow: const [
              BoxShadow(
                color: AppColors.shadowMd,
                blurRadius: 12,
                offset: Offset(0, 4),
              ),
            ],
          ),
          child: Text(
            'Tracking #$orderId',
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            style: const TextStyle(
              fontSize: 14,
              height: 1.2,
              fontWeight: FontWeight.w700,
              color: AppColors.textPrimary,
            ),
          ),
        ),
      ),
      body: order.when(
        skipLoadingOnRefresh: false,
        skipLoadingOnReload: false,
        loading: () => const Center(
          child: CircularProgressIndicator(
            semanticsLabel: 'Loading order tracking',
          ),
        ),
        error: (_, _) => Center(
          child: TextButton(
            onPressed: () {
              ref.invalidate(
                orderDetailsProvider((id: orderId, sample: sample)),
              );
              ref.invalidate(ordersFeedProvider(sample));
              ref.invalidate(ordersEntriesProvider(sample));
            },
            child: const Text('Tracking unavailable · Retry'),
          ),
        ),
        data: (record) => record == null
            ? const Center(
                child: Padding(
                  padding: EdgeInsets.all(24),
                  child: Text(
                    'Order not found. Tracking is unavailable.',
                    textAlign: TextAlign.center,
                  ),
                ),
              )
            : _TrackingContent(order: record),
      ),
    );
  }
}

class _TrackingContent extends ConsumerWidget {
  const _TrackingContent({required this.order});
  final OrderListEntry order;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    // Kept separate from order events. The current adapter never supplies location.
    ref.watch(riderTrackingProvider(order.id));
    final pickup = order.fulfillment == FulfillmentMethod.storePickup;
    final cancelled = order.status == OrderListStatus.cancelled;
    final delivered = order.status == OrderListStatus.delivered;
    final statusColor = cancelled
        ? AppColors.error
        : delivered
        ? AppColors.success
        : AppColors.primaryDark;

    return Center(
      child: ConstrainedBox(
        constraints: const BoxConstraints(maxWidth: 760),
        child: ListView(
          key: PageStorageKey('tracking-${order.id}-${order.isSample}'),
          children: [
            CustomPaint(
              painter: const _DotGridPainter(),
              child: Padding(
                padding: const EdgeInsets.fromLTRB(20, 12, 20, 24),
                child: Column(
                  children: [
                    _RouteSchematic(pickup: pickup),
                    const SizedBox(height: 12),
                    Text(
                      pickup ? 'Store pickup' : 'Live location unavailable',
                      textAlign: TextAlign.center,
                      style: const TextStyle(
                        fontSize: 16,
                        fontWeight: FontWeight.w700,
                        color: AppColors.textPrimary,
                      ),
                    ),
                    const SizedBox(height: 6),
                    ConstrainedBox(
                      constraints: const BoxConstraints(maxWidth: 380),
                      child: Text(
                        pickup
                            ? 'Rider location is not used for store pickup.'
                            : 'No authorized rider location is available. Order history below is separate from live tracking.',
                        textAlign: TextAlign.center,
                        style: const TextStyle(
                          fontSize: 12,
                          height: 1.5,
                          color: AppColors.textBody,
                        ),
                      ),
                    ),
                  ],
                ),
              ),
            ),
            Container(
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
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  Center(
                    child: Container(
                      width: 36,
                      height: 4,
                      margin: const EdgeInsets.only(top: 12, bottom: 20),
                      decoration: BoxDecoration(
                        color: AppColors.border,
                        borderRadius: BorderRadius.circular(2),
                      ),
                    ),
                  ),
                  Padding(
                    padding: const EdgeInsets.fromLTRB(24, 0, 24, 40),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.stretch,
                      children: [
                        if (order.isSample) ...[
                          const Text(
                            'DEVELOPMENT PREVIEW · SAMPLE ORDER',
                            style: TextStyle(
                              fontSize: 11,
                              letterSpacing: .4,
                              fontWeight: FontWeight.w800,
                              color: AppColors.primaryDark,
                            ),
                          ),
                          const SizedBox(height: 6),
                          const Text(
                            'Supplied sample history only. No live delivery or purchase was created.',
                            style: TextStyle(
                              fontSize: 12,
                              height: 1.5,
                              color: AppColors.textBody,
                            ),
                          ),
                          const SizedBox(height: 20),
                        ],
                        _TrackingHeader(
                          order: order,
                          cancelled: cancelled,
                          delivered: delivered,
                          statusColor: statusColor,
                        ),
                        if (order.storeAddress != null)
                          Padding(
                            padding: const EdgeInsets.only(top: 8),
                            child: Text(
                              order.storeAddress!,
                              style: const TextStyle(
                                fontSize: 13,
                                height: 1.5,
                                color: AppColors.textBody,
                              ),
                            ),
                          ),
                        if (cancelled)
                          const Padding(
                            padding: EdgeInsets.only(top: 12),
                            child: Text(
                              'This order was cancelled. No further progress is expected.',
                              style: TextStyle(
                                fontSize: 13,
                                height: 1.5,
                                color: AppColors.textBody,
                              ),
                            ),
                          ),
                        if (order.courier != null &&
                            !cancelled &&
                            order.status == OrderListStatus.outForDelivery &&
                            !pickup) ...[
                          const SizedBox(height: 20),
                          OrderCourierRow(order: order),
                        ],
                        const SizedBox(height: 24),
                        OrderEventsTimeline(order: order),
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

class _TrackingHeader extends StatelessWidget {
  const _TrackingHeader({
    required this.order,
    required this.cancelled,
    required this.delivered,
    required this.statusColor,
  });

  final OrderListEntry order;
  final bool cancelled;
  final bool delivered;
  final Color statusColor;

  @override
  Widget build(BuildContext context) {
    return LayoutBuilder(
      builder: (context, constraints) {
        final isNarrow =
            constraints.maxWidth < 340 ||
            MediaQuery.textScalerOf(context).scale(14) > 20;

        final statusWidget = OrderStatusBadge.fromOrder(order);

        final identity = Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(
              order.storeName,
              style: const TextStyle(
                fontSize: 16,
                fontWeight: FontWeight.w700,
                color: AppColors.textPrimary,
              ),
            ),
            const SizedBox(height: 6),
            statusWidget,
          ],
        );

        final etaPill =
            (!cancelled && (order.estimatedDelivery != null || delivered))
            ? Container(
                padding: const EdgeInsets.symmetric(
                  horizontal: 12,
                  vertical: 6,
                ),
                decoration: BoxDecoration(
                  color: delivered
                      ? AppColors.successLight
                      : AppColors.lavenderTint,
                  borderRadius: BorderRadius.circular(999),
                ),
                child: Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Icon(
                      LucideIcons.clock,
                      size: 14,
                      color: delivered ? AppColors.success : AppColors.primary,
                    ),
                    const SizedBox(width: 6),
                    Flexible(
                      child: Text(
                        delivered
                            ? 'Delivered'
                            : '${order.isSample ? 'Sample · ' : ''}${order.estimatedDelivery}',
                        style: TextStyle(
                          fontSize: 13,
                          fontWeight: FontWeight.w700,
                          color: delivered
                              ? AppColors.success
                              : AppColors.primaryDark,
                        ),
                      ),
                    ),
                  ],
                ),
              )
            : null;

        if (isNarrow) {
          return Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              identity,
              if (etaPill != null) ...[const SizedBox(height: 10), etaPill],
            ],
          );
        }

        return Row(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Expanded(child: identity),
            if (etaPill != null) ...[const SizedBox(width: 12), etaPill],
          ],
        );
      },
    );
  }
}

class _RouteSchematic extends StatelessWidget {
  const _RouteSchematic({required this.pickup});
  final bool pickup;

  @override
  Widget build(BuildContext context) {
    if (pickup) {
      return Padding(
        padding: const EdgeInsets.symmetric(vertical: 8),
        child: Center(
          child: Container(
            width: 48,
            height: 48,
            decoration: BoxDecoration(
              color: AppColors.surface,
              shape: BoxShape.circle,
              border: Border.all(color: AppColors.primary, width: 2),
              boxShadow: const [
                BoxShadow(
                  color: AppColors.primaryShadowSm,
                  blurRadius: 12,
                  offset: Offset(0, 4),
                ),
              ],
            ),
            child: const Icon(
              LucideIcons.store,
              size: 22,
              color: AppColors.secondary,
            ),
          ),
        ),
      );
    }

    return LayoutBuilder(
      builder: (context, constraints) {
        final totalWidth = constraints.maxWidth.clamp(200.0, 500.0);
        return SizedBox(
          width: totalWidth,
          height: 84,
          child: Stack(
            clipBehavior: Clip.none,
            alignment: Alignment.center,
            children: [
              // Route track
              Positioned(
                left: 36,
                right: 36,
                top: 20,
                child: Container(
                  height: 2,
                  decoration: BoxDecoration(
                    gradient: const LinearGradient(
                      colors: [
                        AppColors.primaryDark,
                        AppColors.primary,
                        AppColors.lavenderBorder,
                      ],
                    ),
                    borderRadius: BorderRadius.circular(2),
                  ),
                ),
              ),
              // Store Pin (Left)
              Positioned(
                left: 20,
                top: 4,
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Container(
                      width: 32,
                      height: 32,
                      decoration: BoxDecoration(
                        color: AppColors.surface,
                        shape: BoxShape.circle,
                        border: Border.all(color: AppColors.primary, width: 2),
                        boxShadow: const [
                          BoxShadow(
                            color: AppColors.primaryShadowMd,
                            blurRadius: 12,
                            offset: Offset(0, 4),
                          ),
                        ],
                      ),
                      child: const Icon(
                        LucideIcons.store,
                        size: 16,
                        color: AppColors.secondary,
                      ),
                    ),
                    const SizedBox(height: 4),
                    Container(
                      padding: const EdgeInsets.symmetric(
                        horizontal: 8,
                        vertical: 3,
                      ),
                      decoration: BoxDecoration(
                        color: AppColors.surface,
                        borderRadius: BorderRadius.circular(4),
                        boxShadow: const [
                          BoxShadow(
                            color: AppColors.shadowMd,
                            blurRadius: 8,
                            offset: Offset(0, 2),
                          ),
                        ],
                      ),
                      child: const Text(
                        'Store',
                        style: TextStyle(
                          fontSize: 11,
                          fontWeight: FontWeight.w800,
                          color: AppColors.textPrimary,
                        ),
                      ),
                    ),
                  ],
                ),
              ),
              // Destination Pin (Right)
              Positioned(
                right: 20,
                top: 4,
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Container(
                      width: 32,
                      height: 32,
                      decoration: BoxDecoration(
                        color: AppColors.lavenderSubtle,
                        shape: BoxShape.circle,
                        border: Border.all(color: AppColors.primary, width: 2),
                        boxShadow: const [
                          BoxShadow(
                            color: AppColors.primaryShadowMd,
                            blurRadius: 12,
                            offset: Offset(0, 4),
                          ),
                        ],
                      ),
                      child: const Icon(
                        LucideIcons.mapPin,
                        size: 16,
                        color: AppColors.secondary,
                      ),
                    ),
                    const SizedBox(height: 4),
                    Container(
                      padding: const EdgeInsets.symmetric(
                        horizontal: 8,
                        vertical: 3,
                      ),
                      decoration: BoxDecoration(
                        color: AppColors.surface,
                        borderRadius: BorderRadius.circular(4),
                        boxShadow: const [
                          BoxShadow(
                            color: AppColors.shadowMd,
                            blurRadius: 8,
                            offset: Offset(0, 2),
                          ),
                        ],
                      ),
                      child: const Text(
                        'You',
                        style: TextStyle(
                          fontSize: 11,
                          fontWeight: FontWeight.w800,
                          color: AppColors.textPrimary,
                        ),
                      ),
                    ),
                  ],
                ),
              ),
            ],
          ),
        );
      },
    );
  }
}

class _PulsingStatusDot extends StatefulWidget {
  const _PulsingStatusDot({required this.color, required this.pulsing});
  final Color color;
  final bool pulsing;

  @override
  State<_PulsingStatusDot> createState() => _PulsingStatusDotState();
}

class _PulsingStatusDotState extends State<_PulsingStatusDot>
    with SingleTickerProviderStateMixin {
  late final AnimationController _controller = AnimationController(
    vsync: this,
    duration: const Duration(seconds: 2),
  );

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    if (widget.pulsing &&
        !MediaQuery.disableAnimationsOf(context) &&
        !MediaQuery.accessibleNavigationOf(context)) {
      if (!_controller.isAnimating) {
        _controller.repeat(reverse: true);
      }
    } else {
      _controller.stop();
      _controller.value = 1.0;
    }
  }

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    if (!widget.pulsing) {
      return Container(
        width: 8,
        height: 8,
        decoration: BoxDecoration(color: widget.color, shape: BoxShape.circle),
      );
    }
    return AnimatedBuilder(
      animation: _controller,
      builder: (context, child) {
        final opacity = 0.4 + 0.6 * _controller.value;
        final scale = 0.85 + 0.25 * _controller.value;
        return Transform.scale(
          scale: scale,
          child: Container(
            width: 8,
            height: 8,
            decoration: BoxDecoration(
              color: widget.color.withValues(alpha: opacity),
              shape: BoxShape.circle,
            ),
          ),
        );
      },
    );
  }
}

class _DotGridPainter extends CustomPainter {
  const _DotGridPainter();

  @override
  void paint(Canvas canvas, Size size) {
    final paint = Paint()
      ..color = AppColors.borderStrong.withValues(alpha: 0.6)
      ..style = PaintingStyle.fill;
    const spacing = 24.0;
    const dotRadius = 1.0;
    for (double x = spacing / 2; x < size.width; x += spacing) {
      for (double y = spacing / 2; y < size.height; y += spacing) {
        canvas.drawCircle(Offset(x, y), dotRadius, paint);
      }
    }
  }

  @override
  bool shouldRepaint(covariant CustomPainter oldDelegate) => false;
}

import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';

import '../../../../core/theme/app_colors.dart';
import '../../data/delivery_assignment_preview.dart';
import '../providers/orders_provider.dart';
import '../widgets/delivery_partner_contact_card.dart';
import '../widgets/order_status_badge.dart';
import '../widgets/order_details_sections.dart';

class DeliveryAssignmentPreviewScreen extends ConsumerWidget {
  const DeliveryAssignmentPreviewScreen({super.key});
  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final enabled =
        kDebugMode &&
        ref.watch(ordersEntriesProvider(true)).asData?.value.isNotEmpty == true;
    final assigned = ref.watch(deliveryAssignmentPreviewProvider);
    final controller = ref.read(deliveryAssignmentPreviewProvider.notifier);
    return Scaffold(
      backgroundColor: AppColors.background,
      appBar: AppBar(title: const Text('Developer · Partner app preview')),
      body: !enabled
          ? const Center(child: Text('Development preview unavailable'))
          : ListView(
              padding: const EdgeInsets.all(16),
              children: [
                const Text(
                  'DEVELOPER ONLY · future partner app · fictional requests',
                  style: TextStyle(
                    color: AppColors.primary,
                    fontWeight: FontWeight.bold,
                  ),
                ),
                const SizedBox(height: 16),
                const Text(
                  'Ready for Delivery',
                  style: TextStyle(fontSize: 22, fontWeight: FontWeight.bold),
                ),
                const Text(
                  'MYOON Sample Boutique · pickup area: Chennai\nDestination area: Chennai · synthetic request\nNo distance, ETA or precise address supplied.',
                ),
                for (final partner in ['Partner A', 'Partner B'])
                  Card(
                    child: Padding(
                      padding: const EdgeInsets.all(16),
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.stretch,
                        children: [
                          Text(
                            partner,
                            style: const TextStyle(
                              fontSize: 18,
                              fontWeight: FontWeight.bold,
                            ),
                          ),
                          Text(
                            assigned == partner
                                ? 'Assigned to you · preview'
                                : assigned != null
                                ? 'Delivery already assigned'
                                : controller.declined(partner)
                                ? 'Request declined'
                                : 'Available delivery request',
                          ),
                          const SizedBox(height: 12),
                          Wrap(
                            spacing: 12,
                            children: [
                              FilledButton(
                                onPressed:
                                    assigned == null &&
                                        !controller.declined(partner)
                                    ? () {
                                        ScaffoldMessenger.of(context)
                                            .showSnackBar(
                                              SnackBar(
                                                content: Text(
                                                  controller.accept(partner),
                                                ),
                                              ),
                                            );
                                      }
                                    : null,
                                child: Text('Accept $partner'),
                              ),
                              TextButton(
                                onPressed:
                                    assigned == null &&
                                        !controller.declined(partner)
                                    ? () => controller.decline(partner)
                                    : null,
                                child: Text('Decline $partner'),
                              ),
                            ],
                          ),
                        ],
                      ),
                    ),
                  ),
                if (assigned != null) ...[
                  FilledButton(
                    onPressed: () => context.push(
                      '/orders/MY-PREVIEW-002/delivery-map?preview=assignment',
                    ),
                    child: const Text('View customer tracking preview'),
                  ),
                  TextButton(
                    onPressed: controller.unassign,
                    child: const Text('Unassign preview partner'),
                  ),
                ],
                const Text(
                  'One winner is demonstrated in local state only. A future backend must atomically authorize and claim each delivery.',
                ),
              ],
            ),
    );
  }
}

class DeliveryMapScreen extends ConsumerStatefulWidget {
  const DeliveryMapScreen({
    super.key,
    required this.orderId,
    this.assignmentPreview = false,
    this.sample = false,
  });
  final String orderId;
  final bool assignmentPreview, sample;
  @override
  ConsumerState<DeliveryMapScreen> createState() => _DeliveryMapScreenState();
}

class _DeliveryMapScreenState extends ConsumerState<DeliveryMapScreen> {
  bool expanded = false;
  @override
  Widget build(BuildContext context) {
    final previewAllowed =
        kDebugMode && (widget.assignmentPreview || widget.sample);
    final entry = ref.watch(
      orderDetailsProvider((id: widget.orderId, sample: previewAllowed)),
    );
    ref.watch(deliveryAssignmentPreviewProvider);
    return Scaffold(
      backgroundColor: AppColors.background,
      body: SafeArea(
        child: entry.when(
          loading: () => const Center(child: CircularProgressIndicator()),
          error: (_, _) => const Center(child: Text('Tracking unavailable')),
          data: (original) {
            if (original == null) {
              return Center(
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    const Text('Tracking unavailable'),
                    TextButton(
                      onPressed: () => context.pop(),
                      child: const Text('Back'),
                    ),
                  ],
                ),
              );
            }
            final order = previewAllowed && original.id == 'MY-PREVIEW-002'
                ? original.withDeliveryPartner(
                    ref
                        .read(deliveryAssignmentPreviewProvider.notifier)
                        .contact(original.id),
                  )
                : original;
            return Stack(
              children: [
                const Positioned.fill(
                  child: CustomPaint(painter: _StaticMapPainter()),
                ),
                Positioned(
                  top: 12,
                  left: 12,
                  child: IconButton.filledTonal(
                    tooltip: 'Back',
                    onPressed: () => context.pop(),
                    icon: const Icon(LucideIcons.arrowLeft),
                  ),
                ),
                Positioned(
                  top: 12,
                  right: 12,
                  child: IconButton.filledTonal(
                    tooltip: 'Recenter unavailable without location',
                    onPressed: () => ScaffoldMessenger.of(context).showSnackBar(
                      const SnackBar(
                        content: Text(
                          'No GPS available. No device location was requested.',
                        ),
                      ),
                    ),
                    icon: const Icon(LucideIcons.locateFixed),
                  ),
                ),
                Positioned(
                  top: 82,
                  left: 24,
                  right: 24,
                  bottom: MediaQuery.sizeOf(context).height * .65 + 16,
                  child: const SingleChildScrollView(
                    child: Column(
                      children: [
                        Text(
                          'STATIC MAP PREVIEW',
                          style: TextStyle(
                            color: AppColors.primary,
                            fontWeight: FontWeight.bold,
                          ),
                        ),
                        SizedBox(height: 12),
                        Icon(
                          LucideIcons.map,
                          color: AppColors.secondary,
                          size: 48,
                        ),
                        Text(
                          'No GPS available',
                          style: TextStyle(
                            fontSize: 22,
                            fontWeight: FontWeight.bold,
                          ),
                        ),
                        Text(
                          'Partner location, destination coordinates and route have not been supplied.',
                          textAlign: TextAlign.center,
                        ),
                      ],
                    ),
                  ),
                ),
                Align(
                  alignment: Alignment.bottomCenter,
                  child: ConstrainedBox(
                    constraints: BoxConstraints(
                      maxWidth: 600,
                      maxHeight: MediaQuery.sizeOf(context).height * .65,
                    ),
                    child: Container(
                      margin: const EdgeInsets.all(16),
                      padding: const EdgeInsets.all(12),
                      decoration: BoxDecoration(
                        color: AppColors.primary,
                        borderRadius: BorderRadius.circular(28),
                      ),
                      child: SingleChildScrollView(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.stretch,
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            TextButton.icon(
                              style: TextButton.styleFrom(
                                foregroundColor: AppColors.onPrimary,
                              ),
                              onPressed: () =>
                                  setState(() => expanded = !expanded),
                              icon: Icon(
                                expanded
                                    ? LucideIcons.chevronDown
                                    : LucideIcons.chevronUp,
                              ),
                              label: Text(
                                expanded
                                    ? 'Collapse delivery details'
                                    : 'Delivery details',
                              ),
                            ),
                            Center(
                              child: OrderStatusBadge.fromOrder(
                                order,
                                compact: true,
                              ),
                            ),
                            const SizedBox(height: 8),
                            Text(
                              order.deliveryPartner?.authorized == true &&
                                      !order.status.isPast
                                  ? 'Delivery partner assigned'
                                  : 'Delivery assistance',
                              textAlign: TextAlign.center,
                              style: const TextStyle(
                                color: AppColors.onPrimary,
                                fontWeight: FontWeight.bold,
                              ),
                            ),
                            if (expanded)
                              const Padding(
                                padding: EdgeInsets.all(8),
                                child: Text(
                                  'Tracking is unavailable until authorized location data is supplied. No route, ETA or distance is estimated.',
                                  style: TextStyle(color: AppColors.onPrimary),
                                ),
                              ),
                            if (expanded)
                              Container(
                                padding: const EdgeInsets.all(12),
                                decoration: BoxDecoration(
                                  color: AppColors.surface,
                                  borderRadius: BorderRadius.circular(16),
                                ),
                                child: OrderEventsTimeline(order: order),
                              ),
                            const SizedBox(height: 8),
                            DeliveryPartnerContactCard(
                              order: order,
                              onSupport: () => context.push('/account/help'),
                            ),
                          ],
                        ),
                      ),
                    ),
                  ),
                ),
              ],
            );
          },
        ),
      ),
    );
  }
}

/// Decorative diagram only: no coordinates, markers or route are fabricated.
class _StaticMapPainter extends CustomPainter {
  const _StaticMapPainter();
  @override
  void paint(Canvas canvas, Size size) {
    final paint = Paint()
      ..color = AppColors.surface
      ..strokeWidth = 24;
    for (double x = -size.height; x < size.width + size.height; x += 100) {
      canvas.drawLine(
        Offset(x, 0),
        Offset(x + size.height, size.height),
        paint,
      );
    }
    for (double y = 180; y < size.height; y += 150) {
      canvas.drawLine(Offset(0, y), Offset(size.width, y - 80), paint);
    }
  }

  @override
  bool shouldRepaint(covariant CustomPainter oldDelegate) => false;
}

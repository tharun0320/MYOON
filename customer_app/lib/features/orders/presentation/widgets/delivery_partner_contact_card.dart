import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';

import '../../../../core/theme/app_colors.dart';
import '../../../checkout/domain/checkout_models.dart';
import '../../domain/models/delivery_partner_contact.dart';
import '../../domain/models/order_list_entry.dart';

/// Order-scoped delivery assistance. Preview actions never reach a launcher.
class DeliveryPartnerContactCard extends StatelessWidget {
  const DeliveryPartnerContactCard({
    super.key,
    required this.order,
    required this.onSupport,
    this.launcher,
  });

  final OrderListEntry order;
  final VoidCallback onSupport;
  final DeliveryContactLauncher? launcher;

  Future<void> _contact(
    BuildContext context,
    DeliveryPartnerContact partner,
    DeliveryContactAction action,
  ) async {
    void explain(String message) {
      ScaffoldMessenger.of(context)
        ..hideCurrentSnackBar()
        ..showSnackBar(SnackBar(content: Text(message)));
    }

    if (order.isSample || partner.isPreview) {
      explain('Preview only — no call or message was opened.');
      return;
    }
    if (launcher == null) {
      explain(
        'Delivery contact actions are not connected yet. Please use Help & Support.',
      );
      return;
    }
    try {
      await launcher!.open(partner.destination(action));
    } catch (_) {
      // Never print contact details or device errors containing destinations.
      if (context.mounted) {
        explain('Unable to open delivery contact. Please use Help & Support.');
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    final supplied = order.deliveryPartner;
    final partner =
        supplied != null &&
            supplied.orderId == order.id &&
            supplied.assignmentId.trim().isNotEmpty &&
            supplied.authorized &&
            supplied.state == DeliveryAssignmentState.available &&
            (!supplied.isPreview || (kDebugMode && order.isSample)) &&
            (!order.isSample || kDebugMode)
        ? supplied
        : null;
    final active =
        !order.status.isPast &&
        order.status != OrderListStatus.placed &&
        order.status != OrderListStatus.pending &&
        order.status != OrderListStatus.unknown &&
        order.fulfillment == FulfillmentMethod.homeDelivery;
    final canCall = active && (partner?.canCall ?? false);
    final canMessage = active && (partner?.canMessage ?? false);
    final hasActions = canCall || canMessage;
    final name = partner?.name?.trim();
    final status = order.status == OrderListStatus.cancelled
        ? 'Order cancelled · delivery contact closed'
        : order.status == OrderListStatus.delivered
        ? 'Delivery completed'
        : partner == null || partner.state == DeliveryAssignmentState.unassigned
        ? 'Waiting for delivery partner'
        : hasActions
        ? 'Partner assigned · contact available'
        : 'Partner assigned · contact currently unavailable';
    final avatar = partner?.avatarUrl;
    final avatarUri = Uri.tryParse(avatar ?? '');
    final showAvatar =
        active &&
        avatarUri?.scheme == 'https' &&
        (avatarUri?.host.isNotEmpty ?? false);
    const fallback = Icon(LucideIcons.userRound, color: AppColors.secondary);

    return Container(
      key: const Key('delivery-partner-card'),
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        color: AppColors.surface,
        border: Border.all(color: AppColors.border),
        borderRadius: BorderRadius.circular(20),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Container(
                width: 48,
                height: 48,
                decoration: const BoxDecoration(
                  shape: BoxShape.circle,
                  color: AppColors.surfaceMuted,
                ),
                clipBehavior: Clip.antiAlias,
                child: showAvatar
                    ? Image.network(
                        avatar!,
                        fit: BoxFit.cover,
                        errorBuilder: (_, _, _) => fallback,
                      )
                    : fallback,
              ),
              const SizedBox(width: 12),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    const Text(
                      'Delivery partner',
                      style: TextStyle(
                        color: AppColors.textPrimary,
                        fontSize: 16,
                        fontWeight: FontWeight.w700,
                      ),
                    ),
                    if (active && name != null && name.isNotEmpty) ...[
                      const SizedBox(height: 4),
                      Text(
                        name,
                        style: const TextStyle(
                          color: AppColors.textPrimary,
                          fontSize: 14,
                          fontWeight: FontWeight.w600,
                        ),
                      ),
                    ],
                    const SizedBox(height: 4),
                    Text(
                      status,
                      style: const TextStyle(
                        color: AppColors.textBody,
                        fontSize: 12,
                        height: 1.5,
                      ),
                    ),
                  ],
                ),
              ),
            ],
          ),
          if (hasActions) ...[
            const SizedBox(height: 16),
            if (order.isSample || partner!.isPreview) ...[
              const Text(
                'PREVIEW CONTACT · actions are simulated',
                style: TextStyle(
                  color: AppColors.primary,
                  fontSize: 11,
                  fontWeight: FontWeight.w700,
                ),
              ),
              const SizedBox(height: 12),
            ],
            LayoutBuilder(
              builder: (context, constraints) {
                final buttons = <Widget>[
                  if (canCall)
                    FilledButton.icon(
                      key: const Key('delivery-call'),
                      onPressed: () => _contact(
                        context,
                        partner!,
                        DeliveryContactAction.call,
                      ),
                      style: FilledButton.styleFrom(
                        backgroundColor: AppColors.primary,
                        foregroundColor: AppColors.onPrimary,
                        minimumSize: const Size(0, 48),
                      ),
                      icon: const Icon(LucideIcons.phone, size: 18),
                      label: const Text('Call'),
                    ),
                  if (canMessage)
                    OutlinedButton.icon(
                      key: const Key('delivery-message'),
                      onPressed: () => _contact(
                        context,
                        partner!,
                        DeliveryContactAction.message,
                      ),
                      style: OutlinedButton.styleFrom(
                        foregroundColor: AppColors.secondaryDark,
                        side: const BorderSide(color: AppColors.secondary),
                        minimumSize: const Size(0, 48),
                      ),
                      icon: const Icon(
                        LucideIcons.messageCircle,
                        color: AppColors.secondary,
                        size: 18,
                      ),
                      label: const Text('Message'),
                    ),
                ];
                final stacked =
                    constraints.maxWidth < 300 ||
                    MediaQuery.textScalerOf(context).scale(14) > 21;
                return stacked
                    ? Column(
                        crossAxisAlignment: CrossAxisAlignment.stretch,
                        children: [
                          for (var i = 0; i < buttons.length; i++) ...[
                            if (i > 0) const SizedBox(height: 8),
                            buttons[i],
                          ],
                        ],
                      )
                    : Row(
                        children: [
                          for (var i = 0; i < buttons.length; i++) ...[
                            if (i > 0) const SizedBox(width: 12),
                            Expanded(child: buttons[i]),
                          ],
                        ],
                      );
              },
            ),
          ] else ...[
            const SizedBox(height: 12),
            const Text(
              'Need help with this order? Our support team can help.',
              style: TextStyle(
                color: AppColors.textBody,
                fontSize: 12,
                height: 1.5,
              ),
            ),
          ],
          const SizedBox(height: 8),
          TextButton.icon(
            onPressed: onSupport,
            style: TextButton.styleFrom(
              minimumSize: const Size(0, 48),
              foregroundColor: AppColors.secondaryDark,
            ),
            icon: const Icon(
              LucideIcons.headset,
              color: AppColors.secondary,
              size: 18,
            ),
            label: const Text('Help & Support'),
          ),
        ],
      ),
    );
  }
}

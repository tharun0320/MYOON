import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../../../core/theme/app_colors.dart';
import '../../domain/models/order_confirmation.dart';
import '../providers/order_confirmation_provider.dart';
import '../../../auth/presentation/providers/auth_provider.dart';
import '../../../auth/domain/repositories/auth_repository.dart';
import '../widgets/order_confirmation_sections.dart';

class OrderConfirmationPreviewScreen extends ConsumerWidget {
  const OrderConfirmationPreviewScreen({super.key, required this.scenario});
  final String scenario;
  @override
  Widget build(BuildContext context, WidgetRef ref) {
    if (!kDebugMode || ref.watch(authRepositoryProvider).isConfigured) {
      return const SizedBox.shrink();
    }
    return ref
        .watch(orderConfirmationPreviewProvider(scenario))
        .when(
          data: (data) => OrderConfirmationScreen(data: data),
          loading: () => const Scaffold(
            body: Center(
              child: CircularProgressIndicator(
                semanticsLabel: 'Loading sample confirmation',
              ),
            ),
          ),
          error: (_, _) => Scaffold(
            appBar: AppBar(title: const Text('Confirmation preview')),
            body: Center(
              child: Padding(
                padding: const EdgeInsets.all(24),
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    const Text(
                      'Sample confirmation is unavailable. No order has been created.',
                      textAlign: TextAlign.center,
                    ),
                    const SizedBox(height: 16),
                    TextButton(
                      onPressed: () => ref.invalidate(
                        orderConfirmationPreviewProvider(scenario),
                      ),
                      child: const Text('Retry preview'),
                    ),
                    TextButton(
                      onPressed: () => context.go('/home'),
                      child: const Text('Continue Shopping'),
                    ),
                  ],
                ),
              ),
            ),
          ),
        );
  }
}

/// Read-only WN_UI confirmation composition. No submission or state mutations.
class OrderConfirmationScreen extends StatelessWidget {
  const OrderConfirmationScreen({super.key, required this.data});
  final OrderConfirmationViewModel data;
  @override
  Widget build(BuildContext context) => Scaffold(
    backgroundColor: AppColors.surface,
    body: SafeArea(
      child: Center(
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 760),
          child: CustomScrollView(
            key: const Key('confirmation-scroll'),
            slivers: [
              SliverPadding(
                padding: const EdgeInsets.fromLTRB(24, 40, 24, 24),
                sliver: SliverList.list(
                  children: [
                    ConfirmationHeader(data: data),
                    const SizedBox(height: 24),
                    ConfirmationFulfillmentCard(data: data),
                    const SizedBox(height: 20),
                    ConfirmationItemsCard(data: data),
                    const SizedBox(height: 20),
                    ConfirmationPaymentSummary(data: data),
                  ],
                ),
              ),
              SliverFillRemaining(
                hasScrollBody: false,
                child: Padding(
                  padding: const EdgeInsets.fromLTRB(24, 0, 24, 24),
                  child: Align(
                    alignment: Alignment.bottomCenter,
                    child: ConfirmationActions(
                      onViewOrders: () => ScaffoldMessenger.of(context)
                        ..clearSnackBars()
                        ..showSnackBar(
                          const SnackBar(
                            content: Text(
                              'My Orders is not available in this frontend preview. No order has been created.',
                            ),
                          ),
                        ),
                      onContinueShopping: () => context.go('/home'),
                    ),
                  ),
                ),
              ),
            ],
          ),
        ),
      ),
    ),
  );
}

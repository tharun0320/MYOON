import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../products/presentation/providers/product_providers.dart';
import '../../data/fixtures/order_confirmation_preview_fixture.dart';
import '../../domain/models/order_confirmation.dart';

final orderConfirmationPreviewProvider = FutureProvider.autoDispose
    .family<OrderConfirmationViewModel, String>((ref, scenario) {
      return loadOrderConfirmationPreview(
        ref.watch(productRepositoryProvider),
        scenario,
      );
    });

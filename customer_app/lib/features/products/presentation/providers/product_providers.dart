import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../home/data/repositories/home_repository.dart';
import '../../data/repositories/preview_product_repository.dart';
import '../../data/repositories/supabase_product_repository.dart';
import '../../domain/models/product_details.dart';
import '../../domain/repositories/product_repository.dart';

/// True when products come from the live development catalog (the Home
/// backend or the Product Details backend). Sample descriptions, options,
/// stock and reviews are then never attached; the preview fixtures stay for
/// the on-device preview and tests.
final productDetailsUsesLiveCatalogProvider = Provider<bool>(
  (ref) => HomeBackendConfig.enabled || ProductBackendConfig.enabled,
);

/// True when any published product is looked up by ID through
/// `get_product_details` (proposal 006, once applied and approved).
final productDetailsUsesLiveBackendProvider = Provider<bool>(
  (ref) => ProductBackendConfig.enabled,
);

final productRepositoryProvider = Provider<ProductRepository>(
  (ref) => ref.watch(productDetailsUsesLiveBackendProvider)
      ? SupabaseProductRepository.fromConfiguredClient()
      : PreviewProductRepository(
          ref.watch(homeRepositoryProvider),
          enrich: !ref.watch(productDetailsUsesLiveCatalogProvider),
        ),
);
final productDetailsProvider = FutureProvider.autoDispose
    .family<ProductDetails?, String>(
      (ref, id) => ref.watch(productRepositoryProvider).getById(id),
    );

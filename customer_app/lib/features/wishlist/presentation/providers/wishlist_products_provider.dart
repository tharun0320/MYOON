import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../products/domain/models/product_details.dart';
import '../../../products/presentation/providers/product_providers.dart';
import 'wishlist_provider.dart';

typedef WishlistEntry = ({String id, AsyncValue<ProductDetails?> details});

/// A read-only projection of the existing ID set and shared product lookups.
/// Each lookup loads/retries independently; removing one ID does not reload others.
final wishlistEntriesProvider = Provider.autoDispose<List<WishlistEntry>>((
  ref,
) {
  return [
    for (final id in ref.watch(wishlistProvider))
      (id: id, details: ref.watch(productDetailsProvider(id))),
  ];
});

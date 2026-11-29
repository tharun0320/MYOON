import 'package:flutter/material.dart';

import '../../features/home/data/models/store_model.dart';
import 'store_card.dart';

/// Backward-compatible alias for the canonical StoreCard.
class HomeBoutiqueStoreCard extends StatelessWidget {
  const HomeBoutiqueStoreCard({
    super.key,
    required this.store,
    required this.onTap,
  });

  final StoreModel store;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    return StoreCard(
      store: store,
      onTap: onTap,
      display: StoreCardDisplay.homeBoutique,
    );
  }
}

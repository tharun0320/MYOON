# Locked designs
The owner explicitly locks the following visual designs. Functional fixes still require the requested scope, regression evidence and preservation of appearance; a lock is not proof code has no bugs.

| Component | Actual Flutter source |
|---|---|
| ProductCard | [product_card.dart](../../lib/core/widgets/product_card.dart) |
| StoreCard | [store_card.dart](../../lib/core/widgets/store_card.dart); also preserve the [Home boutique card](../../lib/core/widgets/home_boutique_store_card.dart) in its completed context |
| Shared Filter Sheet | [search_filter_sheet.dart](../../lib/features/search/presentation/widgets/search_filter_sheet.dart), [shared components](../../lib/core/widgets/filter_sheet_components.dart); store-list options use [store_listing_filter_sheet.dart](../../lib/features/nearby_stores/presentation/store_listing_filter_sheet.dart) |
| CartItemCard | [cart_item_card.dart](../../lib/features/cart/presentation/widgets/cart_item_card.dart), [line row](../../lib/features/cart/presentation/widgets/cart_line_row.dart), [quantity stepper](../../lib/features/cart/presentation/widgets/cart_quantity_stepper.dart) |
| Cart Order Summary | [cart_order_summary.dart](../../lib/features/cart/presentation/widgets/cart_order_summary.dart) |
| Cart Boutique Switcher | [cart_boutique_switcher.dart](../../lib/features/cart/presentation/widgets/cart_boutique_switcher.dart) |
| Cart checkout button styling | Sticky footer within [cart_screen.dart](../../lib/features/cart/presentation/screens/cart_screen.dart) |

Preserve completed screen/header/bottom-navigation designs outside the explicit task. Do not add another filter sheet or substitute a new product/store card. Backend migration is not authorization to redesign UI.

Other screens are implemented and tested to different scopes; do not mark them owner-approved without an explicit review record. Recent Account and Order Details handovers requested visual review; approval has not been independently recorded. Source fidelity, test passing, and owner approval are three different facts.

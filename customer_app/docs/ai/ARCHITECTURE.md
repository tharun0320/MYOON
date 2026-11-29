# Architecture
The current app is feature-first Flutter with repository boundaries and Riverpod state. It is not a backend-connected clean-architecture implementation for every feature; Home retains data-layer catalog models.

## Read the real flow
`main.dart → ProviderScope → CustomerApp → appRouterProvider → StatefulShellRoute`.
[Routes](../../lib/app/routes.dart) begin at /login. Debug Home access does not authenticate. [Navigation access](../../lib/app/navigation/navigation_access.dart) denies shopping paths in release/profile builds.

| Concern | Existing source of truth |
|---|---|
| Catalog | [HomeRepository](../../lib/features/home/data/repositories/home_repository.dart), PreviewHomeRepository, shared Home fixtures |
| Listing/card adapter | [ProductCardData](../../lib/core/models/product_card_data.dart), shared Money |
| Product details | [ProductRepository](../../lib/features/products/domain/repositories/product_repository.dart), productDetailsProvider, productSelectionProvider |
| Search/nearby | [SearchRepository](../../lib/features/search/domain/repositories/search_repository.dart), isolated request/filter state |
| Stores | [StoreRepository](../../lib/features/stores/domain/repositories/store_repository.dart), catalog-backed adapter |
| Wishlist | [wishlistProvider](../../lib/features/wishlist/presentation/providers/wishlist_provider.dart), one stable ID set; product projection reuses detail lookup |
| Cart | [cartControllerProvider](../../lib/features/cart/presentation/providers/cart_controller.dart), CartSelection/CartLine/CartState grouped by store |
| Checkout | [checkoutDraftProvider](../../lib/features/checkout/presentation/providers/checkout_draft_provider.dart), typed capabilities and quotes |
| Orders | [OrdersRepository](../../lib/features/orders/domain/repositories/orders_repository.dart), ordersEntriesProvider and orderDetailsProvider |
| Auth | [AuthRepository](../../lib/features/auth/domain/repositories/auth_repository.dart), preview adapter and existing AuthController |
| Account | [accountProfileProvider](../../lib/features/account/presentation/providers/account_profile_provider.dart), read-only auth projection, no second session |
| Saved Addresses | [AddressRepository](../../lib/features/addresses/data/address_repository.dart), session-only MemoryAddressRepository and addressBookProvider; reuses Checkout DeliveryAddress and validation |

## Changes
Keep presentation separate from domain calculations and service access. Add a feature-local model/repository only when it represents a needed boundary; prefer existing contracts. Do not calculate fees in widgets. Retain provider lifecycle/cancellation, immutable collections and stable IDs. Future backend adapters must preserve these semantics and replace fixtures through contracts, not duplicate state.

## Navigation
Visible slots: Home, Categories, Stylist AI, Orders, Account. Branch indexes: 0, 1, null, 2, 3. Search, Cart, Wishlist, Store/Product Details, Checkout and Order Details are root overlays/routes. There is no /otp page: OTP is a six-cell modal. There is no live Tracking route. Use push/pop for overlays and existing branch navigation for tabs; test Back, scroll, filters and state retention.

## Auth foundation superseding the prior disconnected-only milestone
Owner selected NEW Supabase Auth/PostgreSQL (Storage later) on 28 October 2026.
SDK session/repository/guards are locally implemented and configuration gated.
Remote project creation/schema application require approval; old projects are
excluded. All catalog/commerce backends remain fixtures. See
[auth report](../SUPABASE_AUTH_FOUNDATION.md).

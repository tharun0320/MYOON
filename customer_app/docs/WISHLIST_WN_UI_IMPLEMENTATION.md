# Wishlist / Saved Products — WN_UI implementation

26 October 2026. Frontend development preview only.

## Source inspection and design interpretation

Read `AGENTS.md` before implementation. Only `customer_app` was edited;
`WN_UI` remained read-only and WearNow-Development was not used.

The actual WN_UI source has **no dedicated Wishlist screen or route**. Its
intended entry is `src/screens/AccountScreen.jsx` → Shopping → **Wishlist &
Saved Items**, displaying the saved count. That row currently navigates to
Categories. `src/components/shell/AppShell.jsx` confirms there is no Wishlist
destination. This implementation supplies the requested destination using
existing WN_UI patterns, rather than claiming a pixel-identical source page:

- AccountScreen: #FAFAFA surface, centered 20 px / 700 title, slate typography.
- `src/screens/SearchScreen.jsx`: two-column listing with existing ProductCard.
- `src/components/ui/EmptyState.jsx`: 72 px lavender circle, 36 px purple icon,
  18 px bold heading, 13 px slate supporting copy and primary action.
- `src/components/ui/PrimaryButton.jsx`: brand-purple action with white text
  and 14 dp corners; Flutter increases the empty-state action's touch target
  to at least 48 dp and permits text wrapping.
- `src/components/ui/ProductCard.jsx`: heart toggles separately from product
  navigation; `src/context/AppContext.jsx`: one shared ID collection.

Flutter reuses the exact existing `ProductCard`, its prices and provenance
labels. Two columns use 16 dp outer insets, 12 dp gaps and natural card height;
the content width caps at 760 dp on larger screens. The empty state can grow and
scroll on small screens or at enlarged text sizes. No filters were added to
Wishlist, and the approved cards and filter sheets were not edited.

## Architecture and existing state reuse

- `lib/features/wishlist/presentation/providers/wishlist_provider.dart` remains
  the **sole mutable collection** of saved product IDs, shared by every heart.
  It is session-local, with immutable published sets. Duplicate seed IDs and
  blank IDs do not produce duplicate cards. Local edits take precedence over
  stale catalog seed metadata, so Home refresh cannot resurrect removed items.
- The existing HomeController favorite helper now delegates to that provider.
  It no longer edits a separate ProductModel favorite flag. Model
  `isWishlisted` remains catalog seed metadata for compatibility; every visible
  heart reads `wishlistProvider` directly.
- `wishlist_products_provider.dart` is a read-only projection of saved IDs and
  the existing `productDetailsProvider(id)`. It owns no second saved list or
  copied catalog. The same ProductRepository supplies canonical ProductModel,
  ProductCardData and Money records used by Product Details.
- Each ID resolves independently. Loaded cards remain usable while another ID
  loads or fails. Retry invalidates only the failed lookup. Null/deleted or
  mismatched-ID responses display an unavailable item with a remove action;
  no substitute product, price or record is invented. Missing IDs remain saved
  until explicitly removed. The count includes these unresolved saved entries.
- `wishlist_screen.dart` owns only its scroll controller and UI. Pushing Product
  Details retains the mounted Wishlist page, ID state and scroll position.
  Removing from either page updates all mounted consumers immediately.
- Wishlist explains **Saved for this app session only. No account sync.**
  Removal feedback is local. There is no storage, database, account linking,
  HTTP wishlist request or success claim about authenticated synchronization.

## Navigation

`/wishlist` is a root GoRouter subpage, outside the five-tab shell. It pushes
the existing `/product/:id` page using the exact URI-encoded stable ID. Back
pops the existing stack; direct entry without a stack falls back to Home.
The route is blocked outside debug builds by the existing preview guard.

Flutter currently has no implemented Account screen or permanent Wishlist
entry. A clearly labeled **Debug · Open Wishlist** button is therefore exposed
at the end of Home content, compiled only in debug and only when its navigation
callback exists. Home's header and five-tab navigation are unchanged. The
proposed permanent location, for owner approval, is Account → Shopping →
Wishlist & Saved Items, matching WN_UI. This task does not implement Account or
add a sixth bottom-navigation tab.

## Checkpoint and boundaries

Recoverable pre-change working copy:
`backups/wishlist_before/working-copy.tar`, with Git binary diff and status next
to it. The archive includes the existing uncommitted frontend work; it excludes
Git internals, generated build files, previous backups and verification logs.

Byte comparisons against the checkpoint confirm ProductCard, StoreCard, shared
filter components, SearchFilterSheet and Nearby Stores' sheet are unchanged.
No Cart, Checkout, Orders or Stylist implementation was added. Other completed
screens received no design changes; Home has only the authorized debug footer
entry and the legacy favorite helper now shares state.

## Tests and emulator verification

New tests cover saving, removal, unique IDs, stale seeds, session isolation,
empty/multiple saved states, canonical catalog object identity and INR minor
units, loading, partial errors/retry, missing products, rejected mismatched
responses, debug route access and responsive layouts at 320/412/800 dp with
1×/2× text. The normal journey tests Product Details navigation, Home and
Wishlist scroll restoration, shared hearts and unchanged auth/cart state.
The cross-screen test exercises actual Home, Search, Nearby Products, Store
Details, Product Details and Wishlist with the same ProviderContainer.

The existing Home favorite-helper test retains its save-toggle check and now
asserts the authoritative shared provider and unchanged catalog identity,
instead of expecting mutation of a second favorite flag. No existing test was
removed or disabled. Existing approved card goldens are not regenerated.

Validation: `flutter analyze` reports **no issues**; `flutter test` reports
**300 passed**, including 14 new Wishlist tests. `dart format` checks all 202
Dart files with zero changes. Approved card golden tests pass unchanged.

Android verification used **WearNow_Pixel_8_API_36 / emulator-5554** with the
normal `main.dart` bootstrap, real debug Login gate and preview repositories,
without overridden providers, synthetic products or injected saves. The
integration journey passed: Home heart save → debug Wishlist entry → exact
product and price → Product Details → back → remove → empty state → back to
Home with the correct heart and scroll state. It then saved six catalog
products through Home hearts, checked multiple saved cards, opened another
Product Details page and verified Wishlist scroll restoration on return.
Authentication remains unavailable and cart quantity remains zero.

Unedited Android integration captures:

- [Saved from Home](screenshots/wishlist/01_saved_from_home.png)
- [Wishlist with exact saved product](screenshots/wishlist/02_wishlist_saved_product.png)
- [Existing Product Details](screenshots/wishlist/03_saved_product_details.png)
- [Empty after removal](screenshots/wishlist/04_wishlist_empty_after_removal.png)
- [Multiple products](screenshots/wishlist/05_wishlist_multiple_products.png)
- [Scroll restored after Product Details](screenshots/wishlist/06_wishlist_scroll_restored.png)

After integration verification, the normal debug app was rebuilt from
`lib/main.dart` and launched without a test harness. Used Android taps to open
Home, save the kurta and jacket, scroll to **Debug · Open Wishlist**, and open
Wishlist. Native UI inspection confirms two saved products, selected hearts,
the exact ₹3,499 / ₹2,899 prices and session-only notice. The app is left on
that page for owner visual review:
[Normal app with two saved products](screenshots/wishlist/07_normal_app_visual_review.png).
This final native capture includes Android system bars.

Existing remote illustrative catalog media retains the shared card's media
fallback if it is unavailable; Wishlist does not replace it with invented
product photos. Local verification logs and byte comparisons are in ignored
`artifacts/wishlist_*` files.

## Future authenticated persistence

Introduce a typed WishlistRepository behind the existing notifier when backend
work is authorized. Define authenticated ownership, save/remove idempotency,
server ordering, initial load and merge policy, optimistic rollback, offline
behavior, logout/account-switch clearing, pagination and product deletion
semantics. Provide batch catalog resolution for large saved collections and
preserve canonical ProductCardData/Money. Replace the debug entry only after
approval of the permanent Account destination. Do not infer authenticated
identity from this frontend preview or claim persistence before implementing it.

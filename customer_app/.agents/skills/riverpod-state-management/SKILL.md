---
name: riverpod-state-management
description: "Change or debug WearNow Riverpod state/provider lifecycles while preserving the single existing source of truth."
---
# riverpod-state-management

## When to use
Change or debug WearNow Riverpod state/provider lifecycles while preserving the single existing source of truth.

## Required context
Read the active root instructions and [shared policy](../../../docs/ai/README.md), then [ARCHITECTURE](../../../docs/ai/ARCHITECTURE.md), [BUSINESS_RULES](../../../docs/ai/BUSINESS_RULES.md), [TESTING_STRATEGY](../../../docs/ai/TESTING_STRATEGY.md).

## Workflow
1. Locate the owning provider and all screen consumers; trace repository dependencies and family keys.
2. Choose the existing Notifier/FutureProvider/StreamProvider pattern instead of adding parallel state.
3. Preserve immutable collections, edited wishlist IDs, serialized cart operations, cancellation and autoDispose intent.
4. For auth/profile streams subscribe before publishing an initial snapshot so broadcast updates cannot be lost.
5. Test shared updates, stale results, errors, disposal and source-screen retention.

## Relevant files
- [lib/features/wishlist/presentation/providers/wishlist_provider.dart](../../../lib/features/wishlist/presentation/providers/wishlist_provider.dart)
- [lib/features/cart/presentation/providers/cart_controller.dart](../../../lib/features/cart/presentation/providers/cart_controller.dart)
- [lib/features/account/presentation/providers/account_profile_provider.dart](../../../lib/features/account/presentation/providers/account_profile_provider.dart)

## Constraints
Do not fake successful auth or service writes through provider state.

## Verification
Use repository/provider overrides and existing cross-screen tests; confirm there is no extra cart/wishlist/orders/session store.

## Deliverables
A lifecycle-safe provider change with behavior coverage and state ownership documented.

## Common mistakes
Seeding a second wishlist; resetting local edits on catalog refresh; losing broadcast events during an async initial yield.

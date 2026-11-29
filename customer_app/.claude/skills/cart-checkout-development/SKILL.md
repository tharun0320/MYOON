---
name: cart-checkout-development
description: "Work on authorized WearNow cart/checkout behavior using store-scoped saved carts and typed quote/draft contracts."
---
# cart-checkout-development

## When to use
Work on authorized WearNow cart/checkout behavior using store-scoped saved carts and typed quote/draft contracts.

## Required context
Read the active root instructions and [shared policy](../../../docs/ai/README.md), then [BUSINESS_RULES](../../../docs/ai/BUSINESS_RULES.md), [LOCKED_COMPONENTS](../../../docs/ai/LOCKED_COMPONENTS.md), [TESTING_STRATEGY](../../../docs/ai/TESTING_STRATEGY.md).

## Workflow
1. Read CartController, CartPreviewPolicy, CartState and the selected StoreCart.
2. Trace CheckoutDraft/Capabilities/Quote and CartOrderTotals; identify which charges are supplied versus pending.
3. Preserve other boutiques, selected variants and quantities while changing only the requested behavior.
4. Keep fee computation outside widgets; reject store/subtotal/currency mismatch and preserve a truthful visible pending Total.
5. Verify checkout preview never clears carts or claims purchase/payment success.

## Relevant files
- [lib/features/cart/presentation/providers/cart_controller.dart](../../../lib/features/cart/presentation/providers/cart_controller.dart)
- [lib/features/cart/domain/cart_order_totals.dart](../../../lib/features/cart/domain/cart_order_totals.dart)
- [lib/features/checkout/presentation/providers/checkout_draft_provider.dart](../../../lib/features/checkout/presentation/providers/checkout_draft_provider.dart)

## Constraints
Cart item/summary/switcher/checkout-button visuals are locked; no actual checkout or booking.

## Verification
Test one/multiple stores, quantity/variant preservation, known/unknown quotes, integer totals and relevant Android journey.

## Deliverables
Scoped commerce change, business tests and preserved approved Cart styling.

## Common mistakes
Hardcoded delivery charges; interpreting preview delivery/COD controls as verified offers.

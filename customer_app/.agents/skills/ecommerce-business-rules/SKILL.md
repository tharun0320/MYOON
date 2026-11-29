---
name: ecommerce-business-rules
description: "Review or implement WearNow commerce behavior involving boutique scope, variants, Money, eligibility or historical snapshots."
---
# ecommerce-business-rules

## When to use
Review or implement WearNow commerce behavior involving boutique scope, variants, Money, eligibility or historical snapshots.

## Required context
Read the active root instructions and [shared policy](../../../docs/ai/README.md), then [BUSINESS_RULES](../../../docs/ai/BUSINESS_RULES.md), [ARCHITECTURE](../../../docs/ai/ARCHITECTURE.md), [BACKEND_INTEGRATION_PLAN](../../../docs/ai/BACKEND_INTEGRATION_PLAN.md).

## Workflow
1. Trace supplied product/store/variant identities and price/availability provenance.
2. Validate one boutique per checkout while preserving other saved store carts.
3. Use Money integer minor units and currency validation; distinguish unknown charges from explicit zero.
4. Use supplied variant eligibility and immutable historical prices; never resolve current catalog prices for an order.
5. Flag legacy catalog decimal compatibility or quote-contract discrepancies; change them only in an authorized task.

## Relevant files
- [lib/core/commerce/commerce_models.dart](../../../lib/core/commerce/commerce_models.dart)
- [lib/core/models/product_card_data.dart](../../../lib/core/models/product_card_data.dart)
- [lib/features/cart/domain/cart_models.dart](../../../lib/features/cart/domain/cart_models.dart)

## Constraints
No real reservations, payments, order submission or fulfillment mutation in preview.

## Verification
Test mixed stores/currencies, invalid/missing charges, variant changes, large values and historical snapshots.

## Deliverables
A business-rule-consistent change or evidence-based discrepancy report.

## Common mistakes
Inventing fees, stock, ETA or paid state; summing two boutiques for checkout.

---
name: orders-tracking-development
description: "Work on authorized WearNow order history/details or planning for tracking; distinguish existing sample timelines from unimplemented live Tracking."
---
# orders-tracking-development

## When to use
Work on authorized WearNow order history/details or planning for tracking; distinguish existing sample timelines from unimplemented live Tracking.

## Required context
Read the active root instructions and [shared policy](../../../docs/ai/README.md), then [FEATURE_STATUS](../../../docs/ai/FEATURE_STATUS.md), [BUSINESS_RULES](../../../docs/ai/BUSINESS_RULES.md), [BACKEND_INTEGRATION_PLAN](../../../docs/ai/BACKEND_INTEGRATION_PLAN.md).

## Workflow
1. Inspect OrdersRepository, list/detail providers, stable IDs and historical item/price snapshots.
2. Check whether the task concerns Confirmation debug scenarios, My Orders, Details or the separately planned live Tracking feature.
3. Render only supplied fulfillment/payment/charge/event data, with payment status separate from fulfillment.
4. Keep source example events isolated and labeled debug fixtures; upcoming estimates remain upcoming.
5. Preserve Orders tab/filter/scroll on detail Back; handle unknown IDs and absent records.

## Relevant files
- [lib/features/orders/domain/models/order_list_entry.dart](../../../lib/features/orders/domain/models/order_list_entry.dart)
- [lib/features/orders/presentation/providers/orders_provider.dart](../../../lib/features/orders/presentation/providers/orders_provider.dart)
- [lib/features/orders/presentation/screens/order_details_screen.dart](../../../lib/features/orders/presentation/screens/order_details_screen.dart)

## Constraints
No live Tracking screen/services unless separately authorized; this skill does not authorize them.

## Verification
Run order identity/history/missing-data/navigation tests and relevant device driver; verify cart/auth are unchanged.

## Deliverables
Authorized order-screen change or tracking contract plan with truthful provenance.

## Common mistakes
Inferring Paid from Delivered; creating rider positions/events/ETA; treating Confirmation as order creation.

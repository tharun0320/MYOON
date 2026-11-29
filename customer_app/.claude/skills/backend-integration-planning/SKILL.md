---
name: backend-integration-planning
description: "Plan a future WearNow backend adapter or API contract without installing packages or connecting services."
---
# backend-integration-planning

## When to use
Plan a future WearNow backend adapter or API contract without installing packages or connecting services.

## Required context
Read the active root instructions and [shared policy](../../../docs/ai/README.md), then [BACKEND_INTEGRATION_PLAN](../../../docs/ai/BACKEND_INTEGRATION_PLAN.md), [BUSINESS_RULES](../../../docs/ai/BUSINESS_RULES.md), [SECURITY_RULES](../../../docs/ai/SECURITY_RULES.md).

## Workflow
1. Inventory current repository contracts, fixture provenance and unresolved product requirements.
2. Separate owner-approved requirements from historical stack candidates and new proposals.
3. Define needed typed identities, integer pricing, quote validity, auth/ownership, idempotency and error contracts.
4. Map a future adapter into existing providers, retaining local state and locked UI.
5. List decisions, migration/test requirements and approvals needed before implementation.

## Relevant files
- [lib/features/home/data/repositories/home_repository.dart](../../../lib/features/home/data/repositories/home_repository.dart)
- [lib/features/auth/domain/repositories/auth_repository.dart](../../../lib/features/auth/domain/repositories/auth_repository.dart)
- [lib/features/checkout/domain/checkout_models.dart](../../../lib/features/checkout/domain/checkout_models.dart)

## Constraints
Planning only; no packages, keys, environment edits, service calls or permission changes.

## Verification
Validate proposed contracts against current models and business invariants; label unverified service capabilities.

## Deliverables
A source-backed integration plan and unresolved decision list, with no service changes.

## Common mistakes
Assuming Supabase/Firebase/Node are already selected or configured; turning a plan into live code.

---
name: architecture-review
description: "Assess WearNow architecture or a proposed change against actual code, shared state and frontend boundaries without inventing completion."
---
# architecture-review

## When to use
Assess WearNow architecture or a proposed change against actual code, shared state and frontend boundaries without inventing completion.

## Required context
Read the active root instructions and [shared policy](../../../docs/ai/README.md), then [ARCHITECTURE](../../../docs/ai/ARCHITECTURE.md), [PROJECT_STRUCTURE](../../../docs/ai/PROJECT_STRUCTURE.md), [BUSINESS_RULES](../../../docs/ai/BUSINESS_RULES.md), [BACKEND_INTEGRATION_PLAN](../../../docs/ai/BACKEND_INTEGRATION_PLAN.md).

## Workflow
1. Trace the relevant feature and cross-feature dependencies from routes to contracts.
2. Distinguish current code, approved requirements, proposals and unknowns.
3. Assess duplicated state, layer coupling, lifecycle, Money/store identity and upgrade seams.
4. Explain concrete risks with source evidence and proportionate alternatives.
5. Record decisions/remaining questions; implementation requires its own authorized scope.

## Relevant files
- [lib/core/models/product_card_data.dart](../../../lib/core/models/product_card_data.dart)
- [lib/features/orders/domain/repositories/orders_repository.dart](../../../lib/features/orders/domain/repositories/orders_repository.dart)

## Constraints
Review does not authorize app/backend rewrites, package upgrades or UI changes.

## Verification
Check affected interfaces and current tests; do not infer backend capabilities from aspirational docs.

## Deliverables
A practical architecture assessment and bounded recommendations.

## Common mistakes
Claiming every feature follows a pure domain layer; imposing a universal folder template over actual code.

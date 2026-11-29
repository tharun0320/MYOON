---
name: refactoring
description: "Carry out an explicitly scoped WearNow refactor while preserving behavior, public contracts and approved visuals."
---
# refactoring

## When to use
Carry out an explicitly scoped WearNow refactor while preserving behavior, public contracts and approved visuals.

## Required context
Read the active root instructions and [shared policy](../../../docs/ai/README.md), then [ARCHITECTURE](../../../docs/ai/ARCHITECTURE.md), [CODE_QUALITY](../../../docs/ai/CODE_QUALITY.md), [LOCKED_COMPONENTS](../../../docs/ai/LOCKED_COMPONENTS.md), [DEVELOPMENT_WORKFLOW](../../../docs/ai/DEVELOPMENT_WORKFLOW.md).

## Workflow
1. Identify the requested refactor boundary, consumers and observable behavior before changing structure.
2. Checkpoint affected files and establish relevant passing tests.
3. Choose the smallest structural improvement; retain stable IDs, repository/provider ownership and route semantics.
4. Move/extract code without changing Money, eligibility, null handling or appearance; avoid unrelated cleanups.
5. Run regression checks and update imports/docs/handoff with any approved contract changes.

## Relevant files
- [lib/features/cart/domain/cart_models.dart](../../../lib/features/cart/domain/cart_models.dart)
- [lib/features/products/domain/models/product_details.dart](../../../lib/features/products/domain/models/product_details.dart)

## Constraints
No broad refactor inferred from a small feature request; preserve other agents' work.

## Verification
Compare behavior and relevant visual/state regressions; inspect task delta for accidental formatting elsewhere.

## Deliverables
A contained structural change with equivalent behavior and updated evidence.

## Common mistakes
Creating new abstractions without consumers; mixing redesign or backend integration into cleanup.

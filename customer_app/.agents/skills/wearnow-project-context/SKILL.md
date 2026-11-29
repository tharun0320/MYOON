---
name: wearnow-project-context
description: "Load WearNow project context when starting substantive work or switching agents; use before assuming feature status."
---
# wearnow-project-context

## When to use
Load WearNow project context when starting substantive work or switching agents; use before assuming feature status.

## Required context
Read the active root instructions and [shared policy](../../../docs/ai/README.md), then [PROJECT_OVERVIEW](../../../docs/ai/PROJECT_OVERVIEW.md), [FEATURE_STATUS](../../../docs/ai/FEATURE_STATUS.md), [HANDOFF](../../../docs/ai/HANDOFF.md), [ARCHITECTURE](../../../docs/ai/ARCHITECTURE.md).

## Workflow
1. Inspect root instructions, Git status and current handoff before planning changes.
2. Trace the relevant route to its screen, providers and repository; compare plans with actual source.
3. Identify frontend-only behavior, locked components, unresolved dependencies and the owner's scope.
4. State the relevant current facts and approval boundary; load only the additional task skill needed.

## Relevant files
- [lib/app/routes.dart](../../../lib/app/routes.dart)
- [lib/app/navigation/customer_tabs.dart](../../../lib/app/navigation/customer_tabs.dart)

## Constraints
Do not launch another feature or authorize service integrations while gathering context.

## Verification
Check that every claimed implemented feature has a source path and evidence scope; label unknowns rather than guessing.

## Deliverables
A concise source-backed task context and affected files, with existing work preserved.

## Common mistakes
Treating the old placeholder phase as current; assuming a plan or previous agent report proves completion.

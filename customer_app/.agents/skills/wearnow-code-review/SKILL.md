---
name: wearnow-code-review
description: "Review a WearNow task delta read-only for correctness, business rules, state reuse, scope and test evidence; use for Codex or Claude handoff review."
---
# wearnow-code-review

## When to use
Review a WearNow task delta read-only for correctness, business rules, state reuse, scope and test evidence; use for Codex or Claude handoff review.

## Required context
Read the active root instructions and [shared policy](../../../docs/ai/README.md), then [CODE_QUALITY](../../../docs/ai/CODE_QUALITY.md), [BUSINESS_RULES](../../../docs/ai/BUSINESS_RULES.md), [LOCKED_COMPONENTS](../../../docs/ai/LOCKED_COMPONENTS.md), [HANDOFF](../../../docs/ai/HANDOFF.md).

## Workflow
1. Identify the task baseline/checkpoint and include relevant untracked files, not only git diff HEAD.
2. Trace changes through models/providers/repositories/routes and compare them with the owner's request.
3. Review store/currency/variant identity, historical prices, missing-data states, preview honesty and locked UI.
4. Independently run appropriate checks when useful; distinguish previous agent claims from fresh evidence.
5. Report actionable findings with file/line, impact and verification limits; explicitly say if no findings were found.

## Relevant files
- [lib/app/routes.dart](../../../lib/app/routes.dart)
- [test/app/bottom_navigation_test.dart](../../../test/app/bottom_navigation_test.dart)

## Constraints
Stay read-only for review requests; this name avoids shadowing Claude's bundled code-review command.

## Verification
Validate suspected issues against source/test behavior; avoid speculative findings or claiming full coverage.

## Deliverables
Prioritized review findings and checked scope; no edits unless fixes are authorized.

## Common mistakes
Reviewing unrelated existing work as this task's delta; silently fixing code during a read-only review.

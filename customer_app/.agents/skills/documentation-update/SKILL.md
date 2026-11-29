---
name: documentation-update
description: "Update WearNow shared docs, source-backed feature status or implementation reports after substantive work without duplicating policy."
---
# documentation-update

## When to use
Update WearNow shared docs, source-backed feature status or implementation reports after substantive work without duplicating policy.

## Required context
Read the active root instructions and [shared policy](../../../docs/ai/README.md), then [FEATURE_STATUS](../../../docs/ai/FEATURE_STATUS.md), [DECISIONS](../../../docs/ai/DECISIONS.md), [HANDOFF](../../../docs/ai/HANDOFF.md).

## Workflow
1. Read the changed source and executed checks; distinguish current results from old reports.
2. Update the smallest relevant document, feature status and current handoff; record a decision only when one was made.
3. Link actual source/tests/screenshots and label scope, missing services and approval state.
4. Keep detailed policy in docs/ai rather than copying it into both roots or each skill.
5. If a canonical skill changed, sync guarded Claude copies and validate documentation/links.

## Relevant files
- [docs/ai/FEATURE_STATUS.md](../../../docs/ai/FEATURE_STATUS.md)
- [docs/ai/HANDOFF.md](../../../docs/ai/HANDOFF.md)

## Constraints
No new app feature or fabricated progress as part of a docs update.

## Verification
Run scripts/ai/Test-AiSystem.ps1; verify cited artifacts exist locally and no secret/personal data is included.

## Deliverables
Accurate maintained documentation and a concise changed-evidence summary.

## Common mistakes
Marking a planned page verified; claiming an image/check/approval that does not exist.

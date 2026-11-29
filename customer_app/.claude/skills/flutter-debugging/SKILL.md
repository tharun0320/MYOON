---
name: flutter-debugging
description: "Diagnose and fix a concrete WearNow Flutter error, layout problem or state/navigation regression without expanding into a redesign."
---
# flutter-debugging

## When to use
Diagnose and fix a concrete WearNow Flutter error, layout problem or state/navigation regression without expanding into a redesign.

## Required context
Read the active root instructions and [shared policy](../../../docs/ai/README.md), then [ARCHITECTURE](../../../docs/ai/ARCHITECTURE.md), [TESTING_STRATEGY](../../../docs/ai/TESTING_STRATEGY.md), [CODE_QUALITY](../../../docs/ai/CODE_QUALITY.md).

## Workflow
1. Record the failing route/action, exact error and baseline working-tree state.
2. Reproduce with the smallest relevant existing test or device journey; inspect provider/repository boundaries.
3. Determine whether the failure is new, pre-existing or a tool/device issue. Do not hide an inherited locked-shell limitation.
4. Make the smallest justified fix and add a regression check when behavior warrants it.
5. Rerun the failed check and relevant regressions; report any remaining failure with its scope.

## Relevant files
- [test/app/bottom_navigation_test.dart](../../../test/app/bottom_navigation_test.dart)
- [test/features/account/account_test.dart](../../../test/features/account/account_test.dart)

## Constraints
Preserve unrelated uncommitted work and current service/access boundaries.

## Verification
Capture before/after evidence. For layout fixes inspect narrow/large-text output; do not lower text scale just to pass.

## Deliverables
A reproducible diagnosis, focused fix, regression evidence and limits.

## Common mistakes
Using pumpAndSettle with endless navigation animations; treating fixture delays in fake time as backend failures.

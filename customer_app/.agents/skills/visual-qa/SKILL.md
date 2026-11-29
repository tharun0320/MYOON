---
name: visual-qa
description: "Compare changed WearNow UI with actual WN_UI source and inspect Pixel screenshots; use for screen review and visual regressions."
---
# visual-qa

## When to use
Compare changed WearNow UI with actual WN_UI source and inspect Pixel screenshots; use for screen review and visual regressions.

## Required context
Read the active root instructions and [shared policy](../../../docs/ai/README.md), then [UI_DESIGN_SYSTEM](../../../docs/ai/UI_DESIGN_SYSTEM.md), [LOCKED_COMPONENTS](../../../docs/ai/LOCKED_COMPONENTS.md), [TESTING_STRATEGY](../../../docs/ai/TESTING_STRATEGY.md).

## Workflow
1. Identify source screen/components, relevant Flutter implementation and the exact visual-review scope.
2. Inspect device availability; exercise the normal user entry path with clearly labeled preview data.
3. Capture top, relevant content, lower/scroll states and appropriate large-text/keyboard cases through existing drivers.
4. Inspect images for spacing, type, colors, icons, safe areas, wrapping, selected tab and truthful missing-data presentation.
5. Document differences and existing limits; stop for owner review before another screen.

## Relevant files
- [docs/screenshots/account/06_normal_app_account.png](../../../docs/screenshots/account/06_normal_app_account.png)
- [integration_test/account_test.dart](../../../integration_test/account_test.dart)

## Constraints
No new design or locked-component changes outside the owner's request.

## Verification
Verify image files exist and visually inspect them; source comparison is manual unless a real golden check exists.

## Deliverables
Screenshot paths, source mapping, visual findings and an explicit approval boundary.

## Common mistakes
Claiming pixel-perfect or approved from passing widget tests; comparing invented mockups instead of actual source.

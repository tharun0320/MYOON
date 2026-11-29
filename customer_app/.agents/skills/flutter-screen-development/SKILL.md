---
name: flutter-screen-development
description: "Build an authorized WearNow Flutter screen using existing feature architecture; use after establishing its source design and dependencies."
---
# flutter-screen-development

## When to use
Build an authorized WearNow Flutter screen using existing feature architecture; use after establishing its source design and dependencies.

## Required context
Read the active root instructions and [shared policy](../../../docs/ai/README.md), then [ARCHITECTURE](../../../docs/ai/ARCHITECTURE.md), [PROJECT_STRUCTURE](../../../docs/ai/PROJECT_STRUCTURE.md), [DEVELOPMENT_WORKFLOW](../../../docs/ai/DEVELOPMENT_WORKFLOW.md), [TESTING_STRATEGY](../../../docs/ai/TESTING_STRATEGY.md).

## Workflow
1. Inspect the feature's repository/models/provider lifecycle and route before creating UI.
2. Confirm prerequisite features exist; define the screen's supported loading/error/empty/data states from supplied data.
3. Reuse shared cards, form behavior, navigation and Money contracts; put domain calculations outside build.
4. Integrate through the current shell or root overlay as appropriate; preserve source-screen state on Back.
5. Update the implementation report/status/handoff after checks and visual review captures.

## Relevant files
- [lib/app/routes.dart](../../../lib/app/routes.dart)
- [lib/shared/widgets/entrance_transition.dart](../../../lib/shared/widgets/entrance_transition.dart)

## Constraints
No backend integration or unrelated redesign; no new feature beyond the owner's scope.

## Verification
Test interactions, missing records, long labels, small viewport, keyboard and large text; run complete suite for screen changes.

## Deliverables
A focused screen implementation, meaningful tests and explicit visual-review stop.

## Common mistakes
Creating unused scaffold layers; adding an extra bottom tab or fixing unrelated screens.

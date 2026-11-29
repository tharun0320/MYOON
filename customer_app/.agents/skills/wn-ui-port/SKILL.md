---
name: wn-ui-port
description: "Port an explicitly requested WearNow screen or component from actual read-only WN_UI to Flutter; use for fidelity work, not speculative redesign."
---
# wn-ui-port

## When to use
Port an explicitly requested WearNow screen or component from actual read-only WN_UI to Flutter; use for fidelity work, not speculative redesign.

## Required context
Read the active root instructions and [shared policy](../../../docs/ai/README.md), then [UI_DESIGN_SYSTEM](../../../docs/ai/UI_DESIGN_SYSTEM.md), [LOCKED_COMPONENTS](../../../docs/ai/LOCKED_COMPONENTS.md), [FEATURE_STATUS](../../../docs/ai/FEATURE_STATUS.md).

## Workflow
1. Locate the real JSX screen and its imported UI/assets/interactions in C:/Users/Tharun/WN_UI; read dependencies, not only filenames.
2. Map source elements onto existing Flutter widgets/models/tokens; record missing standalone designs before composing from supported components.
3. Separate sample source claims from supplied catalog/customer data. Preserve original source provenance without attaching fake details to unrelated records.
4. Implement only the requested screen/component with native responsive/accessibility adaptations; document material differences.
5. Compare normal and large-text Pixel captures to the inspected source and stop for owner review.

## Relevant files
- [lib/core/theme/app_colors.dart](../../../lib/core/theme/app_colors.dart)
- [lib/core/widgets/product_card.dart](../../../lib/core/widgets/product_card.dart)

## Constraints
WN_UI is read-only. Preserve migrated auth in place and locked components.

## Verification
Run formatter, analysis, behavior/navigation tests and the relevant Android journey; inspect captured files.

## Deliverables
Native Flutter change, source/component mapping, necessary adaptations and screenshots for review.

## Common mistakes
Creating a parallel filter/card design; copying source mock VIP, stock, ETA or payment claims into production data.

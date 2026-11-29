---
name: flutter-performance
description: "Investigate a measured WearNow Flutter performance problem while preserving UI/state behavior and current architecture."
---
# flutter-performance

## When to use
Investigate a measured WearNow Flutter performance problem while preserving UI/state behavior and current architecture.

## Required context
Read the active root instructions and [shared policy](../../../docs/ai/README.md), then [ARCHITECTURE](../../../docs/ai/ARCHITECTURE.md), [CODE_QUALITY](../../../docs/ai/CODE_QUALITY.md), [UI_DESIGN_SYSTEM](../../../docs/ai/UI_DESIGN_SYSTEM.md).

## Workflow
1. Reproduce the reported slow action/scroll and distinguish debug cold build/emulator load from app behavior.
2. Inspect rebuild scope, provider selects, image loading, scrolling and animation lifecycle in the affected route.
3. Measure with available Flutter tools; document device/build mode and avoid unsupported benchmark claims.
4. Apply a focused optimization without changing locked layouts, service boundaries or state ownership.
5. Recheck correctness, scroll/state retention, reduced motion and comparable measurements.

## Relevant files
- [lib/core/widgets/home_network_media.dart](../../../lib/core/widgets/home_network_media.dart)
- [lib/app/navigation/home_branch_transition.dart](../../../lib/app/navigation/home_branch_transition.dart)

## Constraints
No UI redesign or speculative performance refactor outside the requested problem.

## Verification
Report before/after measurement conditions plus relevant behavior tests; do not call a debug screenshot a performance benchmark.

## Deliverables
A measured diagnosis/optimization with evidence and tradeoffs.

## Common mistakes
Premature caching/architecture rewrites; attributing cold-emulator skipped frames to an unmeasured app regression.

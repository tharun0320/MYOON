---
name: gorouter-navigation
description: "Integrate or debug WearNow routes, root overlays and preserved tab navigation using the existing GoRouter shell."
---
# gorouter-navigation

## When to use
Integrate or debug WearNow routes, root overlays and preserved tab navigation using the existing GoRouter shell.

## Required context
Read the active root instructions and [shared policy](../../../docs/ai/README.md), then [ARCHITECTURE](../../../docs/ai/ARCHITECTURE.md), [FEATURE_STATUS](../../../docs/ai/FEATURE_STATUS.md), [TESTING_STRATEGY](../../../docs/ai/TESTING_STRATEGY.md).

## Workflow
1. Read routes, customerTabs and navigationPreviewRedirect; identify visible slot versus implemented branch.
2. Choose push/pop for a detail overlay or an existing branch transition for a primary tab.
3. Pass stable encoded IDs; resolve data through shared providers, not copied route payloads.
4. Keep unknown-ID states and debug/release restrictions; OTP remains a modal and live Tracking has no route.
5. Test normal entry, Back, filter/scroll preservation and selected-tab semantics.

## Relevant files
- [lib/app/routes.dart](../../../lib/app/routes.dart)
- [lib/app/navigation/customer_tabs.dart](../../../lib/app/navigation/customer_tabs.dart)
- [lib/app/navigation/navigation_access.dart](../../../lib/app/navigation/navigation_access.dart)

## Constraints
Current slot order is Home/Categories/Stylist AI/Orders/Account; Stylist AI remains unavailable.

## Verification
Run navigation and feature tests including release/profile path guards; inspect Android entry/back when UI changes.

## Deliverables
Minimal route integration and verified back/state behavior without bottom-bar redesign.

## Common mistakes
Assuming visible Orders index 3 equals shell branch 3; adding a sixth tab or /otp page.

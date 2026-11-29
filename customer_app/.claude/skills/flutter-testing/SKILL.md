---
name: flutter-testing
description: "Choose and run meaningful WearNow Flutter unit, widget, provider, navigation or Android checks and report their actual scope."
---
# flutter-testing

## When to use
Choose and run meaningful WearNow Flutter unit, widget, provider, navigation or Android checks and report their actual scope.

## Required context
Read the active root instructions and [shared policy](../../../docs/ai/README.md), then [TESTING_STRATEGY](../../../docs/ai/TESTING_STRATEGY.md), [FEATURE_STATUS](../../../docs/ai/FEATURE_STATUS.md).

## Workflow
1. Identify the behavior changed and the relevant existing suite/driver pair.
2. Establish the applicable baseline; keep previous reported results distinct from a new run.
3. Override existing repository providers to test loading/error/missing data and business boundaries; avoid duplicate state in tests.
4. Run formatting/analysis and focused tests, then the complete suite when screen/business-state scope requires it.
5. For Android inspect adb devices, use the existing screenshot driver pattern and report unavailable tooling honestly.

## Relevant files
- [integration_test/account_test.dart](../../../integration_test/account_test.dart)
- [test_driver/account_driver.dart](../../../test_driver/account_driver.dart)

## Constraints
Do not change business rules or weaken tests merely to obtain green output.

## Verification
Check exit codes and test summaries; inspect screenshots if claimed; record commands and logs.

## Deliverables
A concise verification matrix with passed, failed, not run and known baseline limitations.

## Common mistakes
Counting widget tests as Android verification; replacing assertions with implementation-matching text checks.

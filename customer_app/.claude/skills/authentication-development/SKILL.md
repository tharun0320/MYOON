---
name: authentication-development
description: "Maintain authorized WearNow authentication UI/contracts while preserving the existing migrated Flutter layout and disconnected preview behavior."
---
# authentication-development

## When to use
Maintain authorized WearNow authentication UI/contracts while preserving the existing migrated Flutter layout and disconnected preview behavior.

## Required context
Read the active root instructions and [shared policy](../../../docs/ai/README.md), then [SECURITY_RULES](../../../docs/ai/SECURITY_RULES.md), [ARCHITECTURE](../../../docs/ai/ARCHITECTURE.md), [FEATURE_STATUS](../../../docs/ai/FEATURE_STATUS.md).

## Workflow
1. Read existing AuthRepository/AuthController/AuthState and the relevant migrated screen/validators.
2. Preserve original layout, animations, centralized config and six-cell OTP modal; do not recopy old-project code or substitute WN_UI auth.
3. Keep UnsupportedError/preview notices honest: no sessions, SMS/email, OTP challenges or password-update success.
4. Reuse existing contract and guard behavior; Account reads the repository rather than owning a session.
5. Document necessary changes and verify auth flows and release shopping restrictions.

## Relevant files
- [lib/features/auth/domain/repositories/auth_repository.dart](../../../lib/features/auth/domain/repositories/auth_repository.dart)
- [lib/features/auth/presentation/providers/auth_provider.dart](../../../lib/features/auth/presentation/providers/auth_provider.dart)
- [docs/AUTH_SCREEN_MIGRATION_REPORT.md](../../../docs/AUTH_SCREEN_MIGRATION_REPORT.md)

## Constraints
No live auth integration, credentials or old-project access as a new design/code source in this stage.

## Verification
Run auth migration/validator/widget tests and routing guards; verify no fake success or real user data.

## Deliverables
Minimal authorized auth maintenance with unchanged preview boundaries and migration notes.

## Common mistakes
Treating debug Home as signed-in; showing success after disconnected reset; implementing another OTP page.

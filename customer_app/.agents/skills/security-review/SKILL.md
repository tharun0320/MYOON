---
name: security-review
description: "Perform a requested WearNow security review of preview boundaries, data ownership and secret handling; avoid unsolicited service changes."
---
# security-review

## When to use
Perform a requested WearNow security review of preview boundaries, data ownership and secret handling; avoid unsolicited service changes.

## Required context
Read the active root instructions and [shared policy](../../../docs/ai/README.md), then [SECURITY_RULES](../../../docs/ai/SECURITY_RULES.md), [BUSINESS_RULES](../../../docs/ai/BUSINESS_RULES.md), [BACKEND_INTEGRATION_PLAN](../../../docs/ai/BACKEND_INTEGRATION_PLAN.md).

## Workflow
1. Define the requested review surface and inspect relevant code/config presence without dumping secret values.
2. Trace debug/release navigation, auth/service adapters, identity/store scope and URI handling.
3. Check for false payment/auth/order claims, unsafe logging, credentials in client code and untrusted execution paths.
4. Distinguish exploitable current findings from future server requirements; give file/line evidence and impact.
5. Propose scoped remediation; edit only when requested or within an authorized fix task.

## Relevant files
- [lib/app/navigation/navigation_access.dart](../../../lib/app/navigation/navigation_access.dart)
- [lib/features/auth/data/repositories/preview_auth_repository.dart](../../../lib/features/auth/data/repositories/preview_auth_repository.dart)

## Constraints
No .env edits, credential creation, outbound messages or unauthorized integration.

## Verification
Use targeted static/tests checks with sanitized evidence; report untested backend controls as future requirements.

## Deliverables
Prioritized findings, tested scope and practical remediation without exposed secrets.

## Common mistakes
Copying env values into reports; claiming client UI guards secure a future backend.

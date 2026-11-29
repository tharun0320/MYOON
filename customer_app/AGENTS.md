# WearNow — Codex project instructions

## Start here
This is the frontend-first Flutter customer app for WearNow, initially targeting Chennai.
Before substantive work, read [shared rules](docs/ai/README.md), [feature status](docs/ai/FEATURE_STATUS.md) and [current handoff](docs/ai/HANDOFF.md). Read the task-relevant architecture, business, design, security and testing references linked there.

## Boundaries
- Modify only customer_app. WN_UI is read-only and is the design source for new shopping screens. Do not use WearNow-Development as a new code/design source.
- Preserve the existing migrated Flutter authentication UI, validators and six-cell OTP modal. Auth remains disconnected; debug Home access is not a session.
- No new backend, payment, authentication, order submission, reservation, notification or live tracking integration in the current stage.
- Preserve the owner's [locked components](docs/ai/LOCKED_COMPONENTS.md) and unrelated screens. No invented business/customer data. Stylist AI remains the last planned major frontend feature.

## Implementation and verification
Inspect Git status, actual code, contracts and tests before editing; preserve uncommitted work and make a recoverable checkpoint before replacements/substantial changes.
Reuse existing Riverpod state, models/repositories and GoRouter paths. New code belongs in the relevant feature; shared foundations are in core. There is no separate wishlist/cart/orders/session system to create.
Use integer Money, store-scoped checkout and immutable historical order prices. See [business rules](docs/ai/BUSINESS_RULES.md).
Follow [workflow](docs/ai/DEVELOPMENT_WORKFLOW.md), [quality](docs/ai/CODE_QUALITY.md) and [testing](docs/ai/TESTING_STRATEGY.md). Run formatting, flutter analyze, relevant tests and Android checks for app changes; validate docs/skills with scripts/ai/Test-AiSystem.ps1.
Record executed checks honestly. Stop after screen verification for owner visual review; do not start another screen.

## Codex and Claude continuity
Project skills are in .agents/skills; invoke with the skill selector or $skill-name when supported, or explicitly read its SKILL.md. Load only relevant skills. [Skill guide](docs/ai/SKILLS.md).
Only one agent edits a task's files at a time. Read [working with both](docs/ai/WORKING_WITH_BOTH.md); update HANDOFF.md and status for substantive work. Do not infer permission to message other tasks, push, publish or deploy from a skill.
Keep secrets and real personal data out of code, docs, screenshots and logs; do not change environment files without explicit task authorization.

The original AGENTS.md is preserved verbatim in [history](docs/ai/history/AGENTS.pre-ai-system.2026-10-27.md). Historical placeholder/tab rules were superseded by later owner requests; [decisions](docs/ai/DECISIONS.md) records the reconciliation. Do not apply the archived file as current instructions.

## Current owner-authorized authentication exception
The 28 October 2026 owner request authorizes the NEW Supabase Auth foundation.
Earlier disconnected-auth rules apply to unconfigured preview mode; new-dev
SDK/session wiring is allowed. Remote creation/schema changes still require
approval. No old projects/credentials or shopping-backend integration. See
[auth foundation](docs/SUPABASE_AUTH_FOUNDATION.md).

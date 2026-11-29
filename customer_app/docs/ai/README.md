# WearNow shared agent rules
Codex and Claude use this same policy. Last source audit: 27 October 2026 (Asia/Calcutta).
Read this page, [FEATURE_STATUS](FEATURE_STATUS.md) and [HANDOFF](HANDOFF.md) at the start of substantive work. Read only the task-relevant detailed documents below.

## Working agreement
- Investigate only task-relevant files using targeted searches and bounded reads. Reuse unchanged context within a session; load detailed docs/skills on demand. Use concise plans and reports, no automatic parallel agents and no unnecessary subagents. Keep full failure evidence available without flooding terminal output. Required quality/security/testing gates still apply. Use the [lightweight handoff](../AI_HANDOFF.md) for substantive transitions, linking detailed milestone evidence rather than duplicating it.
- Work in `C:/Users/Tharun/MYOON/customer_app` (primary since 12 November 2026). The former `C:/Users/Tharun/customer_app` is a frozen recovery copy: never edit it. WN_UI is read-only. Do not use WearNow-Development as a new code/design source.
- Inspect actual code, relevant tests and Git status before editing. Never discard someone else's changes. Make a recoverable checkpoint before replacements or substantial changes.
- Implement only the owner's requested scope. Reuse existing models, repositories, Riverpod providers and routes; no duplicate catalog, wishlist, cart, orders or auth state.
- Frontend preview only: no backend connections, real authentication, payments, order submissions, reservations, notification delivery or live rider/GPS tracking.
- Never fabricate identity/contact details, inventory, quotes, payments, ETA, membership or historical events. Label development fixtures explicitly and isolate them.
- WN_UI is the source for new shopping screens. Preserve the migrated Flutter authentication UI in place. Do not recopy old projects.
- Preserve [locked components](LOCKED_COMPONENTS.md) and unrelated completed screens. Stylist AI is the final planned major frontend feature.
- One agent owns a file-editing task at a time. Read-only review is safe against a stable snapshot; agree on disjoint file ownership before any concurrent edits.
- Run appropriate formatting, analysis, tests and Android checks for application changes. For documentation-only work, run documentation validation and record any app checks separately.
- Never invent a passing check or owner approval. Distinguish source inspection, executed tests, previous agent reports and owner review.
- Update status and handoff for substantive work. After screen work, capture screenshots and stop for visual approval before another screen.
- Do not create/push remote repositories or publish/deploy without explicit owner authorization. Do not expose secrets or change environment files.

## Read by task
| Topic | Reference |
|---|---|
| Identity, scope | [Overview](PROJECT_OVERVIEW.md), [business rules](BUSINESS_RULES.md) |
| Code and state | [Architecture](ARCHITECTURE.md), [stack](TECH_STACK.md), [structure](PROJECT_STRUCTURE.md) |
| Design | [UI system](UI_DESIGN_SYSTEM.md), [locked components](LOCKED_COMPONENTS.md) |
| Implementation | [Workflow](DEVELOPMENT_WORKFLOW.md), [quality](CODE_QUALITY.md), [testing](TESTING_STRATEGY.md) |
| Security and future services | [Security](SECURITY_RULES.md), [backend plan](BACKEND_INTEGRATION_PLAN.md) |
| Decisions and continuity | [Decisions](DECISIONS.md), [handoff](HANDOFF.md), [status](FEATURE_STATUS.md) |
| Tools | [Codex guide](CODEX_GUIDE.md), [Claude guide](CLAUDE_GUIDE.md), [both agents](WORKING_WITH_BOTH.md), [skills](SKILLS.md) |
| Setup audit | [Validation and complete file tree](SYSTEM_VALIDATION.md) |

The [preserved original instructions](history/AGENTS.pre-ai-system.2026-10-27.md) are historical evidence, not a second active policy. See [decisions](DECISIONS.md) for conflict reconciliation. Explicit current owner instructions take precedence over these project defaults; platform/tool permission rules still apply.

## Owner decision — 28 October 2026
The new Supabase Auth foundation is authorized locally. Its SDK is configuration
gated; the prior preview adapter is used when unconfigured. Remote creation and
schema changes require approval; all other shopping backends remain disconnected.
See [report](../SUPABASE_AUTH_FOUNDATION.md) and [decision](DECISIONS.md).

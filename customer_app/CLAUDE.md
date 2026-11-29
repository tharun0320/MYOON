# WearNow — Claude Code project instructions

@docs/ai/README.md

WearNow is a frontend-first Flutter/Riverpod/GoRouter customer app targeting Chennai.
Preserve completed screens and architecture. WN_UI is read-only; use it for upcoming
native Flutter UI. Keep migrated authentication intact. Stylist AI remains last.

## Scope and context budget
- Investigate only the current task's files. Start with targeted rg searches and bounded reads.
- Reuse unchanged facts already read in this session; reread when edits or evidence require it.
- Load only applicable skills and linked detail documents, not the whole skill catalog.
- Use one short plan when needed. No automatic parallel agents or unnecessary subagents.
- Keep terminal output bounded; retain full logs and expose failures and meaningful context.
- Do not reduce required tests, security checks or source inspection to save tokens.
- Make no backend/database changes without explicit approval; never expose credentials.

## Validation and reporting
Use the shared testing rules for the affected scope. Report changes, checks actually
run, failures/not-run checks and the next action concisely. Update the lightweight
[handoff](docs/AI_HANDOFF.md) only for substantive work. Detailed milestone evidence
stays in docs/ai/HANDOFF.md; link it rather than maintaining two progress narratives.
See [Claude usage](docs/ai/CLAUDE_USAGE.md) for model/effort and session guidance.

Read [feature status](docs/ai/FEATURE_STATUS.md) and [current handoff](docs/ai/HANDOFF.md), then only the task-relevant shared references. The shared rules are the same policy used by Codex; do not create a second architecture or session/state system.

Use project skills in .claude/skills, invoked as /skill-name or selected by matching descriptions. These are generated copies: edit the canonical .agents/skills files, run scripts/ai/Sync-Skills.ps1 and scripts/ai/Test-AiSystem.ps1. No Claude-specific tool permissions, hooks or backend settings are installed.

Follow [development workflow](docs/ai/DEVELOPMENT_WORKFLOW.md) and [working with both agents](docs/ai/WORKING_WITH_BOTH.md). Inspect actual code and Git status; preserve the existing working tree. One edit owner per task/files. Update the handoff and report executed checks, limits and visual-review needs before yielding.

The former AGENTS.md is an archived historical record, not competing active guidance. See [decisions](docs/ai/DECISIONS.md). No new app features or service integrations are authorized by this infrastructure setup.

Current auth exception: owner authorized a NEW Supabase Auth foundation on
28 October 2026. Preserve the approved UI; do not use legacy projects/credentials.
Remote resource creation/schema changes require approval. Shopping backends remain
out of scope. See [foundation](docs/SUPABASE_AUTH_FOUNDATION.md).

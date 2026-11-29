# Claude Pro: focused development sessions

Claude was not found on PATH during this audit, so installed-version command
availability and subscription model access could not be tested. No tools,
settings, permissions or dependencies were installed or changed. In your actual
Claude terminal run `claude --version`, then `/help` or the `/` menu; availability
can vary by version, plan and environment.

| Command | Use |
|---|---|
| /usage | Inspect current usage/limits; it does not reset allowance. |
| /context | Inspect what occupies the context window before trimming inputs. |
| /compact | Summarize a long conversation while continuing the same task; ask it to retain constraints, relevant files, tests and pending approval. |
| /clear | Start fresh for a different task after recording a substantive handoff; does not delete project files. |
| /model | Inspect/select a model actually available to your account. |
| /effort | Inspect/adjust supported reasoning effort; options depend on the model/version. |
| /mcp | Inspect/manage MCP connections; enable only needed tools, without changing project security or adding services incidentally. |

## Model and effort recommendations
Start with **Sonnet** for ordinary focused Flutter screens, tests, small fixes
and documentation. Use a supported medium/default effort for normal engineering;
low effort is reasonable for mechanical documentation changes. Use **Opus** and
high effort for difficult cross-feature reasoning, architecture decisions or
persistent correctness/security failures. Return to Sonnet after that problem is
resolved. These are workflow recommendations, not guaranteed Pro availability,
usage savings or fixed quotas; inspect /model and /usage. Do not force a model
or effort setting through shared repository configuration.

## Keep context useful
- Give one task, relevant route/files, acceptance criteria and scope exclusions.
- Search with rg in the relevant feature before opening files; avoid repository-wide dumps.
- Reuse the existing 20 project skills. Relevant ones are flutter-screen-development,
  flutter-testing, flutter-debugging, wn-ui-port, wearnow-code-review and
  backend-integration-planning. Backend work remains planning-only until approved.
- Load a skill body only when needed. Do not preload all docs or repeat unchanged
  files. Shared policy is imported once by CLAUDE.md.
- Capture complete logs to files, show summaries plus meaningful error context;
  never suppress a failure to make output short.
- Avoid automatic parallel agents and repeated planning. One editor owns a task.
- Use /compact for the same long task; use /clear or a fresh session for a new,
  unrelated task. Neither restores subscription usage. Read the brief handoff
  and relevant evidence after restarting, not an entire conversation transcript.
- Required analysis, regression tests, security checks and screenshot review
  remain required regardless of usage pressure.

Official references checked for this guide:
[commands](https://code.claude.com/docs/en/commands) and
[model/effort configuration](https://code.claude.com/docs/en/model-config).
These describe current documented behavior, not a verified local installation.

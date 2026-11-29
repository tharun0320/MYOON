# Using Claude Code
For commands, model/effort choices and context budgeting, read the
[concise usage guide](CLAUDE_USAGE.md). Use the [brief handoff](../AI_HANDOFF.md)
as a resume pointer to detailed milestone evidence.
The claude executable was not found on PATH during setup. Installation, sign-in and live Claude discovery were not performed. Use an existing configured installation; this task installs no packages.

1. Open a PowerShell terminal:
```powershell
Set-Location C:/Users/Tharun/MYOON/customer_app
claude
```
If the command is unavailable, finish your chosen official Claude Code setup separately; do not install unrelated skill packs.
2. Start a fresh project session. CLAUDE.md imports the shared README; ask Claude to read FEATURE_STATUS, HANDOFF and task-relevant docs.
3. Type /wearnow-project-context, or inspect the / menu for the project skill. Ask which file was loaded. Claude reads project skills from .claude/skills. Names can conflict with personal/enterprise skills; check the selected file rather than assuming.
4. Use /memory to inspect loaded project instruction files where supported by your installed version.
5. Make one focused request. Preserve local work, rerun applicable checks, update HANDOFF and stop at visual approval boundaries.

## Copy-paste prompts
Screen: “Use /wn-ui-port and /flutter-screen-development. Inspect the actual WN_UI implementation of [screen]. Implement only the authorized landing screen using existing Flutter contracts. Preserve locked components, run checks and capture Pixel screenshots for review.”

Review Codex: “Use /wearnow-code-review. Read docs/ai/HANDOFF.md, inspect Codex's task delta and relevant untracked files against its checkpoint. Review read-only for correctness, UI scope, state reuse and truthful frontend behavior. Independently verify appropriate checks. Do not fix anything yet.”

Handoff to Codex: “Use /agent-handoff. Record the current task, changed files, tests actually run, failures, limitations and approval needs in docs/ai/HANDOFF.md. Preserve uncommitted changes and release edit ownership. Do not start another screen.”

## Manual validation
Confirm the / menu includes the 20 project skills, invoke /wearnow-project-context and verify the project path and shared rules. Ask it to report that authentication is unavailable and live Tracking is planned. This checks discovery; it does not prove every skill's behavior. Test each skill with a small appropriate task as needed.

[Official skills](https://code.claude.com/docs/en/skills) and [project memory](https://code.claude.com/docs/en/memory) conventions were inspected on 27 October 2026. Only common name/description frontmatter is used. No permission, hook, model or MCP configuration is added.

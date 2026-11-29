# Development workflow
1. Read root instructions, shared [README](README.md), [status](FEATURE_STATUS.md), [handoff](HANDOFF.md); load only relevant skills/docs.
2. Restate the owner's task, locked scope and approval boundary. Resolve material missing information from code first.
3. Inspect relevant source, repository/provider contracts, WN_UI components and existing tests.
4. Check Git status and current feature evidence; identify dependencies rather than assuming prior plans shipped.
5. Identify affected state/routes/business rules; agree one edit owner. Preserve a recoverable checkpoint before replacements/substantial edits.
6. Give a concise plan and progress updates. Routine reversible choices do not need repeated approval.
7. Make focused changes. Reuse state/models/UI; do not fix unrelated architecture or expand into another screen.
8. Format and analyze application changes; validate documentation/skills changes with the project helper.
9. Run relevant existing/new behavior tests. Full flutter test is the standard completion gate for screen/business-state changes.
10. Verify Android where relevant and available; record exact device/commands. If unavailable, report it and complete independent checks.
11. Compare changed UI with actual WN_UI; capture existing-file screenshots, including state/large-text cases.
12. Update task report, feature status, decisions when needed, and current handoff.
13. Report exact changes, executed checks, limits and artifacts.
14. Stop at the requested visual/release approval boundary. A screen task does not authorize the next screen.
15. Release edit ownership before another agent continues.

## Git and coordination
No hard reset, cleaning or overwrite of unrelated work. Existing uncommitted files may contain another agent's completed features. Review the task delta against the checkpoint, not only HEAD. Local branch names use codex/ by default for Codex work when a branch is needed; do not rename existing branches or create/push remote repositories without authorization. A separate worktree may isolate edits but does not contain uncommitted changes automatically.

See [working with both](WORKING_WITH_BOTH.md) for sequential handoffs and [testing](TESTING_STRATEGY.md) for commands.

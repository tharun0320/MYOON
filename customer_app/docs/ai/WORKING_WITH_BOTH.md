# Working with Codex and Claude
Use one active editor for a focused task. Shared docs transfer project knowledge; they do not share a live conversation, runtime provider state or authenticated session.

## Starting or switching
1. Open the actual customer_app checkout and read root instructions, [status](FEATURE_STATUS.md), [handoff](HANDOFF.md).
2. Run git status --short; compare with the outgoing handoff/checkpoint. Existing work may be uncommitted.
3. Identify who owns the task and which files they may edit. If another agent is still editing those files, wait or agree on disjoint ownership. Do not run simultaneous Flutter device journeys.
4. Ask the receiving agent to inspect the listed changes before editing. Reviews are read-only unless fixes are requested.
5. Independently rerun appropriate checks and label previous reports separately.
6. After substantive work, update the handoff/status, list pending review, and release edit ownership. No handoff authorizes another screen.

## Keeping the system current
- Edit shared policy once in docs/ai; keep AGENTS.md and CLAUDE.md as entry points.
- Edit skill bodies only under .agents/skills. Run Sync-Skills.ps1, then Test-AiSystem.ps1. The sync refuses to overwrite a modified Claude mirror.
- Adding/removing/renaming a skill also requires the manifest, skill index and validation tree update. The script deliberately never deletes stale skills automatically.
- Do not install user-wide copies of these project skills; duplicate names can cause selection conflicts.
- Skill selection and instructions guide agents; they are not enforced filesystem locks, service access controls or guarantees of identical decisions.

## Useful prompts
“Read docs/ai/HANDOFF.md and inspect the current diff before continuing. Preserve all pre-existing uncommitted work. Own only the files needed for this task.”

“Review the current handoff and source read-only. Distinguish findings you independently verified from previous agent claims. Do not implement fixes yet.”

For usage/discovery see [Codex](CODEX_GUIDE.md), [Claude](CLAUDE_GUIDE.md) and the [skills index](SKILLS.md).

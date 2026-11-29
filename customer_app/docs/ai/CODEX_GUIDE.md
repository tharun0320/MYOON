# Using Codex
1. Open/add `C:/Users/Tharun/MYOON/customer_app` as the project in Codex; start a fresh chat there. Do not use the frozen former `C:/Users/Tharun/customer_app` copy. For the installed CLI:
```powershell
Set-Location C:/Users/Tharun/MYOON/customer_app
codex
```
2. Ask it to identify the active project instructions. Codex discovers root AGENTS.md when starting a project session, then relevant descendant instruction files. AGENTS.md directs it to shared docs.
3. In CLI/IDE, use /skills or mention $wearnow-project-context; in desktop use the skill selector exposed by that build. If unavailable, ask it to read .agents/skills/wearnow-project-context/SKILL.md explicitly.
4. Read HANDOFF and FEATURE_STATUS before substantial work. Select only relevant skills.
5. Give one feature/fix/review request and the allowed scope. Ask for source inspection and evidence, not an imagined completion report.
6. For a changed screen, review Pixel screenshots before authorizing another screen.

## Copy-paste prompts
Screen: “Use $wn-ui-port and $flutter-screen-development. Inspect the actual WN_UI screen and customer_app first. Implement only [named screen] using existing models/providers/routes. Preserve locked components, keep services disconnected, run checks, capture Pixel 8 screenshots and stop for visual review.”

Bug: “Use $flutter-debugging. Reproduce [symptom] in [route]. Check existing tests and shared provider state, make a focused fix and report regression checks. Do not redesign the screen.”

Review: “Use $wearnow-code-review. Review the current task delta against the checkpoint listed in HANDOFF, including untracked source. Report concrete findings with file/line evidence. Remain read-only.”

Switch from Claude: “Use $agent-handoff. Read CLAUDE.md, docs/ai/README.md and docs/ai/HANDOFF.md. Inspect Claude's listed files and current Git status. Verify its reported checks independently where relevant, then continue only [task].”

## Discovery check
Start a new project session, open the skill list and explicitly invoke wearnow-project-context. Ask which SKILL.md path was loaded and whether WN_UI is writable. Expected: project .agents/skills path and read-only WN_UI. The current long-lived chat cannot prove a fresh runtime reload.

Conventions verified against [official Codex skills](https://learn.chatgpt.com/docs/build-skills) and [AGENTS guidance](https://learn.chatgpt.com/docs/agent-configuration/agents-md) on 27 October 2026. No global Codex settings were changed.

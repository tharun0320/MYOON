# Project skills
There are **20 logical skills**, each present in both agents' project discovery directories. The canonical version is .agents/skills; Claude copies are generated. The only frontmatter fields are common-standard name and description. There are no permission/model/MCP overrides or automatic dispatch hooks.

| # | Skill | Purpose |
|---|---|---|
| 1 | [wearnow-project-context](../../.agents/skills/wearnow-project-context/SKILL.md) | Load WearNow project context when starting substantive work or switching agents; use before assuming feature status. |
| 2 | [wn-ui-port](../../.agents/skills/wn-ui-port/SKILL.md) | Port an explicitly requested WearNow screen or component from actual read-only WN_UI to Flutter; use for fidelity work, not speculative redesign. |
| 3 | [flutter-screen-development](../../.agents/skills/flutter-screen-development/SKILL.md) | Build an authorized WearNow Flutter screen using existing feature architecture; use after establishing its source design and dependencies. |
| 4 | [flutter-debugging](../../.agents/skills/flutter-debugging/SKILL.md) | Diagnose and fix a concrete WearNow Flutter error, layout problem or state/navigation regression without expanding into a redesign. |
| 5 | [flutter-testing](../../.agents/skills/flutter-testing/SKILL.md) | Choose and run meaningful WearNow Flutter unit, widget, provider, navigation or Android checks and report their actual scope. |
| 6 | [visual-qa](../../.agents/skills/visual-qa/SKILL.md) | Compare changed WearNow UI with actual WN_UI source and inspect Pixel screenshots; use for screen review and visual regressions. |
| 7 | [riverpod-state-management](../../.agents/skills/riverpod-state-management/SKILL.md) | Change or debug WearNow Riverpod state/provider lifecycles while preserving the single existing source of truth. |
| 8 | [gorouter-navigation](../../.agents/skills/gorouter-navigation/SKILL.md) | Integrate or debug WearNow routes, root overlays and preserved tab navigation using the existing GoRouter shell. |
| 9 | [ecommerce-business-rules](../../.agents/skills/ecommerce-business-rules/SKILL.md) | Review or implement WearNow commerce behavior involving boutique scope, variants, Money, eligibility or historical snapshots. |
| 10 | [cart-checkout-development](../../.agents/skills/cart-checkout-development/SKILL.md) | Work on authorized WearNow cart/checkout behavior using store-scoped saved carts and typed quote/draft contracts. |
| 11 | [orders-tracking-development](../../.agents/skills/orders-tracking-development/SKILL.md) | Work on authorized WearNow order history/details or planning for tracking; distinguish existing sample timelines from unimplemented live Tracking. |
| 12 | [authentication-development](../../.agents/skills/authentication-development/SKILL.md) | Maintain authorized WearNow authentication UI/contracts while preserving the existing migrated Flutter layout and disconnected preview behavior. |
| 13 | [backend-integration-planning](../../.agents/skills/backend-integration-planning/SKILL.md) | Plan a future WearNow backend adapter or API contract without installing packages or connecting services. |
| 14 | [security-review](../../.agents/skills/security-review/SKILL.md) | Perform a requested WearNow security review of preview boundaries, data ownership and secret handling; avoid unsolicited service changes. |
| 15 | [flutter-performance](../../.agents/skills/flutter-performance/SKILL.md) | Investigate a measured WearNow Flutter performance problem while preserving UI/state behavior and current architecture. |
| 16 | [wearnow-code-review](../../.agents/skills/wearnow-code-review/SKILL.md) | Review a WearNow task delta read-only for correctness, business rules, state reuse, scope and test evidence; use for Codex or Claude handoff review. |
| 17 | [refactoring](../../.agents/skills/refactoring/SKILL.md) | Carry out an explicitly scoped WearNow refactor while preserving behavior, public contracts and approved visuals. |
| 18 | [architecture-review](../../.agents/skills/architecture-review/SKILL.md) | Assess WearNow architecture or a proposed change against actual code, shared state and frontend boundaries without inventing completion. |
| 19 | [documentation-update](../../.agents/skills/documentation-update/SKILL.md) | Update WearNow shared docs, source-backed feature status or implementation reports after substantive work without duplicating policy. |
| 20 | [agent-handoff](../../.agents/skills/agent-handoff/SKILL.md) | Prepare or consume a WearNow Codex–Claude handoff for substantive work, preserving uncommitted files and explicit task ownership. |

The requested logical code-review skill is named **wearnow-code-review** to avoid shadowing Claude's bundled command. No pre-existing project-local skills were found to merge. Other requested names are retained without numerical prefixes, so names match their directories.

## Maintenance (PowerShell at repository root)
```powershell
./scripts/ai/Sync-Skills.ps1
./scripts/ai/Sync-Skills.ps1 -Check
./scripts/ai/Test-AiSystem.ps1
./scripts/ai/Test-AiTools.ps1
```

Edit canonical files first. Synchronization checks every target before writing, allows a changed canonical source to replace its previously generated unedited mirror, and rejects independent mirror edits or stale/extra files. Review any conflict, move useful changes into canonical source and reconcile the mirror explicitly. It never deletes files. The generated .sync-manifest.json tracks last-copy hashes; do not hand-edit it to bypass a conflict.

Sync copies supporting files inside skills too, rejects symlink/junction targets and keeps all write targets inside customer_app. Test-AiTools checks safety in a new ignored artifacts workspace, retaining fixtures for inspection. The offline validator deliberately accepts a strict valid YAML subset (plain name plus JSON-quoted description); it is not a general YAML parser. If adding metadata, update/test the format contract rather than silently bypassing validation.

Project links are relative to each skill file and resolve at the same depth in both directory trees. Avoid user-wide duplicates. Static validation does not prove runtime discovery or behavioral correctness in both agents. Codex listed all 20 project skills in the active session on 28 October; Claude loading remains unverified. Use the [Codex guide](CODEX_GUIDE.md) and [Claude guide](CLAUDE_GUIDE.md) manual discovery checks.

Helpers were executed under PowerShell 7.6.5 on Windows. Windows PowerShell 5.1 parsed all four scripts, but local execution policy blocked running them. Use the already configured PowerShell 7 development terminal; this setup does not change or bypass execution policies. The optional bundled Python validator could not run without PyYAML; the project helper needs no YAML package and validates the exact valid common subset used here.

Conventions: [official Codex skills](https://learn.chatgpt.com/docs/build-skills), [official Claude skills](https://code.claude.com/docs/en/skills). Checked 27 October 2026; no third-party skill pack installed.

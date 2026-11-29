# Decisions and instruction reconciliation
Date: 27 October 2026. These decisions describe this owner's requested AI-system consolidation and inspected code, not an app rewrite.

| Topic | Resolution |
|---|---|
| Original instructions | Preserve byte-for-byte in [history](history/AGENTS.pre-ai-system.2026-10-27.md) and ignored local checkpoint. Compact the root; discard no project-specific history. |
| Fresh-start placeholder phase | Historical. Later explicit owner screen requests and current routes supersede its single-placeholder restriction. Do not remove implemented screens. |
| Auth migration exception | Preserve existing migrated Flutter auth layout/validators and six-cell OTP modal. Do not recopy WearNow-Development or replace auth with WN_UI. Both old projects remain read-only. |
| Phone/OTP redesign (28 Oct 2026) | Owner replaced the six-cell OTP modal with a full-screen verification step (`otp_verification_screen.dart`) and restyled Phone Login (custom keypad) from a supplied reference. Same AuthController, AuthOtpPreview trigger, validators and preview-only behaviour; six cells over one controller. Supersedes the modal part of the auth migration exception. |
| New shopping UI | WN_UI remains the source, including actual component inspection; do not copy example claims into unrelated production records. |
| Old tab list | Historical Search/Cart tabs are superseded by actual Home/Categories/Stylist AI/Orders/Account slots. Cart/Search are overlay routes. |
| Routing terminology | Actual implementation is StatefulShellRoute; no standalone OTP or live Tracking route. Preserve debug-only access guard. |
| Proposed theme/module names | No AppSpacing/AppTypography or singular product/store feature folders exist; document real files. |
| Shared agent policy | Both roots reference docs/ai; detailed rules maintained once. CLAUDE.md imports the small shared README; Codex is instructed to read it. |
| Skill source | Canonical .agents/skills; generated identical .claude/skills copies through guarded PowerShell sync. No symlinks or settings permission changes. |
| Review name | Use wearnow-code-review to avoid shadowing Claude's documented bundled /code-review. Other requested logical names retained. |
| Collaboration | One edit owner; no background agent messaging or concurrent writes implied by the handoff system. |
| Status | Automated/frontend completion is separate from production integration and owner visual approval. Do not infer approval from silence or the next request. |
| Backend | Existing candidates remain unselected; document contract requirements without integration. |

Unresolved: production data/stack selection, durable local/account persistence, higher-scale bottom-navigation layout, recent visual approvals and complete inherited-asset publishing rights. Record future decisions with date, owner/source, scope and consequences; do not retroactively label proposals approved.

## 28 October 2026 — new Supabase architecture
Owner selected Flutter + a NEW Supabase Auth/PostgreSQL development project,
Storage later and server-side business logic only when needed. No old Firebase,
Prisma, backend or compatibility project migration. Local auth foundation is
explicitly authorized; remote resource creation and schema application require
approval. Other shopping integrations remain disconnected. See
[foundation report](../SUPABASE_AUTH_FOUNDATION.md).

## 3 November 2026 — Myoon customer brand
Owner renamed the customer-facing brand to **Myoon** and fixed the palette
#C8553D / #F8DDD0 / #F4EDE4 / #3E2C23 / #FFF9F4. Supersedes the 28 October
neutral AppConfig.appName decision (default is now "Myoon") and the purple/orange
token values. Scope: visual theme and user-visible strings only; layouts,
locked-component structure, auth and state unchanged. Package, applicationId,
bundle id, deep-link scheme, dart-define names, Supabase/Google projects and
agent/project docs keep "WearNow" until a separately approved identifier
migration. See [rebrand report](../MYOON_REBRAND.md).

## 5 November 2026 — Myoon final palette
Client finalized and approved the Myoon palette: Blueberry Purple #433B88
(primary), Turquoise Blue #00A8A8 (secondary), Chocolate Brown #462A20 (text),
Icy Glaze #E9EDF8 (background), Pearl White #F8F8FC (surface), Slate Gray
#788397, Silver #DDE3EF (borders), Soft Lavender #B7B9E6. Supersedes the
3 November Terracotta & Cream values. The former peach "secondary" tint role is
now the lavender tint family; `secondary` means turquoise. Turquoise and Slate
Gray fail AA for small text, so text uses derived tokens (`secondaryDark`,
`textBody`, `textMuted`) while the swatches stay exact. Status colours (open,
closed, success, warning, error, rating) are unchanged. Colour-only change: no
layout, component structure, auth, backend or navigation changes. See
[palette report](../MYOON_PALETTE_PURPLE.md).

## 12 November 2026 — Customer App relocated into the MYOON workspace
Owner approved `C:/Users/Tharun/MYOON/customer_app` as the primary development
location (Stage 0B, chat). The app was copied, not moved: every file
(13,023, excluding the rebuildable `build/`, `.dart_tool/` and
`android/.gradle/` caches) matched by SHA-256, with identical Git branch, HEAD
`a9e6e31`, refs, remotes and working tree. From the new path, analyze was clean,
1,345/1,345 tests passed and debug and release APKs were built. The former
`C:/Users/Tharun/customer_app` is a frozen recovery copy: do not edit it, and do
not let both copies receive changes. Retiring it needs separate owner approval.
Before retiring it, repair or prune the two Codex worktrees
(`.codex/worktrees/addresses-readiness-b` and `checkout-readiness-a`), because
they are linked to the old copy's `.git`. A verified backup and evidence are in
`C:/Users/Tharun/MYOON_Relocation_Backups/customer_app_stage0b_20261112_120424`.
There were no app, Supabase, signing, application ID or auth configuration changes.

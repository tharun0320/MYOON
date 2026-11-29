# Step 7F local hardening execution

Preserve 011-019 and old containers. New supplementary 020 only; no hosted/UI actions.
1. Start isolated network-none PostgreSQL 17; capture original source/container state.
2. Reproduce notification permission gaps, latent token takeover, future GPS eligibility and real expiration/claim lock inversion before fixes.
3. Narrow private guarded APIs; owner-authorized one-time token transfer; no direct registry DML.
4. Order-first expiration/fallback/claim locking and shared server-timestamp GPS eligibility.
5. Replace permanent 40001 with 55000 plus stable business detail; retain genuine retry conflicts.
6. Stable sanitized outbox events, bounded synthetic workers, audited admin-only abandoned-event recovery; demonstrate consumer dedup and at-least-once boundary with independent sessions.
7. Derived compatibility test variants preserve historical files; run all relevant 011-019 and commerce regressions plus real overlap cases.
8. Report exact counts, remaining gates, JWT/PostgREST plan; no staging/commit/push/deployment.

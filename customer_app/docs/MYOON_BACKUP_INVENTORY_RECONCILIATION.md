# MYOON — Draft Backup Inventory Reconciliation

9 November 2026. Target identity verified read-only: **wearnow-customer-dev / lwjkngivfhgkliqiucwv**, PostgreSQL 17.11.

**PASS for reconciliation. No export approval or backup execution is implied.**

## Storage finding

The existing draft already records the correct two object sizes. Exact bucket/key matching, version equality and size equality against fresh live `storage.objects` metadata all passed. Version values, per-table fingerprints and opaque local-path digests were not printed in the report.

| Approved development fixture | Draft bytes | Live metadata.size bytes | Match |
|---|---:|---:|---|
| dev-fixture-images/product-details/devfx-midi-dress-blue-edited-v1.png | 2,001,724 | 2,001,724 | Yes |
| dev-fixture-images/product-details/devfx-midi-dress-red-edited-v1.png | 2,102,191 | 2,102,191 | Yes |
| **Total** | **4,103,915** | **4,103,915** | **Yes** |

The independent live `metadata.contentLength` sum also equals **4,103,915**. This is not a size-versus-contentLength discrepancy. Queries used explicit `BEGIN READ ONLY`; transaction_read_only was on. No Storage payload was downloaded.

### Origin of the incorrect 4,302,467 total

No numeric/string field equal to 4,302,467 exists in the inspected draft. No matching saved calculation/report was found in the searched repository documentation/scripts/artifacts or private JSON/text/script evidence. The collector constructs Storage.Bytes directly from `metadata->>'size'`; summing the two values yields 4,103,915, not 4,302,467.

The unsupported total exceeds the correct sum by **198,552 bytes**. It is not explained by the draft file size (454,755 bytes) or the separate physical database-relation size total (10,403,840 bytes). Those quantities are not Storage payload size and must not be substituted for it.

**Classification: reporting/arithmetic error in the quoted aggregate, not a demonstrated inventory defect or field-semantics difference.** The exact external reporting formula cannot be reconstructed from available saved evidence; no formula is invented here. Withdraw 4,302,467 and use 4,103,915. The already-correct draft was deliberately left unchanged.

## PostgreSQL 17 sequence-query review

The current collector uses `FROM (SELECT * FROM <relation>) t` before applying `to_jsonb(t)`. The prior direct `FROM <sequence> t` form fails for sequence whole-row conversion on PostgreSQL 17. The derived SELECT supplies an ordinary record descriptor while retaining the selected sequence columns. It reads state; it does not call nextval/setval or otherwise advance a sequence.

PostgreSQL documents that sequences have no corresponding pg_type row entry in [pg_class.reltype](https://www.postgresql.org/docs/17/catalog-pg-class.html). The [pg_sequences documentation](https://www.postgresql.org/docs/17/view-pg-sequences.html) also distinguishes on-disk last_value from the last value handed out when caching is used. This review does not silently replace the stored state fingerprint with the view's last_value or print sequence values/digests.

Four read-only checks against an **existing local PostgreSQL 17 sequence/table**, with no new fixtures, migrations or infrastructure:

1. Exact current collector SQL succeeds for the sequence and returns valid count/size/digest shape — PASS (only boolean result printed).
2. Prior direct-sequence variant reproduces failure — PASS as a negative regression.
3. Current derived-record query still succeeds for the existing harmless ordinary test table — PASS.
4. Sequence state before/after the checks is identical — PASS (state values not printed).

The current Backup.Common.ps1 change was preserved, not rewritten. Relevant regression suite: **73 passed, 0 failed**. These are local tests; no hosted customer-table fingerprints were regenerated or exported.

## Complete draft validation and identity

`Assert-SourceInventory` passed for the complete private draft: format 2, HOSTED_DEV, correct project, **60 tables + 2 sequences = 62 data-stat entries**, exact recorded migration checksums and required dependency/security fields, and two Storage objects. This is full local contract validation plus fresh live Storage comparison, not a fresh whole-database data/privilege equivalence audit. A later approved export must still perform its live preflight and quiet-window checks.

- Final inventory: `C:/Users/Tharun/MYOON-Private-Recovery/approved-inventory-draft-20261109.json`
- SHA-256: `9B9518D17E0840D292F3810A7ABDC174254BAED75A5FB4DB71C7C14EB33756D0`
- Draft file changes in this reconciliation: **none**. Hash checked before and after; no new draft checksum is required.
- Correct Storage payload total: **4,103,915 bytes**.

No inventory field was silently patched. No hosted writes, VOLATILE application RPCs, Storage downloads, customer/Auth exports, backup/restore, migrations, app edits, staging, commits or pushes occurred. Only this privacy-safe reconciliation report is added. Existing draft/source files and the sequence-query change remain intact. Gate A/export authorization is not advanced by this report.

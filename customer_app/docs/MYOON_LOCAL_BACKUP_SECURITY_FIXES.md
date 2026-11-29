# MYOON — Local Backup Workflow Security Fixes

9 November 2026. Repository: `C:/Users/Tharun/customer_app`.

**Result: local hardening and dummy-only recovery PASS. Real hosted export remains blocked pending explicit approval and source-specific prerequisites. Gate A remains HOLD.**

No hosted Supabase connection, Auth/customer export, Storage download, MYOON migration, real-data restore, existing-container/volume/backup deletion, Flutter change, Git staging/commit/push or Stage 3 work occurred.

## 1. Evidence and scope

Reviewed all four original scripts, the historical [smoke test](MYOON_LOCAL_BACKUP_SMOKE_TEST.md), [manual guide](MYOON_SIMPLE_LOCAL_BACKUP_GUIDE.md), [local PostgreSQL guide](MYOON_LOCAL_POSTGRES_GUIDE.md), and the existing private `final-encryption-evidence.json` from the completed dummy encryption verification. That prior evidence records AES-256/header encryption, correct decryption/hash equality and explicit wrong-empty-key rejection. It was reused; the earlier dummy logical backup/persistence infrastructure tests were not repeated unnecessarily.

The original four script versions were checkpointed in a private timestamped folder outside Git before replacement. Existing uncommitted application work was preserved. This task changes the four operational scripts, their focused regression test, guide and this report, with small continuity notes in shared status/handoff documentation.

## 2. Exact corrections

| Surface | Implemented behavior |
|---|---|
| Interactive passwords | Creation alone uses bare `-p`; listing/read/extraction omit it so 7-Zip prompts for the real key rather than receiving an empty key. Hidden keyboard entry occurs in a real local console. No real password is put in arguments, source, environment or logs. Interactive mode is allowed only for the expected 7-Zip executable. Native password prompts remain visible; SQL/other raw stderr is never printed/saved. |
| Bounded tool runner | Captures noninteractive output in memory, records only UTC/tool/exit/warning/timeout metadata, rejects any nonzero status or stderr, detects textual warning/error lines, and kills only its timed-out child process tree. Interactive 7-Zip relies on its nonzero warning/error status plus stdout warning detection; prompts are not classified as failures. Invalid private JSON errors are redacted. |
| Docker locality | Uses the explicit Desktop `docker.exe`, not an ambiguous PATH lookup. Rejects DOCKER/COMPOSE overrides, requires active desktop-linux and exact local named-pipe endpoint, explicitly selects that context, pins the cached image, forbids pulling, verifies actual network/ports/mounts/image and tmpfs PGDATA before restore. No persistent MYOON volume is mounted. |
| Protected storage | Checks private paths, owners/allow ACLs, reparse ancestors, fixed local disk, fresh live BitLocker 100%/Protection On and free space for real-data paths. Data-size estimates increase staging/encryption/decryption headroom. Default WSL distro/disk paths are checked; custom Docker disk/swap settings are rejected for review. Dummy-only use relies on the owner's already verified disk evidence and accepts only the immutable harmless fixture. It cannot enable hosted export. |
| Archive inspection before extraction | Checks ciphertext hash/sidecar pair, entry count/expanded-size limits, relative ASCII-safe paths, Windows reserved names, traversal/ADS/links/duplicates, and only approved names. Reads just the bounded manifest into memory before extraction; compares exact entry names/sizes/encryption with it. Then extracts once and checks every file's SHA-256 and byte length, including rejecting extra payload. |
| Format-2 payload | Requires `database.dump`, `roles.reference.sql`, `inventory.json`, `storage-index.json`, `tool-results.json`, `manifest.json`, plus exactly the declared hashed Storage payload filenames. Empty/incomplete/unknown manifests and failed tool evidence are rejected. Old format-1 packages are not silently upgraded or trusted. |
| Source contract | Future hosted path requires a separately reviewed private inventory and its approved file SHA-256. Fixed development project/TLS host, exact eight migration versions and stored SQL hashes, schema scope, table/sequence data inventory, core Auth/Cart/Address/Storage/history dependencies, role/security/ACL/function/trigger/policy/extension metadata and owner RLS boundaries must pass. Unsupported source configurations fail closed. No contract was collected from hosted sources in this task. |
| Completeness | One raw PostgreSQL custom archive contains schema and data together, including Auth/platform migration dependencies and Supabase history. Separate role reference omits DB role passwords. TOC must include core schema/data and expected roles. Per-table/sequence counts, private canonical row fingerprints and size estimates plus before/after metadata/object versions must stay stable. Exact Storage keys/version/size are approved and downloaded individually to deterministic hashed local filenames; unsupported key syntax is rejected. |
| Deletion | Resolves/validates every archive/sidecar pair before any deletion; rejects duplicate selections, verifies ciphertext hashes, supports WhatIf and requires exact typed filename confirmation. Revalidates after confirmation. Only LiteralPath pair removal; failures are reported as potentially partial, without retry/recursive cleanup. No deletion was executed. |
| Failure/cleanup | Private plaintext staging, incomplete outputs/status files and new sandbox targets remain for review. No overwrite, automatic retry, broad cleanup, cloud upload or retention timer. Controlled cleanup needs exact run IDs/paths, settled processes and separate owner approval. |

Default limits are deliberately conservative: 4 GiB total payload, 10,000 files, 1 MiB manifest, at least 5 GiB free disk, additional headroom from relation sizes, bounded child processes. Large/custom sources need review rather than hidden expansion. The raw native snapshot now includes managed tracking data instead of silently excluding it; replay requires exact schema/service compatibility and a fresh sandbox, not an existing hosted project.

## 3. Verification performed

### Automated checks

`scripts/backup/tests/Backup.Security.Tests.ps1`: **73 passed, 0 failed** in the latest run. Coverage includes:

- Safe relative paths; traversal, absolute/ADS/Windows-reserved/malformed paths rejected.
- Valid/invalid complete manifests, duplicates, missing/extra files, sizes/digests/profiles and unknown fields.
- Local Docker facts accepted; remote endpoint and environment override facts rejected; actual executable resolution and default backing-layout inspection.
- Disk encryption/free-space facts accepted/rejected offline, with no security-setting changes.
- Invalid/empty source inventories, changed dummy source hash and incorrect migration set rejected.
- Unsafe archive/link/directory/empty entry sets rejected.
- Canonical hash stability/change detection.
- Real harmless child-process exit-zero warning, stdout warning, exit 7 and timeout tests; raw sentinel text never saved to logs.
- Clean exit accepted; empty Docker JSON Error field not confused with a warning.
- Credential-bearing password argument rejected before a process starts.
- Archive and sidecar pair validation regression, without deleting either.
- Invalid private JSON rejected without showing its sentinel contents.
- The independently recorded eight migration checksums accepted, each individual checksum tamper rejected, complete synthetic source metadata accepted, missing Auth dependencies/fingerprints/platform roles and disabled owner RLS rejected.
- Unsupported server/Vault/foreign-table scope rejected; exact synthetic Storage mapping accepted, unknown versions/path substitution/duplicate mappings rejected without downloads.

All four scripts and the regression test pass PowerShell parsing: **5 files, 0 syntax errors**. Deletion `-WhatIf` passed against this task's new dummy archive/sidecar, with both byte hashes unchanged. No destructive deletion was executed. Documentation validation and final preservation totals are recorded below. No Flutter or hosted SQL tests were claimed for this operational-script task.

### End-to-end dummy workflow

Used only the existing 2,616-byte harmless logical dump, SHA-256:

`8E877060AA721D1ABA003D055B1C9194A9B67E0CD1B29413BDA17F450B3135BE`

1. `New-MyoonBackup.ps1 -DummyBackupFile ...` created a format-2 complete dummy package. DUMMY profile has an explicit non-export role marker and no Storage/Auth/customer records.
2. Owner entered the disposable archive key privately. Package: `myoon-dummy-20261109T0717578841838Z.7z`, **1,871 bytes**, SHA-256 `8C5BE1BAB14180F7C682F66E986424BA97553E65EEA3B2A4D3B2502A2C35C155`.
3. The hardened verifier passed encrypted-header/manifest/entry checks before extraction, then exact file hashes/coverage and native PostgreSQL decoding/TOC checks.
4. One new isolated target, `myoon-hardened-recovery-202611090732445645950`, was created with pinned image, network none, no published ports, read-only verification-run bind mount and tmpfs data; no existing database volume was attached.
5. Restored through the hardened verifier. SQL compared the one harmless record, integer/text column types, NOT NULL properties and primary key. Result: **DUMMY_DATA_AND_STRUCTURE_VERIFIED**.

Privacy-safe private evidence references:

- `MYOON-Private-Recovery/verification-20261109T0729479395546Z/result.json`: PASS, DUMMY profile, target and UTC timestamp.
- Neighboring tool status records; package sidecar: DECRYPT_HASH_VERIFIED / DUMMY_DATA_AND_STRUCTURE_VERIFIED.
- Existing encryption evidence under the earlier `dummy-logical-recovery.../interactive-encryption...` run was retained, not rewritten.

The final dummy restore was resumed after guard repairs instead of decrypting repeatedly or creating another target. Dummy resumption is restricted to an already verified private DUMMY run, the fixed known dump hash and its recorded target; it cannot bypass real-data crypto/approval checks. No automatic cleanup occurred.

### Failures found and fixed during verification

- A confirmation was cancelled: stopped before creating a package.
- PowerShell array-expression precedence incorrectly split the sidecar path into a stray `.json` entry: path guard stopped before extraction; corrected and covered by a real harmless pair-validation regression.
- Incorrect password entry: exit 2; stopped before extraction or Docker. Owner confirmed the working key separately; no key was shared.
- PATH returned Docker's executable and shell shim together: process start failed before Docker creation; pinned the exact executable and added a regression.
- Docker inspect's empty JSON `Error` field triggered an overbroad warning detector: target was retained before replay. Warning detection was narrowed to actual warning/error lines; resumed the same new target and added a regression.
- Backing-storage inspection encountered a registry item without DistributionName: failed closed; checked property existence before selection and added the default-layout regression.

These were fail-closed outcomes, not clean first-attempt success. They are not represented as hosted acceptance. Wrong-password rejection from the prior passed encryption test was reused rather than unnecessarily repeated against real secrets. No destructive deletion test was run.

## 4. Real hosted prerequisites that remain unverified

This is **ready for owner review of the hardened local workflow**, not permission or unconditional readiness to export:

1. Separate explicit approval of the exact development ref, sensitive database/Auth/private role/retry/config scope, exact Storage keys/versions, PC-only custody/password recovery, retention and quiet-write window.
2. Approved current private source contract with exact metadata and stored migration SQL hashes. The collector's real hosted SQL/permissions, memory/runtime on larger Auth tables and current platform schema are untested offline. Do not fabricate a contract or weaken a check to get through.
3. Existing private credential-file/verified CA access and TLS identity, native role/schema/data export rights, secure CLI credential source and versioned Storage API behavior. No passwords, tokens or source rows were fetched here.
4. Fresh live BitLocker status for real-data operations and actual free-space headroom. This session lacks BitLocker-query privilege; access denial remains a blocker for real data. Owner's earlier 100% encrypted/Protection On evidence supports the harmless dummy tests only. Custom backing-disk/swap/remote arrangements are rejected.
5. Auth/Storage managed-schema/extension/role compatibility with an isolated restore target; protected handling of encrypted Auth fields and any necessary service/key dependencies. Raw roles are a reference, not automatic permission to replay reserved roles. No real authenticated service/JWT or Storage serving test occurred.
6. A quiet window is operationally required. Before/after fingerprints detect many changes but cannot prove that a value did not change and revert between samples, or create a cross-service atomic snapshot. The single database dump has its own consistent snapshot; config/roles/Storage collection is separate. Auth background churn can legitimately force a stop.
7. Storage acceptance still needs actual authorized origin/object-version/download verification. Local byte hashes guarantee package round-trip integrity, not independently signed origin authenticity. Payload fingerprints, including sensitive-data digests, stay private.
8. Full Auth/customer recovery acceptance, security/FK/sequence/privilege/data comparison and service-level testing remain separate. Dummy restore success does not establish all Supabase recovery capability or production readiness. Address delayed-create-after-delete retry remains an unrelated production blocker.

## 5. Residual risks and controlled cleanup

- The owner must choose a strong separate archive password and retain recovery access. Scripts do not inspect its characters/strength. Seven-Zip native prompts hide input; no script writes the key.
- Local owner/SYSTEM/administrators can access unlocked staging or replace scripts/sidecars. SHA-256 is not a signature against an administrator controlling both archive and record. Path/hash/ACL rechecks reduce accidents; filesystem pair deletion is not atomic and cannot defeat every local administrator race.
- Real-data processes are bounded and warnings fail closed; transient raw output exists only in memory for classification. Interactive 7-Zip prompts/metadata may appear in the private console; do not enable transcripts or share the console during sensitive runs. Seven-Zip warning/error exit codes are respected.
- Private pending/verification directories, failed attempts and the one new dummy target remain. Review exact IDs, no in-flight work and custody requirements before separately approving cleanup. No recursive deletion, Docker prune, old-container removal or volume deletion was performed.
- Default WSL disk checks are deliberately narrow; active custom layouts, VM paging/dumps and full service recovery require review. tmpfs is not a universal guarantee against host paging. PC-only copies remain vulnerable to complete device/disk loss and malware on an unlocked machine.

## 6. Files and preservation

Changed: four scripts in `scripts/backup`, `docs/MYOON_SIMPLE_LOCAL_BACKUP_GUIDE.md`, shared handoff/status continuity notes. Added: `scripts/backup/tests/Backup.Security.Tests.ps1` and this report. No changes to the Compose file, Flutter code, SQL proposals/migrations or prior evidence documents.

Initial inventory: **1,726 existing nonignored files**. Hash comparison found changes only in the seven approved existing script/guide/continuity files; **zero unrelated files changed**. Exactly two source files were added: the regression test and this report. Compose, Flutter source, SQL and historical evidence were byte-preserved. Ignored caches/Git internals were not part of that hash inventory.

Read-only Docker comparison: all **23 pre-existing containers** retain their IDs, names, state and port mappings. Exactly one new dummy target exists; named-volume inventory remains exactly `myoon_local_postgres_data`. Original persistent container ID `35ec91183a09fef581c758a064bf1e77d48ce4c29a7d33d3fa375d96178dfb01` remains running/healthy, and its harmless source record is unchanged. This is logical-data/resource preservation, not a byte-for-byte claim about normal PostgreSQL statistics/WAL activity. The existing dummy logical dump and old encryption evidence were preserved. No old backup was deleted or overwritten; only this task's new archive sidecar advanced its verification status.

Documentation validator **PASS**, exit 0: 20 skills/mirrors, 40 frontmatters and 542 local links (external URLs/anchors are not fetched by the offline validator). The four original scripts remain checkpointed privately. Git index remains empty; no staging, commit, reset, stash or push.

Official-reference crosscheck: [PostgreSQL pg_dump](https://www.postgresql.org/docs/17/app-pgdump.html) distinguishes one-database dumps from global role coverage and warns about executable restore content. [Supabase CLI v3 targeting](https://supabase.com/changelog/supabase-cli-v3) supports explicit remote selection rather than relying on defaults. [Supabase restore guidance](https://supabase.com/docs/guides/platform/migrating-within-supabase/backup-restore) identifies history and managed-schema customizations as separate recovery concerns. Documentation review is not hosted acceptance evidence.

**Decision: PASS for local hardening/dummy recovery; CONDITIONAL for a future owner-approved development export, with the prerequisites above still blocking real execution. Stop here.**

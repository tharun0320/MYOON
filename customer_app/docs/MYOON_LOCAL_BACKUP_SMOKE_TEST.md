# MYOON — Local Backup Safety Smoke Test

9 November 2026. Repository: `C:/Users/Tharun/customer_app`.

**Overall: FAIL — do not run a real export yet.** This was an offline script review and dummy-only encryption test. No Supabase connection, Auth/customer export, Storage download, database backup/restore, existing-backup deletion, app edit or Git staging/commit/push occurred. The four scripts were not modified or executed as backup/restore/delete operations.

## Results

| Check | PASS/FAIL | Actual evidence |
|---|---|---|
| Encryption workflow | **FAIL verification** | 7-Zip archive creation exited 0, but the subsequent known-password operations failed. AES-256 was requested with `-t7z -mhe=on -p`; successful key entry and actual method could not be independently verified. Do not infer success from creation exit 0. |
| Correct-password decryption | **FAIL** | Extraction exited 2. No successful plaintext recovery. |
| Dummy-file hash integrity | **FAIL verification** | No recovered file existed to compare. This does not establish corruption: the private-input test did not establish a working known-password round trip. |
| Incorrect-password rejection | **PASS, narrow** | Extraction exited 2; zero files produced. Header listing with incorrect input also exited 2 and did not show the dummy filename. Since correct-password access also failed, this alone does not prove key handling is correct. |
| Header/filename encryption | **FAIL verification** | Requested header encryption; incorrect-input listing hid the filename, but no authenticated listing was obtained. Not a complete header-encryption acceptance result. |
| Script safety for sensitive execution | **FAIL** | Actual omissions below; syntax-only preparation is not security acceptance. |
| Production target routing, static review | **PASS within fixed-script scope** | Database host and Storage ref are fixed to the approved development ref. Restore has no hosted connection-string parameter; delete performs local LiteralPath removal only. This is not a runtime guarantee about an unverified Docker context, toolchain or substituted input. |

The disposable password was generated in process memory and supplied through redirected private standard input, never through a password-bearing command argument, file, environment variable, chat or tool output. No real credentials or recovery keys were used. The available hidden-prompt input method did not establish successful decryption. Its incompatibility is a possible explanation, not a proven archive/password defect. Do not work around this by putting a real password into command-line arguments. A supervised interactive hidden-console test is still needed before claiming encryption acceptance. No further retry or real export was attempted.

## Dummy-only evidence

Test completion: `2026-11-09T06:07:38.8328226Z`.

One new private test folder was created, with owner/SYSTEM ACLs, after checking its parent path for reparse points:

`C:/Users/Tharun/MYOON-Private-Recovery/dummy-smoke-20261109T0607384991143Z`

The source file contains only harmless MYOON test text; no customer or Auth data. Artifacts were retained, not deleted, and do not have the real-backup filename prefix.

| Metadata | Value |
|---|---|
| Source dummy file | `harmless-dummy.txt` |
| Source SHA-256 | `CE3011627AF8A624553F62204D3192F77D5E1D57577D7BEB7A338F0A25CC314A` |
| Dummy archive | `dummy-encrypted.7z` |
| Archive size | 320 bytes |
| Archive SHA-256 | `13694581DF88788BFB77353E8EF6D1CF0B02ADD21C15CD1D3CAF161D5244FC69` |
| Creation / integrity / correct extraction exits | 0 / 2 / 2 |
| Incorrect extraction / incorrect header listing exits | 2 / 2 |
| Files produced by incorrect-password extraction | 0 |

The archive is not an accepted backup. Do not rely on its password recovery or mistake it for sensitive recovery evidence. Password values were discarded with the test process. No existing backup was inspected, decrypted, overwritten or removed.

## Actual script findings — no fixes implemented

Read all four files completely: `Backup.Common.ps1`, `New-MyoonBackup.ps1`, `Test-MyoonBackup.ps1`, `Remove-MyoonBackup.ps1`.

### 1. Restore does not verify that Docker is local — high priority

`Test-MyoonBackup.ps1` invokes `docker` from PATH without checking the active context, DOCKER_HOST/DOCKER_CONTEXT, daemon endpoint or actual container configuration. `--network none` isolates the container's network; it does not prove the Docker daemon runs on this PC. The script must not claim a guaranteed local-only restore until that boundary is verified. It also does not inspect effective mounts, image configuration, published ports or data-volume encryption after startup.

Proposed minimal correction for separate approval: reject nonlocal/unapproved Docker endpoints and verify the newly created container's identity/network/mounts before any source data replay. Keep all hosted connection options absent.

### 2. Archive extraction precedes payload safety validation — high priority

`Test-MyoonBackup.ps1` extracts the entire archive before inspecting manifest paths. It verifies listed files but does not enforce a required file set, reject unexpected files, or validate a manifest schema. An empty/omitting manifest can omit checks on files later used for restore; extra data may be extracted without being hashed. The script relies on the archive tool's default extraction protections rather than explicitly reviewing archive entries before extraction.

Proposed minimal correction: validate archive entry paths/types and an exact required payload manifest, reject missing/duplicate/unexpected entries and out-of-root/link paths, and verify every extracted replay input before using it. Hashes in a writable sidecar are integrity aids, not signatures against malicious replacement; retain that distinction.

### 3. Baseline and completeness checks are too weak — high priority

`New-MyoonBackup.ps1` checks migration count 8, zero Vault rows and absence of a quote table. It does not compare exact migration versions/stored SQL hashes, inventory new schemas/large objects/foreign tables, or capture enough per-table data/sequence metadata for recovery comparison. Storage completeness uses a global object count versus local file count, without matching exact approved keys/versions/byte sizes. Equal counts do not prove identical coverage or detect substituted payloads.

Proposed minimal correction: compare the explicit approved baseline and record a privacy-safe coverage manifest; reconcile the exact privately authorized Storage inventory and content/version evidence. Never silently expand scope when the source changes.

### 4. Warnings are discarded — medium priority

`Invoke-PrivateTool` correctly avoids logging raw database errors that can include credentials or COPY rows, but discards all output and records only exit status. Tools can emit important warnings while returning zero. The wrapper cannot distinguish a fully clean result from an unexplained warning, and lacks a whole-operation timeout. A connection timeout/table-lock timeout is not a global dump deadline.

Proposed minimal correction: bounded execution and warning/error detection in memory with sanitized result categories; never save or print raw credential-bearing errors. Retain incomplete status on cancellation or uncertainty.

### 5. Runtime privacy and credential prerequisites remain manual — medium priority

Scripts create restricted run folders but do not verify the existing password file's effective ACLs, current free space, volume encryption, recovery-root ownership or strong archive-password selection. The original owner-supplied PC facts are useful, but not fresh per-run checks. Temporary plaintext snapshots/decrypted folders and Docker data persist by design. Treat those as sensitive data requiring deliberate cleanup, not encrypted archive equivalents.

Proposed minimal correction: focused preflight and explicit sensitive-temporary-data inventory/cleanup instructions. Continue using private password entry; do not log keys. Password strength and recovery custody need an operator-controlled procedure.

### 6. Deletion can partially complete before sidecar validation — lower priority

`Remove-MyoonBackup.ps1` validates the archive, asks for its exact filename and deletes it before validating the neighboring sidecar path. If that sidecar is a reparse point, validation fails after the archive has already been removed. No destructive test was run.

Proposed minimal correction: validate both paths and the intended pair before confirmation/removal, then report partial failures accurately. No automatic retention or broad recursive deletion is needed.

## Dangerous commands and network boundaries

- Backup: PostgreSQL clients intentionally connect to the fixed development database, and Supabase `storage cp --remote=<fixed-dev-ref>` intentionally downloads approved Storage objects. These are expected network operations only after export authorization; none was invoked here. Other than read-only database export, no hosted write command appears in these scripts.
- Verify: local 7-Zip and pg_restore decoding perform no intended Supabase access. Interactive secret prompts must be proven in the operator's real console. The dummy harness is not that proof.
- Restore: Docker daemon access, new container/database creation, local `DROP SCHEMA public`, reviewed SQL replay, and pg_restore are consequential commands. The DROP is scoped by code to the newly created database, not an existing customer database; raw reviewed SQL remains executable input requiring trust/review. Role compatibility and actual replay were not tested.
- Delete: exact archive regex, root containment/reparse checks, LiteralPath and per-filename typed confirmation are useful safeguards. No wildcard/recursive deletion or hosted deletion command appears. Root listing is local; no delete script or Remove-Item was executed in this assessment.
- Credentials: existing password-file path, TLS verify-full and temporary connection-environment isolation are useful protections. Raw tool output is suppressed. Real secrets are not intentionally embedded. No password was added to scripts, process command arguments or this report.

## Preservation, verification and decision

Initial repository snapshot: 1,723 existing nonignored files, 561 status entries, empty index. Existing-file SHA-256 aggregate: `3C3D28969EB03950A1FA6393B751E569051F18E1902AA6F78D54760F9CE900CA` (sorted path/hash manifest). Final comparison: all 1,723 existing files unchanged; 562 status entries including this new report; index still empty. All four scripts parse with zero syntax errors, which does not resolve the safety defects. Documentation validation passed: 20 skills/mirrors, 40 frontmatters and 540 local links. Only this report is added to the repository; dummy artifacts are outside it. No script corrections were made.

**Recommendation: changes required before sensitive execution, followed by a successful supervised dummy password/encryption round trip.** Proposed corrections are recommendations only; owner approval is required before modifying the reviewed scripts. No cryptographic failure of 7-Zip itself has been established. Gate A remains HOLD; archive integrity would still not prove database restorability. Stop here; no real database export or restore.

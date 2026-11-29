# MYOON — PC-only manual backup guide (hardened format 2)

Updated 9 November 2026. **No real Supabase export is authorized by this guide.**
The current evidence is in [security fixes and results](MYOON_LOCAL_BACKUP_SECURITY_FIXES.md).
The old [smoke-test report](MYOON_LOCAL_BACKUP_SMOKE_TEST.md) remains a historical pre-fix failure record.

## Three manual operations

Use PowerShell 7 in a real local console. `pwsh` is bundled with Codex on this PC but is not necessarily on the Windows PATH; a plain Windows PowerShell window can invoke its full verified executable path. Do not paste the `PS C:\...>` prompt as part of a command.

- `scripts/backup/New-MyoonBackup.ps1`: new dated encrypted package; never overwrites older copies.
- `scripts/backup/Test-MyoonBackup.ps1`: inspect, decrypt and hash-check; optional new isolated local restore.
- `scripts/backup/Remove-MyoonBackup.ps1`: list, preview deletion, or delete individually confirmed archive/sidecar pairs.
- `scripts/backup/Backup.Common.ps1`: shared validation and bounded privacy-safe tool execution.

Backups stay under `C:\Users\Tharun\MYOON-Private-Recovery`, outside Git/cloud sync. PC-only storage cannot protect against complete device/disk loss. Keep a strong separate archive password in your password manager with recovery access; losing it means losing the backup. No upload or automatic expiry exists.

## Create an updated development backup — future approval required

First separately approve the development ref `lwjkngivfhgkliqiucwv`, full sensitive database/Auth/private-retry scope, exact Storage scope, retention and PC-only password custody. Agree a quiet-write window and settle all requests. Preserve login; do not disable Auth. Have an approved existing private libpq password file and verified CA, with owner/SYSTEM/admin-only ACLs. Never put passwords into commands, chat, scripts or transcripts.

This version deliberately requires a **privately reviewed exact source inventory**, plus its SHA-256. It must be collected in a separately approved hosted read-only preflight; no such collection happened during this hardening task. `Get-SourceInventory` in the shared helper is the proposed collector for that later task. Its hosted SQL/privileges/volume are not live-tested. Do not synthesize an expected inventory just to make checks pass.

The inventory is format 2, profile HOSTED_DEV, fixed project, with Metadata, TableData and Storage. Metadata covers exact stored migration SQL hashes through 009, schemas, tables/columns/constraints/indexes/owners/RLS/ACLs, sequences, role attributes/memberships, function-definition hashes/security, triggers, policies/default ACLs/views and extensions. Table/sequence counts, size estimates and canonical row hashes remain private. Storage entries bind Bucket, Key, Version, Bytes and a generated hashed local filename. Unknown schemas, changed migrations, new Vault/foreign/large objects, missing dependencies, unexpected environment overrides and unsupported object paths are rejected for review.

```powershell
./scripts/backup/New-MyoonBackup.ps1 -ApprovedInventoryFile '<private approved inventory JSON>' -ApprovedInventorySHA256 '<its approved SHA-256>' -PgPassFile '<existing private password-file path>' -CaCertificate '<verified CA path>'
```

Run only after owner approval, sufficient free space and live BitLocker/ACL checks. The real-data path requires access to BitLocker status (normally elevated PowerShell); access denied blocks execution. Minimum headroom is 5 GiB, increased to a conservative 8x relation-size estimate plus 2 GiB. The format caps total payload at 4 GiB/10,000 files; larger sources need a separate review. Before/after inventory comparisons require a quiet window; separate role/config/Storage reads are not an atomic distributed snapshot.

A single native custom-format PostgreSQL archive captures selected schema and data together, including Auth dependencies and migration history; this version does not silently omit managed tracking tables. Roles are captured separately without DB role passwords. All eleven reviewed non-system schemas are explicitly selected; metadata scope and table-data coverage must agree. Extension-owned objects still require matching binaries/bootstrap. Both exact Storage object versions/sizes and stable source inventory are checked, and payload SHA-256 is recorded; remote content delivery/version behavior still needs real acceptance. It never guesses unsupported names or expands scope.

Follow typed confirmations. 7-Zip asks you privately to choose and confirm a strong archive password. Creation uses bare `-p`; **all read operations omit `-p`** so 7-Zip prompts correctly instead of being given an empty password. Only 7-Zip can use the interactive runner. Its native prompts remain visible; passwords remain hidden and never enter process arguments. Other tool output is captured in memory, classified, then discarded; logs contain timestamps, tool, exit/warning/timeout status only. Do not use debug/transcripts/support-ticket logging for secret entry.

The archive gets a neighboring JSON sidecar recording date/size/SHA-256/profile/status. New packages begin ENCRYPTED_UNVERIFIED. Repeat the same approved operation to create later timestamped backups. No existing backup is overwritten. Old format-1 packages are rejected by this hardened verifier rather than implicitly trusted; retain them and review separately.

## Verify a package

```powershell
./scripts/backup/Remove-MyoonBackup.ps1
./scripts/backup/Test-MyoonBackup.ps1 -ArchiveName '<exact listed filename>'
```

The verifier requires a valid private archive/sidecar pair and matching ciphertext hash. It lists and checks bounded archive entries before extracting anything, then reads only the bounded manifest into memory. It rejects unsafe paths, links, duplicate names, unexpected files and missing payload. Only then does it extract, hash every file and check exact required coverage. Expect several hidden password prompts; use the same package password each time. Wrong input stops safely; nothing is deleted.

Format 2 requires `database.dump`, `roles.reference.sql`, `inventory.json`, `storage-index.json`, `tool-results.json`, `manifest.json` and exactly the Storage files named in the inventory. Empty/missing/extra payloads cannot be promoted to verified. Success means DECRYPT_HASH_VERIFIED, **not full restorability**. Sidecar hashes are integrity checks, not signatures against an attacker who controls both files or has administrator access.

## Rehearse recovery locally

Separate owner approval is required to decrypt/restore real sensitive records. No hosted restore is supported.

```powershell
./scripts/backup/Test-MyoonBackup.ps1 -ArchiveName '<exact filename>' -RestoreLocal -ReviewedRolesFile '<private compatible role bootstrap SQL>' -ReviewedRolesSHA256 '<approved SHA-256>'
```

Before creation it rejects remote Docker contexts/overrides, requires the pinned local Desktop executable/endpoint and checks the known-default WSL backing disks and protected storage. Custom disk/swap layouts require review. It creates only a new uniquely named target, with no network/published ports, read-only backup mount and tmpfs PGDATA, and inspects the actual image/mounts/isolation before replay. It never mounts `myoon_local_postgres_data`, resets an existing database or strips owners/grants to force success.

Matching Auth/Storage/platform schema versions, extensions and role/owner compatibility remain prerequisites. A raw roles reference is not automatically safe to execute over reserved roles. The reviewed bootstrap is separate, hash-bound executable input. Hosted SQL replay success remains SQL_REPLAY_ONLY_ACCEPTANCE_PENDING: compare counts/rows/sequences/FKs/RLS/privileges/functions and actual service behavior separately. A logical dump is not a complete Supabase service clone, Storage bytes are separate, and Auth signing/encryption settings do not become portable automatically. Place Order, Orders and payments are unrelated and remain untouched.

## Harmless dummy route

For regression work only, `New-MyoonBackup.ps1 -DummyBackupFile '<existing verified dummy-schema.dump>'` accepts one fixed SHA-256 from the passed local recovery test. DUMMY is a separate manifest/profile and cannot be used as a hosted approval. Its roles file is an explicit non-export marker and its Storage inventory is empty. Dummy-only disk checks use the previously owner-verified BitLocker evidence because this unprivileged session cannot query BitLocker; **real export/restore still requires live readable encryption proof**.

Dummy verification/restore additionally checks the known record, column types/nullability and primary key. The tightly restricted resume options accept only a previously decrypted private DUMMY run and immutable known dump hash; they cannot bypass real Auth/customer verification. They were used to resume this task after fail-closed guard fixes without asking for passwords repeatedly or creating additional targets.

## Delete only a selected old pair

```powershell
./scripts/backup/Remove-MyoonBackup.ps1
./scripts/backup/Remove-MyoonBackup.ps1 -ArchiveName '<exact filename>' -WhatIf
./scripts/backup/Remove-MyoonBackup.ps1 -ArchiveName '<exact filename>'
```

Every archive and sidecar is validated before the first delete. After exact typed confirmation the pair is rechecked. Only those LiteralPath files are removed; no recursive/wildcard retention or Docker cleanup exists. A partial filesystem failure is reported without retrying. No deletion was exercised during hardening. Don't delete your last usable copy unless you accept losing recovery coverage.

## Incomplete files and controlled cleanup

Failures preserve private pending/verification folders, status records and any new target. There are no automatic retries, broad deletion or automatic uploads. Plaintext staging, decrypted copies, failed packages, local role/config references and running restore targets are sensitive when real data is involved. Review their exact run IDs/contents/owners, ensure no request/process is using them, and separately approve targeted cleanup; never empty the entire root or prune Docker. SSD deletion does not guarantee erasure; disk encryption/key custody remain essential. Deletion of an archive does not remove its staging folders or target.

Regression command: `./scripts/backup/tests/Backup.Security.Tests.ps1`. It uses harmless local fixtures and read-only Docker metadata, not hosted sources or existing database changes. Results and remaining prerequisites are in the security-fixes report. Gate A remains HOLD until an explicitly authorized real export and appropriate recovery acceptance evidence exist.
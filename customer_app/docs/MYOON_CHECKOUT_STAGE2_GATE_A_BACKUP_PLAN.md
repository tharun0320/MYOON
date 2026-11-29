# MYOON — Gate A Manual Backup and Recovery Plan

Date: **9 November 2026**. Repository: `C:/Users/Tharun/customer_app`.
Only authorized source for a future separately approved export: **wearnow-customer-dev / `lwjkngivfhgkliqiucwv`**.

**Current Gate A status: HOLD.** Exposed-schema verification is recorded as passed in the existing Gate A evidence report and accepted in the owner's request. A manual backup has not been taken, decrypted, restored or verified. This document is a preparation/dummy-dry-run assessment, not export, restore, containment or deployment authorization. Gates B–D remain separate.

## 1. Inspected evidence and corrections to earlier examples

Read `MYOON_CHECKOUT_STAGE2_GATE_A_EVIDENCE.md`, `MYOON_CHECKOUT_STAGE2_PREDEPLOY_GATES.md` and `MYOON_CHECKOUT_STAGE2_HOSTED_READINESS.md`. The source hashes inspected for this task are:

| File | SHA-256 |
|---|---|
| Gate A evidence | `CD32A0782AC660E55E502E87A16DB9CF9449ED45C84DA7C63CCC99C4589F881C` |
| Predeployment gates | `E4421187571F1A314BFE6F9626C54C2F0E474B528A50FEF992986075AEE7FE0B` |
| Hosted readiness | `99E0C97279A945E3A9750A4BD9E94C9D56579C35B82DDB506E8746BC5BCBF200` |
| Proposal 010, unchanged | `1C70454E856BC80F03FF4A9C8667BBED8D208F764ED91BE75CD3C8E44C81F41D` |

The Gate A evidence contains operational examples that must not be executed unchanged:

- `supabase db dump --schema-only` is not a supported flag in either inspected CLI version. Schema-only is the CLI default; native PostgreSQL `pg_dump` does support `--schema-only`.
- CLI v3 has changed targeting. Do not copy v2 flags into an unpinned `npx ... latest` invocation. The current v3 help uses `--remote=<ref|branch|url>` and defaults to local.
- A schema snapshot alone cannot recover Auth, Cart, customer records, history or Storage bytes.
- Do not disable `WEARNOW_NEW_DEV_AUTH_APPROVED` as containment: preserve the existing authenticated app. Keep the quote flag off independently.
- Fourteen proposal triggers attach to **eight existing source tables plus six new configuration tables**, not fourteen triggers solely on the eight existing tables.
- Quote RPC revocation/feature-off is not guaranteed zero downtime or proof that other functions remain operational. Database triggers still run.
- A logical restore does not inherently DROP/TRUNCATE everything: that depends on restore options/scripts. Replaying CREATE/INSERT into a populated database can instead fail or conflict. Neither behavior is a safe in-place recovery plan. No `--clean`, reset, DROP or TRUNCATE is proposed here.
- The previous 5–15 minute RTO estimate is **UNVERIFIED**. Measure export, secure copy, decryption, restore and validation separately. Post-backup writes are absent from a snapshot; they may be recoverable from separately preserved sources, but are not protected by this manual snapshot alone.

The existing documents were preserved, not rewritten.

## 2. Verified tools, official guidance and dummy dry runs

`supabase` is not on this PowerShell session's PATH. Two already-cached executables were found; no package was installed or upgraded:

| Tool | Actual inspected location/version |
|---|---|
| Supabase CLI v2 | `C:/Users/Tharun/AppData/Local/npm-cache/_npx/d308456e91a98c64/node_modules/@supabase/cli-windows-x64/bin/supabase.exe` — **2.122.0**; SHA-256 `F51F287379F72F8D3CDF8469836FD1474141E57F9935A6FB8EDD0F60BDB4995E` |
| Supabase CLI v3 | `C:/Users/Tharun/AppData/Local/npm-cache/_npx/b118335b4cfa220d/node_modules/@supabase/cli-windows-x64/bin/supabase.exe` — **3.0.0**; SHA-256 `81710C292B3DEFBFE05D990D46A56501C1BE33528B0A113FF39531C2C8EE6DE9` |
| Native PostgreSQL clients | `C:/Program Files/PostgreSQL/17/bin/` — pg_dump, pg_dumpall, pg_restore and psql each report **17.11** and run successfully for version/help |
| Proposed command shell | PowerShell **7.6.9** verified; snippets assume PowerShell 7, including the relative-path manifest helper |
| Encryption/archive tool | `C:/Program Files/7-Zip/7z.exe` — **26.04 x64**; information/help only checked |
| Existing local SQL image | `public.ecr.aws/supabase/postgres:17.11.0.006`; cached image ID `sha256:c141fd17ac6a76c4323e90b3aee8ff1a23d2e89e547c2b963cfadc309c079cc2` |

Actual help checked: top-level CLI, `db dump`, `projects list`, `storage`, `storage cp`, `backups`; native dump/roles/restore flags. Supported dump controls include `--data-only`, `--role-only`, `--use-copy`, `--schema`, `--exclude`, `--file`, `--dry-run`, and version-specific remote selection. v2 help accepts `--project-ref`, `--db-url`, `--linked`, `--local`; v3 advertises `--remote` instead. The physical `backups restore` command is not a substitute for a verified Free-tier backup and was not called.

The official [CLI v3 change notice](https://supabase.com/changelog/supabase-cli-v3) confirms changed target defaults and remote selection. Neither app SDK nor CLI was upgraded. The changelog markdown endpoint was unavailable to the browser; the official HTML changelog and specific change notice were inspected instead.

### Dummy-only findings

Executed v2 `db dump --dry-run` using only `127.0.0.1:1`, dummy password `NOT_A_SECRET`, no output file: default schema, data/COPY, roles, explicit auth data, explicit migration history and a multiple-schema example. No hosted URI/password or actual records were supplied and no database connection/export/restore was performed.

- Default schema script excludes platform schemas including auth, storage, extensions, realtime, vault and supabase_migrations. It filters some ACL/ownership statements, event triggers, Realtime publications and extension details.
- Default **data-only** script is different: auth/storage rows are included; supabase_migrations and other managed schemas are excluded. It excludes `auth.schema_migrations`, `storage.migrations`, `supabase_functions.migrations`. It sets `session_replication_role = replica` for the restore script. Do not infer data exclusion from schema exclusion.
- Explicit `--schema supabase_migrations` removes the schema exclusion for that data export. History needs deliberate coverage.
- Role output uses `pg_dumpall --roles-only --no-role-passwords` and filters reserved platform roles/memberships. It is not an exact dump of every platform role or password.
- **Dry-run output contains an `export PGPASSWORD=...` line. Never run credential-bearing CLI dry-run/debug into a transcript, chat or log.** A dummy test with a passwordless `--db-url` and `SUPABASE_DB_PASSWORD=NOT_A_SECRET` produced an empty generated PGPASSWORD; that environment variable was not a verified pass-through for this URL path. Do not invent a safe credential mechanism on that basis.
- The multiple-schema dry-run rendered an unquoted `|` alternation in its schema argument. Its actual shell execution was not tested. The proposed native path below uses separate native schema arguments and avoids relying on that generated script.

The [official CLI reference](https://supabase.com/docs/reference/cli/supabase-db-dump) corroborates separate schema/data/roles modes and managed-schema filtering. Local help/dummy script inspection above is the version-specific evidence. Current official [backup guidance](https://supabase.com/docs/guides/platform/backups) recommends off-site CLI exports for Free projects and states that database backups do not include Storage object bytes. No managed daily backup or PITR was established by this task.

## 3. Fresh non-exporting hosted inventory

Connected project metadata positively confirms name/ref, region `ap-south-1`, host `db.lwjkngivfhgkliqiucwv.supabase.co`, PostgreSQL `17.11.0.003`. Queries were explicit `BEGIN READ ONLY`; `transaction_read_only = on` was observed. Only schema/function/table names, extension metadata and aggregate counts were read. No user records, password hashes, tokens, complete addresses, phone numbers, object keys or files were retrieved.

- Public/application private schemas: `public`, `cart_private`, `address_private`.
- Platform/extension schemas include auth, storage, supabase_migrations, extensions, graphql, graphql_public, realtime and vault.
- Counts: **2 Auth users, 2 profiles, 1 existing Cart, 1 Cart line, 0 addresses, 9 products, 1 Storage bucket, 2 Storage object metadata rows**. Existing customer Cart is protected data, not a fixture.
- Vault secret rows: **0**; vector buckets/indexes: **0/0**; PostgreSQL large objects: **0**; foreign tables: **0**. Repeat before export; an increase changes scope/dependencies and requires review.
- Extensions: plpgsql 1.0; pg_stat_statements 1.11; uuid-ossp 1.1; pgcrypto 1.3; supabase_vault 0.3.1; PostGIS 3.3.7. Extension availability/binary compatibility must be checked on the restore target, not assumed from SQL names.
- Managed Auth has users, identities, sessions, refresh/one-time tokens, flow state, audit, MFA/recovery, OAuth, SSO/SAML, SCIM and WebAuthn tables. Preserve necessary interdependencies rather than copying only `auth.users`.
- One noninternal Auth trigger: `auth.users.customer_profile_created`, calling `public.create_customer_profile`. It needs separate managed-schema capture and careful restore ordering; it must not recreate duplicate profile rows during data replay.
- No Storage RLS policies were returned by the catalog inspection. Capture actual source ACL/RLS state anyway; absence is evidence to compare, not permission to introduce broad grants.
- Migration history count: **8**, through approved 009. `checkout_private` and `checkout_quotes` remain absent. No Proposal 010 migration, fixture or customer write was performed.

## 4. Backup coverage matrix

| Surface | Standard CLI behavior observed | Required proposed coverage / recovery limitation |
|---|---|---|
| Public/custom application schema | Default schema captures application objects, with filters | Native app schema archive preserves tables, types, functions, triggers, constraints/indexes, owners, ACL/default ACL and RLS/policies; compare catalog manifests after restore. |
| Catalog/profile/Cart/Address and private retry data | Data mode, not schema mode; private app schemas must be retained | Include all public/cart_private/address_private table rows and sequences. Empty addresses still require table/security restoration. Private retry records are sensitive and required for replay semantics. |
| Auth users and dependencies | Schema excluded by default; data-only includes Auth except platform migration tracking | Capture full Auth data dependency graph, including credential hashes and token/MFA material, under explicit sensitive-export approval. Platform Auth schema/services/configuration and encryption compatibility are separate prerequisites. |
| Roles/memberships/settings | Separate role-only; reserved-role filters and no passwords | Native roles reference without role passwords; reconcile managed versus custom roles on the isolated target. Table/function grants belong in schema capture too. Database login passwords need secret-manager provisioning, not SQL/Git. |
| Supabase migration history | Excluded by default | Explicit history schema plus history data in the single selected-schema data snapshot. Verify eight versions, stored SQL checksums and local comment-only differences; no migration repair/reapplication. |
| Auth/Storage schema customizations | Omitted by default schema | Separate native managed-schema reference archive; capture profile trigger and compare any Storage policies/grants. Replay only against a deliberately prepared compatible target. |
| Storage bucket/object metadata | Included by ordinary data script, not object bytes | Data archive covers storage tables and dependencies; two object rows do not prove two downloadable payloads. |
| Storage object bytes | Not in SQL dump | Separate authorized read-only Storage download, complete paginated manifest, byte sizes and hashes; reconcile to metadata. Metadata-only is an incomplete backup of these two objects. |
| Extensions and spatial types | Managed definitions/details filtered in CLI | Capture installed versions, extension configuration data and reference DDL; provision compatible binaries. No dump contains extension binaries, OS libraries or platform services. |
| Vault/encrypted material | Vault omitted by CLI; keys not an ordinary logical dump | Currently zero Vault records. Stop if this changes; review encrypted dependencies and recovery-key custody separately without logging/exporting keys here. Row counts/hash equality alone do not prove decryptability. |
| Realtime/event triggers/publications | CLI schema filters some objects | Separate catalog manifest/reference and an explicit decision on needed replay; none silently enabled. Current application has no authorized live Realtime recovery work in this task. |
| Project/API/Auth/SMTP/OAuth secrets/settings, Storage service, Edge Functions, DNS/network, JWT signing | Not a complete platform clone | Secure configuration inventory and separately authorized secret recovery/reprovisioning. No API keys, SMTP/SMS or real auth flows activated in an isolated SQL drill. Existing hosted sessions are not guaranteed portable to another project with different signing keys. |
| Large objects/FDWs/tablespaces | Not complete platform coverage from selected schemas | Current counts zero for large objects/foreign tables; repeat inventory. Native schema-selected data dumps would require explicit additions if these appear. No cluster/tablespace recreation is implied. |

The current [official restore guidance](https://supabase.com/docs/guides/platform/migrating-within-supabase/backup-restore) separately addresses history and managed-schema customizations. The [official self-hosted recovery guidance](https://supabase.com/docs/guides/self-hosting/restore-from-platform) identifies configuration/services and reauthentication limitations. This plan is an application/database recovery package with declared platform dependencies, not PITR or a full hosted-project clone.

## 5. Proposed export commands — NOT EXECUTED, separate approval required

### A. Operator prerequisites and private destination

The preferred source-data path is **native PostgreSQL 17.11**, whose version/help were verified. It avoids a credential-bearing URI/CLI-generated script, reserved-schema filters and possible management-API login-role bootstrapping. CLI help lists possible database_write/network-ban permissions for automatic connection bootstrap; do not use that path under a read-only export authorization. Use an existing owner-authorized database login without changing its password, roles, network restrictions or project configuration.

Operator must first approve: export scope including Auth/private retry records and Storage files; quiet-write window; private encrypted destination and off-site custody; separate isolated restore drill. The owner enters the database password only at a native hidden password prompt, outside chat/agent logs. Native `-W/--password` is a prompt flag, unlike Supabase CLI `-p <password>`.

Read-only project metadata must again show this exact name/ref/host. Match the direct host with TLS hostname verification; use the Dashboard Connect panel for a separately verified session-pooler fallback if IPv6 is unavailable. Do not guess a regional pooler host, use transaction-pooler port 6543, pay for an IPv4 add-on or downgrade TLS. Official [connection guidance](https://supabase.com/docs/guides/database/connecting-to-postgres) identifies the direct connection for native backup tools and the session fallback.

No directory is created in this task. Suggested location is outside Git and cloud sync. **Its volume encryption, ACLs, free space and recovery key access are NOT VERIFIED yet**; if C: is not suitably encrypted, choose an owner-approved encrypted volume before running anything. Disk encryption must also cover temporary/restore database files and any off-site staging, not just the final archive.

Proposed PowerShell setup after export authorization:

```powershell
$ErrorActionPreference = 'Stop'
$backupRef = 'lwjkngivfhgkliqiucwv'
$backupDbHost = 'db.lwjkngivfhgkliqiucwv.supabase.co'
if ($backupDbHost -cne "db.$backupRef.supabase.co") { throw 'Wrong source host' }
$backupStamp = (Get-Date).ToUniversalTime().ToString('yyyyMMddTHHmmssZ')
$backupRoot = 'C:\Users\Tharun\MYOON-Private-Recovery' # encrypted volume required first
$backupDir = Join-Path $backupRoot $backupStamp
if (Test-Path -LiteralPath $backupDir) { throw 'Refuse to overwrite an existing run' }
New-Item -ItemType Directory -Path $backupDir | Out-Null
$backupSid = [Security.Principal.WindowsIdentity]::GetCurrent().User.Value
& icacls $backupDir /inheritance:r /grant:r "*${backupSid}:(OI)(CI)F" '*S-1-5-18:(OI)(CI)F'
if ($LASTEXITCODE -ne 0) { throw 'Private-directory ACL failed' }
# Review effective ACL/owner and reparse points before writing any dump.
$pgBin = 'C:\Program Files\PostgreSQL\17\bin'
$backupConnect = @('--host', $backupDbHost, '--port', '5432', '--username', 'postgres', '--password')
$env:PGDATABASE = 'postgres'
$env:PGSSLMODE = 'verify-full'
$env:PGSSLROOTCERT = Join-Path $backupRoot 'approved-supabase-ca.crt'
if (!(Test-Path -LiteralPath $env:PGSSLROOTCERT)) { throw 'Verified CA certificate required' }
$env:PGCONNECT_TIMEOUT = '15'
$env:PGOPTIONS = '-c default_transaction_read_only=on'
function Invoke-BackupTool([string]$Exe, [string[]]$ToolArgs) {
    & $Exe @ToolArgs
    if ($LASTEXITCODE -ne 0) { throw 'Backup tool failed; run is INCOMPLETE' }
}
```

Review/remove inherited PostgreSQL connection overrides such as PGSERVICE, PGHOSTADDR, PGPASSWORD, PGPASSFILE and PGDATABASE in a dedicated operator session. Do not dump environment values to diagnose them. Pin tools above; no unversioned npx install. Obtain the proper CA through an authenticated/verified official path. `verify-full` validates chain and hostname; `require` alone is not equivalent. [PostgreSQL TLS guidance](https://www.postgresql.org/docs/17/libpq-ssl.html).

If repeated hidden prompts are unsuitable, a separately approved libpq password file can reside in the private encrypted directory with owner-only access, exact host/port/database/user entries and escaped colon/backslash characters. Point PGPASSFILE to it and use `--no-password` instead of `--password`; never put the password into a URI, argument, script, log or repo. Remove credentials from the backup archive and dispose of the credential file under an approved policy. [PostgreSQL password-file specification](https://www.postgresql.org/docs/17/libpq-pgpass.html). No credential file is created here.

### B. Consistency and non-exporting target preflight

Before data export: pause all participating app/test/admin writers by agreement, let requests/retries settle and record UTC window bounds. This is an operator coordination requirement, not permission to disable Auth or modify hosted settings. Schema/config/role changes must also be quiescent. Each pg_dump has a consistent snapshot; separate commands and Storage downloads do **not** automatically share one. The selected data archive below includes related Auth/application/history rows in one snapshot. If a quiet window cannot be obtained, stop and design a separately approved synchronized-snapshot plan; do not call the package globally consistent merely because file hashes match. [PostgreSQL dump consistency](https://www.postgresql.org/docs/17/app-pgdump.html).

Proposed preflight command (output is metadata, not customer rows):

```powershell
$preflightSql = @'
BEGIN READ ONLY;
SELECT jsonb_build_object(
  'database', current_database(), 'server_version', current_setting('server_version'),
  'read_only', current_setting('transaction_read_only'),
  'migration_count', (SELECT count(*) FROM supabase_migrations.schema_migrations),
  'proposal_absent', to_regclass('public.checkout_quotes') IS NULL
                    AND to_regnamespace('checkout_private') IS NULL,
  'auth_users', (SELECT count(*) FROM auth.users),
  'profiles', (SELECT count(*) FROM public.profiles),
  'carts', (SELECT count(*) FROM public.customer_carts),
  'cart_lines', (SELECT count(*) FROM public.cart_lines),
  'addresses', (SELECT count(*) FROM public.customer_addresses),
  'products', (SELECT count(*) FROM public.products),
  'storage_objects', (SELECT count(*) FROM storage.objects),
  'vault_records', (SELECT count(*) FROM vault.secrets));
COMMIT;
'@
Invoke-BackupTool (Join-Path $pgBin 'psql.exe') (@('-X','-A','-t','--set','ON_ERROR_STOP=1') + $backupConnect + @('--command',$preflightSql,'--output',(Join-Path $backupDir 'preflight.txt')))
```

Read-only migration versions/stored checksums, source-object definitions/owners/ACL/default ACL/RLS, extension versions, platform customizations and service version references must also be recorded privately. Abort for target mismatch, changed baseline, unexpected 010, missing privileges, new schemas/foreign/large objects or unreviewed encrypted dependencies. Aggregate counts are integrity aids, not source identity or complete row checksums.

### C. Export roles, schema and data separately

All following commands are proposed, not executed. Review stderr privately, record exit codes/times and never continue after an error. Do not print output-file contents. Require enough free space; bound table-lock waits to ten seconds and impose an operator deadline for the entire run. A cancelled/timed-out dump is INCOMPLETE; never restore it. No `--clean`, `--no-owner`, `--no-acl`, `--enable-row-security` or broad error ignoring.

```powershell
# 1. Role definitions/memberships/settings reference, deliberately without DB role passwords.
Invoke-BackupTool (Join-Path $pgBin 'pg_dumpall.exe') ($backupConnect + @('--roles-only','--no-role-passwords','--file',(Join-Path $backupDir 'roles.reference.sql')))

# 2. Complete application DDL/ACL/RLS reference as a native custom archive.
$appSchemas = @('--schema=public','--schema=cart_private','--schema=address_private')
Invoke-BackupTool (Join-Path $pgBin 'pg_dump.exe') ($backupConnect + $appSchemas + @('--schema-only','--format=custom','--strict-names','--lock-wait-timeout=10000','--file',(Join-Path $backupDir 'app_schema.dump')))

# 3. Platform/extension schema reference, including the custom Auth trigger.
$platformSchemas = @('--schema=auth','--schema=storage','--schema=extensions','--schema=vault')
Invoke-BackupTool (Join-Path $pgBin 'pg_dump.exe') ($backupConnect + $platformSchemas + @('--schema-only','--format=custom','--strict-names','--lock-wait-timeout=10000','--file',(Join-Path $backupDir 'platform_schema.reference.dump')))

# 4. Explicit migration-history DDL. Its rows are included in step 5, not replayed twice.
Invoke-BackupTool (Join-Path $pgBin 'pg_dump.exe') ($backupConnect + @('--schema=supabase_migrations','--schema-only','--strict-names','--lock-wait-timeout=10000','--file',(Join-Path $backupDir 'history_schema.sql')))

# 5. One consistent selected-schema DATA snapshot, including Auth and migration history.
$dataSchemas = $appSchemas + @('--schema=auth','--schema=storage','--schema=extensions','--schema=supabase_migrations')
Invoke-BackupTool (Join-Path $pgBin 'pg_dump.exe') ($backupConnect + $dataSchemas + @('--data-only','--format=custom','--strict-names','--exclude-table-data=auth.schema_migrations','--exclude-table-data=storage.migrations','--lock-wait-timeout=10000','--file',(Join-Path $backupDir 'baseline_data.dump')))

# 6. Offline archive inventory/decode checks: no database target, no restore.
Invoke-BackupTool (Join-Path $pgBin 'pg_restore.exe') @('--list','--file',(Join-Path $backupDir 'app_schema.toc'),(Join-Path $backupDir 'app_schema.dump'))
Invoke-BackupTool (Join-Path $pgBin 'pg_restore.exe') @('--list','--file',(Join-Path $backupDir 'platform_schema.toc'),(Join-Path $backupDir 'platform_schema.reference.dump'))
Invoke-BackupTool (Join-Path $pgBin 'pg_restore.exe') @('--list','--file',(Join-Path $backupDir 'baseline_data.toc'),(Join-Path $backupDir 'baseline_data.dump'))
Invoke-BackupTool (Join-Path $pgBin 'pg_restore.exe') @('--file','NUL',(Join-Path $backupDir 'baseline_data.dump'))
```

Keep owners and privileges in these originals. Role passwords omitted by pg_dumpall are different from Auth user credential hashes: the latter remain in the sensitive data archive. A native unfiltered role reference contains reserved roles that must **not** be blindly replayed into a running platform. Platform schema is a reference/reconstruction input, not a command to overwrite existing hosted managed schemas. This plan does not grant extra database permissions if a dump fails.

Native selected-schema dumps do not automatically include every outside-schema dependency. Confirm extension definitions/configuration tables and any public/private cross-schema types/functions in archive TOCs; reconcile extension-owned objects with matching platform bootstrap. The observed zero-row Vault and no-large-object/foreign-table baseline is an explicit scope condition. Realtime/platform transient data outside selected schemas and external service configuration are not covered; inventory and approve any additional required material before calling the backup sufficient. Do not suppress vector/analytics/storage-table errors: current vector counts are zero but target Storage schema must still match all restored columns/tables.

For reference only, the v3 CLI logical equivalents are `db dump --remote=<ref> --role-only --file <private-roles>`, default schema dump, `--data-only --use-copy`, and explicit `--schema supabase_migrations` schema/data dumps. They have the filters described in section 2, do not replace the coverage package above, and are **not the selected credential-safe execution path**. Do not execute them using automatic login bootstrap, credential-bearing URLs or dry-run/debug with real secrets. Nothing is linked, pulled or pushed by this plan.

### D. Separate Storage bytes

After a separate sensitive-file export approval and read-only credential-path review, use the pinned v3 CLI with its already authorized secure OS credential store. No service-role key may be printed or added to repo/config. First enumerate the one authorized bucket privately, paginate every key/version/size and validate Windows path/case/reserved-name compatibility. Then the proposed download shape is:

```powershell
$backupCli3 = 'C:\Users\Tharun\AppData\Local\npm-cache\_npx\b118335b4cfa220d\node_modules\@supabase\cli-windows-x64\bin\supabase.exe'
$approvedBucketId = Read-Host 'Exact approved bucket ID from the private manifest'
if ([string]::IsNullOrWhiteSpace($approvedBucketId)) { throw 'Bucket ID required' }
Invoke-BackupTool $backupCli3 @('storage','cp',"--remote=$backupRef",'--recursive',"ss:///$approvedBucketId",(Join-Path $backupDir 'storage-files'),'--log-level','error')
```

This command is **not yet credential/download-tested** and must not bootstrap new database roles or change bucket policies. Validate exact local folder/key mapping and complete listing against the private manifest. Preserve both payloads, hash local bytes, record source size/version/ETag and confirm stability across the quiet window. Do not equate an ETag with SHA-256. A count of two metadata rows is not proof that both payloads exist or that download succeeded. If paths cannot map losslessly, select a separately reviewed lossless API/S3 method; do not silently overwrite case-colliding files. No bucket names/keys or bytes were exported in this task.

## 6. Privacy, integrity, encryption and custody

Controls required before any actual export:

1. Owner-approved operator only; no email/chat attachments, repository directories, GitHub artifacts or automatic cloud synchronization. Turn off shell tracing/transcripts and tool debug/support-ticket uploads for secret handling. No command should contain real passwords/tokens. Restrict/private-review stderr: errors can include record details. Keep the public task report to counts/status/hashes, not sensitive export contents.
2. Verify encrypted local volume and restricted owner/SYSTEM directory access before dumping. Check effective ACLs/reparse targets, sufficient capacity and recovery key availability. No assumption that a directory under the user profile is automatically encrypted/private. Docker Desktop disk, restore scratch files and decrypted copies require the same protection.
3. Keep per-command UTC start/end, version, exit code, approved project identity, scope/exclusions, file byte sizes and SHA-256. Nonzero size/hash proves file identity, **not completeness**. Avoid writing a credential-bearing command line into a run log. Store metadata/manifests privately; do not name files after customers.
4. Inspect archive TOCs for expected tables/sequence data, including Auth dependencies and history. Decode the entire data archive without a database connection to detect unreadable/truncated compression blocks. Parse schema archives too. Review all warnings and unexpected empty/missing outputs, then perform the separately approved restore rehearsal. Syntax headers/footers, file count or matching SHA alone cannot prove recoverability.
5. Hash payloads first, then encrypt the entire package including filenames, logs and manifests using 7z AES-256 with header encryption. Use a unique high-entropy archive password in an owner-controlled password manager, stored separately from the package. No password in `-p<value>` or environment logs. Do not use ZipCrypto or an unencrypted ZIP. The [official 7z format description](https://www.7-zip.org/7z.html) documents AES-256; actual encryption/password recovery has **not been exercised here**.
6. Test archive decryption, compare extracted hashes, then make an approved encrypted off-site copy and verify its SHA-256 after transfer. A local-only copy is vulnerable to device loss. Choose retention/access/deletion policy and key escrow before exporting; no off-site destination, retention period or uploader is authorized by this task. Never upload plaintext or lose the only key.

Proposed local manifest/encryption commands, NOT EXECUTED:

```powershell
$backupManifest = @(Get-ChildItem -LiteralPath $backupDir -File -Recurse | ForEach-Object {
    [PSCustomObject]@{
        RelativePath = [IO.Path]::GetRelativePath($backupDir, $_.FullName)
        Bytes = $_.Length
        LastWriteUtc = $_.LastWriteTimeUtc.ToString('o')
        SHA256 = (Get-FileHash -LiteralPath $_.FullName -Algorithm SHA256).Hash
    }
})
$backupManifest | ConvertTo-Json -Depth 5 | Set-Content -LiteralPath (Join-Path $backupDir 'manifest.json') -Encoding utf8
$backupPackage = Join-Path $backupRoot ("myoon-dev-$backupStamp.7z")
if (Test-Path -LiteralPath $backupPackage) { throw 'Refuse existing package' }
# -p with no value asks interactively; never append the password.
Invoke-BackupTool 'C:\Program Files\7-Zip\7z.exe' @('a','-t7z','-mhe=on','-p',$backupPackage,(Join-Path $backupDir '*'))
Invoke-BackupTool 'C:\Program Files\7-Zip\7z.exe' @('t','-p',$backupPackage)
Get-FileHash -LiteralPath $backupPackage -Algorithm SHA256
```

The payload manifest intentionally does not hash itself; record the manifest's own hash and the encrypted package hash in the restricted custody register. Fail on 7z warning/nonzero status; review inclusion of every expected relative path before accepting the package. A `7z t` success does not validate SQL semantics or show files were never omitted. Decryption/restore must use the same protected storage; exclude unrelated backup runs and credential/CA private keys from the package. No automatic plaintext removal is proposed: approve disposal after verified recovery and required custody copies. Ordinary deletion on SSDs is not guaranteed secure erasure; rely on verified encryption/key handling and explicit disposal policy. Restore containers/volumes also contain sensitive rows.

## 7. Restore rehearsal — design only, no execution authorized

### Isolation and platform preparation

Use the existing disposable local PostgreSQL tooling and cached Supabase Postgres 17 image, pinned to its inspected digest. Create a **new dedicated** recovery container/database with no shared existing volume, no hosted URL/credentials, no published ports and network disabled. Customer-data restoration requires a separate explicit approval even though the destination is local. The prepared logical SQL is executable code; review it and use a restricted operator-controlled target.

The existing proposal test harness must not be run unchanged: it writes in-repo logs, builds synthetic/minimal Auth scaffolding and runs tests/migrations outside this backup drill. A fake `auth.users` table or a handful of manually created roles does not demonstrate Auth recovery. Capture actual compatible managed schemas/roles or provision a separately approved matching local Supabase baseline. The PostgreSQL image alone does not establish matching GoTrue/Storage API migration versions.

A possible dedicated-container invocation, for a later approved drill only, is:

Decrypt and hash-check into a new private `rehearsal-input` directory, separate from the immutable original package/run. Put the approved reviewed derivatives there alongside verified original inputs and record a separate rehearsal manifest; do not edit/re-encrypt the original backup or overwrite its manifest. `$restoreInputDir` below must be the verified absolute path of that private directory, not a repository or shared folder.

```powershell
$restoreName = 'myoon-recovery-' + (Get-Date).ToUniversalTime().ToString('yyyyMMddHHmmss')
if ($restoreName -notmatch '^myoon-recovery-[0-9]{14}$') { throw 'Unsafe target name' }
$restoreInputDir = Join-Path $backupRoot ('rehearsal-input-' + $backupStamp)
if (!(Test-Path -LiteralPath $restoreInputDir -PathType Container)) { throw 'Verified rehearsal inputs required' }
$restoreImage = 'sha256:c141fd17ac6a76c4323e90b3aee8ff1a23d2e89e547c2b963cfadc309c079cc2'
# Private, read-only backup mount; no host ports, cloud credentials or external network.
# tmpfs capacity, Docker host protection and memory/swap policy require prior verification.
Invoke-BackupTool 'docker' @('run','-d','--name',$restoreName,'--network','none',
    '--tmpfs','/var/lib/postgresql/data:rw,nosuid,size=1g',
    '-e','PGDATA=/var/lib/postgresql/data/pgdata','-e','POSTGRES_HOST_AUTH_METHOD=trust',
    '--mount',"type=bind,source=$restoreInputDir,target=/recovery,readonly",$restoreImage)
```

Local trust authentication here is confined to an owner-controlled container with no network/ports; it is never a hosted recommendation. Verify actual mounts, image, network isolation, available memory/swap encryption and role privileges before copying/restoring any data. If this cached image cannot initialize under those restrictions, stop; do not enable network or modify a shared instance to force progress. A tmpfs is not a guarantee against host swap/dumps. Container creation, mounts and files were not tested in this assessment.

### Required ordering and exact replay shape

Following export, privately prepare and hash `roles.restore.reviewed.sql` and a reviewed platform-schema archive/TOC. These are **future review inputs, not files created now**. Reconcile reserved roles, superuser/parameter privileges and memberships with the pinned image. Preserve exact function owners and grants; no blind roles.reference.sql replay, blanket owner stripping, ignored permission errors or replacement with broad PUBLIC grants. Required extension binaries/version compatibility must be established first. Reconcile platform ACL defaults, including default table grants to anon/authenticated, before loading application DDL and diff actual final privileges rather than assuming restore defaults are safe.

Create a fresh empty dedicated database (not reset an existing one), with a validated local-only DBA role. Platform pre-data supplies Auth tables/functions/types and required extensions; app DDL supplies the public profile helper and private repositories; platform post-data supplies the Auth profile trigger and other cross-schema constraints/policies. Review TOC placement/dependencies before approval. If matching platform objects already exist, do not overwrite them: select/reconcile only the approved custom delta against that exact baseline. Hash originals and reviewed derivatives separately, recording every adjustment.

Proposed replay command shapes after the above approvals/reviews:

```powershell
Invoke-BackupTool 'docker' @('exec',$restoreName,'createdb','-U','postgres','--template=template0','myoon_recovery')
Invoke-BackupTool 'docker' @('exec',$restoreName,'psql','-X','-U','postgres','-d','myoon_recovery','-v','ON_ERROR_STOP=1','-1','-f','/recovery/roles.restore.reviewed.sql')
Invoke-BackupTool 'docker' @('exec',$restoreName,'pg_restore','-U','postgres','-d','myoon_recovery','--exit-on-error','--single-transaction','--section=pre-data','/recovery/platform_schema.reviewed.dump')
Invoke-BackupTool 'docker' @('exec',$restoreName,'pg_restore','-U','postgres','-d','myoon_recovery','--exit-on-error','--single-transaction','/recovery/app_schema.dump')
Invoke-BackupTool 'docker' @('exec',$restoreName,'pg_restore','-U','postgres','-d','myoon_recovery','--exit-on-error','--single-transaction','--section=post-data','/recovery/platform_schema.reviewed.dump')
Invoke-BackupTool 'docker' @('exec',$restoreName,'psql','-X','-U','postgres','-d','myoon_recovery','-v','ON_ERROR_STOP=1','-1','-f','/recovery/history_schema.sql')
Invoke-BackupTool 'docker' @('exec',$restoreName,'pg_restore','-U','postgres','-d','myoon_recovery','--exit-on-error','--single-transaction','--data-only','--disable-triggers','/recovery/baseline_data.dump')
```

These commands are conditional on actual archive/role compatibility and an authorized local role able to disable/reenable triggers. Do not change permissions on hosted resources to satisfy them. The data command's trigger suppression is local only, preventing duplicate profile creation and accommodating interdependent Auth/Cart loads; it is not a blanket disabled-security state. Check all triggers are restored/enabled afterward. FK trigger suppression means existing `convalidated=true` alone does not prove the replayed rows satisfy FKs: run explicit orphan checks across captured FKs and integrity comparisons. Do not blindly rely on VALIDATE CONSTRAINT for already-validated constraints.

Stop at the first restore failure; an individual transaction rolls back that step, not necessarily the previous schema steps. Mark the rehearsal FAILED and preserve restricted diagnostics. No automatic DROP/reset/retry against the original source. Recreate a new isolated target only with the approved disposable-target procedure. Nothing in this plan contains hosted emergency SQL.

### Verification criteria before accepting recovery evidence

| Area | Required observed evidence |
|---|---|
| Package | All command exits zero; no unexplained warnings; private manifest with UTC times/sizes/SHA-256; encrypted package test and independent decrypt/hash comparison; verified encrypted off-site copy/key custody. |
| Data | Snapshot-consistent per-table counts and privately computed canonical row/sequence fingerprints match restoration, including all Auth/private retry data, zero-row Address table, catalog and history. Store sensitive digests privately; no raw row/sample output. Recheck source quiet-window stability. |
| Relationships | Auth → profiles; Auth/store → customer_carts; (cart,owner)/offer/product/optional variant → cart_lines; Auth → addresses; catalog and Auth/Storage internal FK graph have zero unexpected orphans. Existing customer Cart and line unchanged in source. |
| Schema/security | Definitions/constraints/indexes/enums/extensions, function signatures/owners/security modes/fixed search paths, grants/revocations/default grants, RLS flags/policies and custom Auth trigger match the approved baseline. No anon/private access or direct customer writes appear because of target defaults. |
| History | Exactly eight approved migration versions through 009; stored SQL hashes match source history; 007/010 absent. No migration run/repair is used to fabricate the restored history. |
| Behavior | Bounded local Cart/Address/catalog regressions and anonymous/owner/foreign-owner SQL-role simulations pass, inside rollback-only transactions where feasible and with outgoing services disabled. Existing test scripts must first be reviewed for destructive fixture cleanup; do not run broad synthetic suites against an unreconciled copy of real customer rows. Report exact executed counts later. |
| Services/Auth | SQL recovery preserves recorded identity/dependencies but is **not** a genuine Auth/JWT login test or proof of portable sessions. A full service drill requires separately approved compatible local Auth/Storage services, secure configuration/key recovery and outbound email/SMS/webhook suppression. No owner sign-out, phone or actual password/OTP/token request in chat. |
| Storage | Both authorized payloads recover byte-for-byte with metadata/owner/policy association, correct paths and complete manifest. SQL-only drill does not prove Storage API serving; a full service drill is a separate scope. |
| Recovery operations | Measured RPO/RTO, named operator, required approvals, source-write preservation/forward-repair plan, containment limits and an isolated-target disposal record. No unsupported time estimate or exact-once retry claim. |

Native archive versus plain SQL restore behavior follows [PostgreSQL pg_restore guidance](https://www.postgresql.org/docs/17/app-pgrestore.html). A successful TOC listing or `7z t` is not a restore pass. The [role-dump documentation](https://www.postgresql.org/docs/17/app-pg-dumpall.html) explains why database-local schema capture alone omits cluster roles. Supabase's [sensitive-backup guidance](https://supabase.com/docs/guides/deployment/ci/backups) explicitly notes that data dumps contain Auth email addresses and password hashes; this plan never stores them in Git, even a private repository.

Record SQL recovery, role-simulation, service/JWT and Storage serving outcomes separately. Declare any unverified platform component and obtain owner acceptance of the development-only recovery scope. A failed or incomplete drill keeps Gate A HOLD. After an approved drill, stop the exact dedicated target and dispose of only its verified temporary data under the owner's policy; no recursive cleanup or Docker prune of shared data is authorized here.

## 8. Containment before and after Proposal 010 commit

### Before commit

Gate B still requires independent exact-artifact approval. Reverify proposal hash/history/target, verified recovery package, quiet window and lock/transaction metadata without collecting personal query text. Apply nothing in this task. A future correctly transactional 010 failure before commit should roll back its objects and history entry; confirm by read-only inspection rather than assuming. DDL lock waits or an open failed transaction can still affect customers until released. Do not keep retrying a failed migration or general database push.

### After commit

1. Keep `MYOON_CHECKOUT_QUOTE_BACKEND=false`. Preserve existing Auth/Home/Search/Categories/Product/Cart/Address flags and sessions. A compile-time flag only changes the affected build and is not a server kill switch for already installed clients or direct callers.
2. A separately approved EXECUTE revocation can contain new quote requests but only for the exact roles/signatures revoked. Public wrappers and authenticated-executable private entry points must both be considered; schema non-exposure does not remove SQL-level permissions. Revocation does not cancel in-flight transactions, undo persisted history or stop database triggers. No revocation SQL is generated/executed here.
3. Eight existing source tables and six new configuration tables still invoke fourteen revision triggers. Catalog/configuration counters are global and may invalidate other stores' quotes or contend with unrelated writes. Feature-off or RPC-only revocation does not fix broken triggers, locks, permissions or trigger-induced transaction failures. Do not promise 100% Cart/Address availability from either measure.
4. Diagnose exact lock/error/write paths. Any focused trigger repair, suspension/removal, helper grant change or compensating migration requires separate review/approval and must preserve Cart/Address/Auth/catalog behavior. Removing revision protection makes quote validity untrustworthy; keep quote access contained until repair and revalidation. Do not drop dependency counters/helper functions while dependent triggers remain. Dropping the quote-history tables alone is neither a complete rollback nor necessarily the direct cause of a revision-trigger failure; inspect actual dependencies.
5. Prefer a reviewed forward repair over tearing down history/customer tables. Never replay the manual snapshot into the existing hosted development database as automatic rollback. A disaster restore destination and reconciliation of post-backup writes require separate authorization. No emergency SQL, migration, hosted restore or customer-data deletion is authorized here.

## 9. Missing approvals, Gate A status and preservation

Approvals/evidence still required:

- Explicit export approval naming sensitive Auth/customer/private retry rows, Storage bytes, the existing development source and approved encrypted storage/off-site custody/retention.
- Existing database credential access entered privately by the operator; verified direct/session connection and TLS CA. No password reset, new role or new secret/service creation is implied.
- Coordinated quiet-write window, complete schema/service/dependency manifest and accepted platform omissions/key dependencies.
- Separate isolated local restore authorization, exact reviewed roles/platform replay inputs, Docker/volume/memory protection, bounded regression scope and disposal plan.
- Actual backup/decryption/restore/validation results and measured recovery timing. Only then consider Gate A sign-off for its explicitly accepted development recovery scope.
- Separate Gate B migration approval; C fixtures/authenticated writes; D app activation. No upgrade, Orders/payments, Stage 3 or phone operation is authorized.

**Gate A remains HOLD.** Exposed schemas are accepted as passed from the owner's evidence; backup availability and restore capability remain unverified because no export or restore was performed. This plan's completion is not backup verification.

Git preservation baseline:

| Item | Initial | Final verified after this report only |
|---|---|---|
| Branch / HEAD / upstream | main / `a9e6e319c5f3f76ef7863424d4c1a39d6eb3430e` / origin/main | Unchanged |
| Tracked dirty files | 12 | 12, untouched |
| Untracked files | 541 | 542, this report only |
| Total porcelain entries | 553 | 554 |
| Staged changes | 0 | 0 |
| Existing nonignored files hashed | 1,715 | Same 1,715, excluding this new report |
| Existing-file aggregate SHA-256 | `CB3A0704C1E114A2A18DE5694112AC525DE7A5ABEE5A1100C7E98AB7EEE94FE3` | Exact match |

Aggregate method: sorted unique tracked/untracked nonignored paths; hash each existing file; join `path + space + SHA256` entries with LF; SHA-256 of UTF-8 manifest. Kept only in tool memory; no checkpoint/artifact file created. This does not inventory ignored caches or Git internals. Existing unrelated code, screenshots, proposals, tests, configuration and prior reports remain unstaged/preserved. No actual dump, encryption package, password file, CA file, Storage download, restore input/container or emergency script was created.

Executed checks in this task: version/help inspection; dummy-local CLI script generation only; official documentation/changelog review; read-only project/catalog/count inventory; source hashes. All **7 proposed PowerShell blocks parsed with 0 syntax errors**, without executing them; command semantics/credentials/export/restore remain untested. `scripts/ai/Test-AiSystem.ps1` **PASS**, exit 0: 20 skills/mirrors, required documents, 40 frontmatters and 540 existing local links. Its offline check does not fetch external URLs/anchors. Preservation check verified all 1,715 pre-existing inventoried files unchanged, index empty, baseline HEAD/upstream unchanged and Proposal 010 checksum unchanged. No Flutter/SQL behavior/service/restore tests or device checks were run. Stop after this plan for owner review.
